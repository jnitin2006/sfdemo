import { LightningElement, api } from 'lwc';
import getFieldOptions from '@salesforce/apex/ADP_SoqlStudioController.getFieldOptions';
import { LIMITS, readableError, announce } from 'c/adpStudioUtils';

/** What the field is going to be used for; decides which fields can be chosen. */
const PURPOSE_FLAG = { select: 'canSelect', filter: 'canFilter', sort: 'canSort' };
/** Written between record kinds in the trail at the top, for example "Account >> User". */
const TRAIL_SEPARATOR = ' >> ';
/** Long objects have hundreds of fields; showing every row would make the window slow, so the list is cut here. */
const MAX_ROWS = 200;

/** Fields of each object are asked for once and reused, so walking up and down parents stays quick. */
const fieldCache = new Map();

/**
 * Loads (or reuses) the field list of an object.
 * @param {string} objectApiName The object.
 * @returns {Promise<Array>} The fields.
 */
function loadFields(objectApiName) {
    if (!fieldCache.has(objectApiName)) {
        const request = getFieldOptions({ objectApiName }).catch((error) => {
            fieldCache.delete(objectApiName);
            throw error;
        });
        fieldCache.set(objectApiName, request);
    }
    return fieldCache.get(objectApiName);
}

/**
 * The window for choosing one field.
 * The trail at the top (for example Account >> User) shows which record kind's fields are listed; each step
 * in it can be pressed to go back. The list shows that record kind's fields, searchable by label or API name.
 * A field that links to another record has a + button on its right: it replaces the list with that parent
 * record's fields, in the same way, up to five levels. "Choose" picks a field.
 * Two ways to use it:
 * - one field (filters): "Choose" picks a field and announces "select" with { value }.
 * - many fields (fields to show, sort): every row has a tick box, ticks are kept while moving between parent
 *   records, fields chosen before are already ticked, and "Done" announces "apply" with { values } (all ticked paths).
 * Either way "close" is announced with nothing when the window is cancelled.
 */
export default class AdpFieldBrowser extends LightningElement {
    /** The object the path starts from. */
    @api objectApiName;
    /** What the field is for: select, filter or sort. */
    @api purpose = 'select';
    /** Paths that cannot be chosen (for example fields already used). */
    @api excludedPaths = [];
    /** The path chosen before, so the window opens inside its parent record. */
    @api value = '';
    /** True to show tick boxes and let several fields be chosen at once. */
    @api multiple = false;
    /** The paths that are already chosen (many-field mode); they start ticked. */
    @api selectedPaths = [];

    /** The steps taken: [{ objectName, relationshipName }]. The first is the start object. */
    /** The ticked paths in many-field mode, for example { Name: true, 'Owner.Email': true }. */
    ticked = {};
    trail = [];
    fields = [];
    searchText = '';
    loadingCount = 0;
    errorMessage;

    connectedCallback() {
        const ticked = {};
        (this.selectedPaths || []).forEach((path) => {
            ticked[path] = true;
        });
        this.ticked = ticked;
        this.openAtValue();
    }

    /** Starts inside the parent record of the current value (for example User for Owner.Email), or at the start object. */
    async openAtValue() {
        let steps = [{ objectName: this.objectApiName, relationshipName: '' }];
        try {
            const parentSteps = this.value ? this.value.split('.').slice(0, -1) : [];
            let currentFields = await this.load(this.objectApiName);
            for (const name of parentSteps) {
                const parent = currentFields.find((field) => field.relationshipName === name);
                if (!parent || parent.referenceObjects.length !== 1) {
                    steps = [{ objectName: this.objectApiName, relationshipName: '' }];
                    break;
                }
                steps = [...steps, { objectName: parent.referenceObjects[0], relationshipName: name }];
                currentFields = await this.load(parent.referenceObjects[0]);
            }
        } catch (error) {
            this.errorMessage = readableError(error);
            return;
        }
        this.trail = steps;
        this.showCurrent();
    }

    async load(objectName) {
        this.loadingCount += 1;
        try {
            return await loadFields(objectName);
        } finally {
            this.loadingCount -= 1;
        }
    }

    /** Fills the list with the fields of the record kind at the end of the trail. */
    async showCurrent() {
        this.errorMessage = undefined;
        this.searchText = '';
        try {
            this.fields = await this.load(this.trail[this.trail.length - 1].objectName);
        } catch (error) {
            this.errorMessage = readableError(error);
        }
    }

    get doneLabel() {
        const count = Object.keys(this.ticked).length;
        return count ? 'Done (' + count + ' selected)' : 'Done';
    }

    get isLoading() {
        return this.loadingCount > 0;
    }

    /** The parent steps taken so far, for example "Owner" (empty at the start object). */
    get pathBefore() {
        return this.trail
            .map((step) => step.relationshipName)
            .filter(Boolean)
            .join('.');
    }

    get crumbs() {
        return this.trail.map((step, index) => ({
            key: 'crumb-' + index,
            index,
            label: step.objectName,
            title: step.relationshipName || 'Start',
            isLast: index === this.trail.length - 1
        }));
    }

    get canOpenMore() {
        return this.trail.length <= LIMITS.MAX_PARENT_LEVELS;
    }

    /** The rows that match the search (label or API name), each with what can be done with it. */
    get matchingRows() {
        const flag = PURPOSE_FLAG[this.purpose] || PURPOSE_FLAG.select;
        // In many-field mode nothing is hidden: fields already chosen simply start ticked.
        const excluded = new Set(this.multiple ? [] : this.excludedPaths || []);
        const needle = this.searchText.trim().toLowerCase();
        const prefix = this.pathBefore ? this.pathBefore + '.' : '';
        return this.fields
            .filter((field) => !needle || field.label.toLowerCase().includes(needle) || field.apiName.toLowerCase().includes(needle))
            .map((field) => {
                const fullPath = prefix + field.apiName;
                const opensOne = Boolean(field.relationshipName) && field.referenceObjects.length === 1;
                return {
                    key: field.apiName,
                    apiName: field.apiName,
                    label: field.label,
                    typeLabel: field.fieldType,
                    path: fullPath,
                    canChoose: Boolean(field[flag]) && !excluded.has(fullPath),
                    isTicked: Boolean(this.ticked[fullPath]),
                    showChoose: Boolean(field[flag]) && !excluded.has(fullPath) && !this.multiple,
                    isUsed: excluded.has(fullPath),
                    showUsed: excluded.has(fullPath),
                    canOpen: opensOne && this.canOpenMore,
                    openLabel: 'Open ' + field.relationshipName + ' (' + field.referenceObjects[0] + ')',
                    pointsToMany: Boolean(field.relationshipName) && field.referenceObjects.length > 1
                };
            })
            .filter((row) => row.canChoose || row.canOpen || row.isUsed);
    }

    get rows() {
        return this.matchingRows.slice(0, MAX_ROWS);
    }

    get hasRows() {
        return this.rows.length > 0;
    }

    get isCut() {
        return this.matchingRows.length > MAX_ROWS;
    }

    get cutMessage() {
        return 'Showing the first ' + MAX_ROWS + ' of ' + this.matchingRows.length + ' fields. Type in the search box to narrow the list.';
    }

    handleSearch(event) {
        event.stopPropagation();
        this.searchText = event.detail.value || '';
    }

    /** Goes back to a step in the trail. */
    handleCrumb(event) {
        const index = Number(event.currentTarget.dataset.index);
        if (index === this.trail.length - 1) {
            return;
        }
        this.trail = this.trail.slice(0, index + 1);
        this.showCurrent();
    }

    /** The + button: lists the parent record's fields instead. */
    handleOpen(event) {
        const field = this.fields.find((item) => item.apiName === event.currentTarget.dataset.field);
        if (!field || field.referenceObjects.length !== 1) {
            return;
        }
        this.trail = [...this.trail, { objectName: field.referenceObjects[0], relationshipName: field.relationshipName }];
        this.showCurrent();
    }

    /** Ticks or unticks one field. Ticks stay while the person moves between parent records. */
    handleTick(event) {
        event.stopPropagation();
        const path = event.currentTarget.dataset.path;
        const { [path]: removed, ...rest } = this.ticked;
        this.ticked = event.detail.checked ? { ...rest, [path]: true } : rest;
    }

    /** Hands back every ticked field. */
    handleDone() {
        announce(this, 'apply', { values: Object.keys(this.ticked) });
    }

    handleChoose(event) {
        announce(this, 'select', { value: event.currentTarget.dataset.path });
    }

    handleClose() {
        announce(this, 'close');
    }
}