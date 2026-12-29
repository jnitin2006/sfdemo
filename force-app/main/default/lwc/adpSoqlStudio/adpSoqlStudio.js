import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import hasDesignerPermission from '@salesforce/customPermission/ADP_SOQL_Designer';
import loadDataset from '@salesforce/apex/ADP_SoqlStudioController.loadDataset';
import liveQuery from '@salesforce/apex/ADP_SoqlStudioController.liveQuery';
import previewQuery from '@salesforce/apex/ADP_SoqlStudioController.previewQuery';
import countQuery from '@salesforce/apex/ADP_SoqlStudioController.countQuery';
import saveDataset from '@salesforce/apex/ADP_SoqlStudioController.saveDataset';
import deactivateDataset from '@salesforce/apex/ADP_SoqlStudioController.deactivateDataset';
import { emptyRecipe, withKeys, toCriteriaJson, readableError, announce, countConditions, formatSoql } from 'c/adpStudioUtils';

/** How long to wait after the last edit before writing the live query again (keeps typing smooth). */
const LIVE_DELAY_MS = 400;

const TAB = Object.freeze({ DETAILS: 'details', QUERY: 'query', CHILDREN: 'children', PREVIEW: 'preview', HELP: 'help' });

/**
 * SOQL Studio: the screen where a dataset is built, checked and saved.
 *
 * It does not know where it is shown (full page or popup). It only announces "saved" with
 * { datasetId, warnings } or "cancel", and the host decides what happens next.
 * Steps: Details | Query | Child lists | Preview | Help. The bottom bar (Cancel, Check, Save) is always visible,
 * and the Query step shows the finished query live beside the builder.
 */
export default class AdpSoqlStudio extends LightningElement {
    activeTab = TAB.DETAILS;
    name = '';
    description = '';
    isActive = false;
    /** True when the loaded dataset is switched on: it is frozen until it is switched off. */
    isLocked = false;
    recipe = emptyRecipe();
    isLoading = false;
    isChecking = false;
    isSaving = false;
    checkResult;
    checkError;
    isCounting = false;
    countDone = false;
    recordCount;
    countError;
    saveError;
    loadError;
    isDirty = false;
    liveSoql;
    liveProblem;
    _liveTimer;
    _liveToken = 0;
    _recordId;

    /** The dataset to edit. Leave empty to build a new one. */
    @api
    get recordId() {
        return this._recordId;
    }
    set recordId(newValue) {
        if (newValue === this._recordId) {
            return;
        }
        this._recordId = newValue;
        if (newValue) {
            this.loadExisting(newValue);
        }
    }

    disconnectedCallback() {
        clearTimeout(this._liveTimer);
    }

    // ------------------------------------------------------------------ what to show

    get heading() {
        return this._recordId ? 'Edit dataset' : 'New dataset';
    }

    get isBusy() {
        return this.isLoading || this.isSaving;
    }

    get canSave() {
        return Boolean(hasDesignerPermission);
    }

    get saveDisabled() {
        return !this.canSave || this.isBusy || this.isChecking || this.isLocked;
    }

    get checkDisabled() {
        return this.isBusy || this.isChecking;
    }

    /** Shown over the tabs while the dataset is locked, so nothing looks editable that cannot be saved. */
    get lockedAreaClass() {
        return this.isLocked ? 'studio-locked' : '';
    }

    get noPermission() {
        return !this.canSave;
    }

    get childLists() {
        return this.recipe.childQueries;
    }

    get baseObject() {
        return this.recipe.baseObject;
    }

    get hasSaveError() {
        return Boolean(this.saveError);
    }

    get hasLoadError() {
        return Boolean(this.loadError);
    }

    get detailsProblem() {
        return !this.name || !this.name.trim();
    }

    get queryProblem() {
        return !this.recipe.baseObject || !this.recipe.selection || this.recipe.selection.fields.length === 0;
    }

    get childrenProblem() {
        return this.recipe.childQueries.some((child) => !child.selection || child.selection.fields.length === 0);
    }

    get title() {
        return this.name && this.name.trim() ? this.name.trim() : this.heading;
    }

    get showDetails() {
        return this.activeTab === TAB.DETAILS;
    }

    get showQuery() {
        return this.activeTab === TAB.QUERY;
    }

    get showChildren() {
        return this.activeTab === TAB.CHILDREN;
    }

    get showPreview() {
        return this.activeTab === TAB.PREVIEW;
    }

    get showHelp() {
        return this.activeTab === TAB.HELP;
    }

    /** The row of numbered steps, each with its finished tick or "needs attention" dot. */
    get steps() {
        const checked = Boolean(this.checkResult) && !this.checkError;
        const definitions = [
            { value: TAB.DETAILS, label: 'Details', done: !this.detailsProblem, problem: this.detailsProblem },
            { value: TAB.QUERY, label: 'Query', done: !this.queryProblem, problem: this.queryProblem },
            {
                value: TAB.CHILDREN,
                label: 'Child lists (' + this.recipe.childQueries.length + ')',
                done: this.recipe.childQueries.length > 0 && !this.childrenProblem,
                problem: this.childrenProblem
            },
            { value: TAB.PREVIEW, label: 'Preview', done: checked, problem: Boolean(this.checkError) },
            { value: TAB.HELP, label: 'Help', done: false, problem: false }
        ];
        return definitions.map((item, index) => {
            const current = item.value === this.activeTab;
            return {
                value: item.value,
                label: item.label,
                number: index + 1,
                isDone: item.done && !current,
                hasProblem: item.problem && this.isDirty && !current,
                className: current ? 'step step_current' : 'step',
                markerClass: 'step__marker',
                ariaCurrent: current ? 'step' : 'false'
            };
        });
    }

    /** The summary shown beside the Details form, so the empty space tells the person how the dataset is shaping up. */
    get glanceItems() {
        const fieldCount = this.recipe.selection && this.recipe.selection.fields ? this.recipe.selection.fields.length : 0;
        const checked = Boolean(this.checkResult) && !this.checkError;
        return [
            { label: 'Object', value: this.recipe.baseObject || 'Not chosen yet', valueClass: this.recipe.baseObject ? '' : 'glance__quiet' },
            { label: 'Fields to show', value: String(fieldCount), valueClass: fieldCount ? '' : 'glance__quiet' },
            { label: 'Filters', value: String(countConditions(this.recipe.filter)), valueClass: '' },
            { label: 'Sort rules', value: String((this.recipe.orderBy || []).length), valueClass: '' },
            { label: 'Child lists', value: String(this.recipe.childQueries.length), valueClass: '' },
            {
                label: 'Checks',
                value: checked ? 'Passed' : this.checkError ? 'Failed' : 'Not run yet',
                valueClass: checked ? 'glance__good' : this.checkError ? 'glance__bad' : 'glance__quiet'
            }
        ];
    }

    // The live query beside the builder.

    get hasLiveSoql() {
        return Boolean(this.liveSoql);
    }

    get liveLines() {
        return formatSoql(this.liveSoql);
    }

    get liveStatus() {
        return this.hasLiveSoql ? 'Valid SOQL' : this.liveProblem ? 'Not finished' : '';
    }

    get liveStatusClass() {
        return this.hasLiveSoql ? 'status_chip status_chip_ok' : 'status_chip';
    }

    get liveHint() {
        return this.liveProblem || 'Choose an object and some fields. The query appears here as you build it.';
    }

    /** What the bottom bar says about the checks. */
    get statusText() {
        if (this.checkError) {
            return 'A check failed. See the Preview step.';
        }
        return this.checkResult ? 'All checks passed' : 'Press Check to run all checks';
    }

    get statusClass() {
        return this.checkError ? 'status_problem' : this.checkResult ? 'status_ok' : 'status_quiet';
    }

    // ------------------------------------------------------------------ loading

    /** Fills the screen from a saved dataset. */
    async loadExisting(datasetId) {
        this.isLoading = true;
        this.loadError = undefined;
        try {
            const details = await loadDataset({ datasetId });
            this.name = details.name || '';
            this.description = details.description || '';
            this.isActive = Boolean(details.isActive);
            this.isLocked = this.isActive;
            this.recipe = withKeys(JSON.parse(details.criteriaJson));
            this.isDirty = false;
            this.scheduleLiveQuery(0);
        } catch (error) {
            this.loadError = 'This dataset could not be opened. ' + readableError(error);
        } finally {
            this.isLoading = false;
        }
    }

    // ------------------------------------------------------------------ edits

    handleStep(event) {
        this.activeTab = event.currentTarget.dataset.value;
        if (this.activeTab === TAB.QUERY) {
            this.scheduleLiveQuery(0);
        }
    }

    handleName(event) {
        this.name = event.detail.value;
        this.isDirty = true;
    }

    handleDescription(event) {
        this.description = event.detail.value;
        this.isDirty = true;
    }

    handleActive(event) {
        this.isActive = event.detail.checked;
        this.isDirty = true;
    }

    /** Picking a different object starts the query over, because fields and filters belong to the old object. */
    handleObject(event) {
        const chosen = event.detail.value;
        if (chosen === this.recipe.baseObject) {
            return;
        }
        this.recipe = { ...emptyRecipe(), baseObject: chosen };
        this.invalidateCheck();
    }

    handleBlockChange(event) {
        if (!event.detail || !event.detail.patch) {
            return;
        }
        this.recipe = { ...this.recipe, ...event.detail.patch };
        this.invalidateCheck();
    }

    handleChildrenChange(event) {
        if (!event.detail || !event.detail.childQueries) {
            return;
        }
        this.recipe = { ...this.recipe, childQueries: event.detail.childQueries };
        this.invalidateCheck();
    }

    /** Any change makes the last check out of date, so it is cleared rather than shown wrongly. */
    invalidateCheck() {
        this.isDirty = true;
        this.scheduleLiveQuery(LIVE_DELAY_MS);
        this.checkResult = undefined;
        this.checkError = undefined;
        this.countDone = false;
        this.recordCount = undefined;
        this.countError = undefined;
        this.saveError = undefined;
    }

    /**
     * Writes the query out again after a short pause. Only the newest request may update the screen,
     * so a slow answer to an older edit can never overwrite a newer one.
     */
    scheduleLiveQuery(delay) {
        clearTimeout(this._liveTimer);
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this._liveTimer = setTimeout(async () => {
            const token = ++this._liveToken;
            try {
                const answer = await liveQuery({ criteriaJson: toCriteriaJson(this.recipe) });
                if (token === this._liveToken) {
                    this.liveSoql = answer ? answer.soql : undefined;
                    this.liveProblem = answer ? answer.problem : undefined;
                }
            } catch (error) {
                if (token === this._liveToken) {
                    this.liveSoql = undefined;
                    this.liveProblem = readableError(error);
                }
            }
        }, delay);
    }

    // ------------------------------------------------------------------ check and save

    /** Runs the checks and shows the finished query on the Preview tab. Nothing is saved. */
    async handleCheck() {
        this.activeTab = TAB.PREVIEW;
        this.isChecking = true;
        this.checkResult = undefined;
        this.checkError = undefined;
        try {
            this.checkResult = await previewQuery({ criteriaJson: toCriteriaJson(this.recipe) });
        } catch (error) {
            this.checkError = readableError(error);
        } finally {
            this.isChecking = false;
        }
    }

    /** Counts the records the query matches. Separate from Check because counting a large object can be slow. */
    async handleCount() {
        this.activeTab = TAB.PREVIEW;
        this.isCounting = true;
        this.countError = undefined;
        try {
            this.recordCount = await countQuery({ criteriaJson: toCriteriaJson(this.recipe) });
            this.countDone = true;
        } catch (error) {
            this.countDone = false;
            this.countError = readableError(error);
        } finally {
            this.isCounting = false;
        }
    }

    /** Saves the dataset. Apex runs every check again, so a failed check shows here and nothing is saved. */
    async handleSave() {
        if (this.detailsProblem) {
            this.activeTab = TAB.DETAILS;
            this.saveError = 'Give the dataset a name before saving.';
            return;
        }
        this.isSaving = true;
        this.saveError = undefined;
        try {
            const result = await saveDataset({
                datasetId: this._recordId,
                name: this.name.trim(),
                description: this.description,
                isActive: this.isActive,
                criteriaJson: toCriteriaJson(this.recipe)
            });
            const warnings = result.warnings || [];
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Dataset saved',
                    message: warnings.length ? warnings.join(' ') : 'The dataset passed all checks and was saved.',
                    variant: warnings.length ? 'warning' : 'success'
                })
            );
            announce(this, 'saved', { datasetId: result.datasetId, warnings });
        } catch (error) {
            this.saveError = 'The dataset was not saved. ' + readableError(error);
        } finally {
            this.isSaving = false;
        }
    }

    /** Switches the loaded dataset off so it can be edited, then reloads it. */
    async handleSwitchOff() {
        this.isSaving = true;
        this.saveError = undefined;
        try {
            await deactivateDataset({ datasetId: this._recordId });
            this.dispatchEvent(
                new ShowToastEvent({ title: 'Dataset switched off', message: 'You can edit it now.', variant: 'success' })
            );
        } catch (error) {
            this.saveError = readableError(error);
            return;
        } finally {
            this.isSaving = false;
        }
        await this.loadExisting(this._recordId);
    }

    handleCancel() {
        announce(this, 'cancel');
    }
}