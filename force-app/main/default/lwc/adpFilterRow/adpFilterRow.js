import { LightningElement, api } from 'lwc';
import getFieldChoices from '@salesforce/apex/ADP_SoqlStudioController.getFieldChoices';
import getFilterChoices from '@salesforce/apex/ADP_SoqlStudioController.getFilterChoices';
import {
    RECIPE,
    NO_VALUE_COMPARISONS,
    SUBQUERY_COMPARISONS,
    asOptions,
    emptyFilterGroup,
    readableError,
    announce
} from 'c/adpStudioUtils';

const DISTANCE = 'DISTANCE';
const DISTANCE_UNITS = [
    { label: 'Miles', value: 'MILES' },
    { label: 'Kilometers', value: 'KILOMETERS' }
];

/**
 * One filter in the WHERE part: field, special handling (only when the field offers it), comparison and value.
 * For "is in the result of another query" comparisons it also lets the person build that smaller query.
 * Announces "change" with { condition } and "remove" with no detail.
 */
export default class AdpFilterRow extends LightningElement {
    /** The object the field path starts from. */
    @api objectApiName;
    /** True when a "found by another query" comparison may be offered (not allowed inside such a query). */
    @api allowSubquery = false;

    functionOptions = [];
    comparisonOptions = [];
    filterChoices;
    errorMessage;
    _condition;
    _loadedFor = '';

    /** The filter as saved in the recipe. */
    @api
    get condition() {
        return this._condition;
    }
    set condition(newValue) {
        this._condition = newValue;
        this.loadChoices();
    }

    // ------------------------------------------------------------------ what to show

    get hasField() {
        return Boolean(this._condition && this._condition.fieldPath);
    }

    get lineClass() {
        return this.hasField && this.hasFunctionChoices ? 'fr__line fr__line_fn' : 'fr__line';
    }

    get hasFunctionChoices() {
        return this.functionOptions.length > 1;
    }

    get functionValue() {
        return (this._condition && this._condition.fieldFunction) || RECIPE.NONE;
    }

    get isDistance() {
        return this.functionValue === DISTANCE;
    }

    get distanceUnitOptions() {
        return DISTANCE_UNITS;
    }

    get unitValue() {
        return (this._condition && this._condition.unitOfDistance) || 'MILES';
    }

    get isSubquery() {
        return Boolean(this._condition && SUBQUERY_COMPARISONS.includes(this._condition.comparison));
    }

    get showValue() {
        return this.hasField && Boolean(this._condition.comparison) && !this.isSubquery;
    }

    get subquery() {
        return this._condition && this._condition.subquery;
    }

    get subqueryObject() {
        return this.subquery ? this.subquery.fromObject : '';
    }

    get subqueryHasObject() {
        return Boolean(this.subqueryObject);
    }

    // ------------------------------------------------------------------ loading choices

    /** Asks for what the chosen field and special handling allow; skipped when nothing relevant changed. */
    async loadChoices() {
        const condition = this._condition;
        const loadKey = condition ? condition.fieldPath + '|' + condition.fieldFunction : '';
        if (loadKey === this._loadedFor) {
            return;
        }
        this._loadedFor = loadKey;
        this.errorMessage = undefined;
        if (!condition || !condition.fieldPath || !this.objectApiName) {
            this.functionOptions = [];
            this.comparisonOptions = [];
            this.filterChoices = undefined;
            return;
        }
        try {
            const [fieldChoices, filterChoices] = await Promise.all([
                getFieldChoices({ objectApiName: this.objectApiName, fieldPath: condition.fieldPath }),
                getFilterChoices({
                    objectApiName: this.objectApiName,
                    fieldPath: condition.fieldPath,
                    filterFunction: condition.fieldFunction || RECIPE.NONE
                })
            ]);
            if (loadKey !== this._loadedFor) {
                return;
            }
            this.functionOptions = asOptions(fieldChoices.filterFunctions);
            this.filterChoices = filterChoices;
            this.comparisonOptions = asOptions(filterChoices.comparisons).filter(
                (option) => this.allowSubquery || !SUBQUERY_COMPARISONS.includes(option.value)
            );
        } catch (error) {
            this.errorMessage = readableError(error);
        }
    }

    // ------------------------------------------------------------------ changes

    /** Sends a changed copy of the filter to the parent group. */
    publish(patch) {
        announce(this, 'change', { condition: { ...this._condition, ...patch } });
    }

    handleField(event) {
        if (event.detail.value === this._condition.fieldPath) {
            return;
        }
        this.publish({
            fieldPath: event.detail.value,
            fieldFunction: RECIPE.NONE,
            comparison: '',
            values: [],
            subquery: undefined
        });
    }

    handleFunction(event) {
        this.publish({ fieldFunction: event.detail.value, comparison: '', values: [], subquery: undefined });
    }

    handleComparison(event) {
        const comparison = event.detail.value;
        const patch = { comparison };
        if (NO_VALUE_COMPARISONS.includes(comparison) || SUBQUERY_COMPARISONS.includes(comparison)) {
            patch.values = [];
        }
        if (SUBQUERY_COMPARISONS.includes(comparison)) {
            patch.subquery = this.subquery || { selectFieldName: '', fromObject: '', filter: emptyFilterGroup() };
        } else {
            patch.subquery = undefined;
        }
        this.publish(patch);
    }

    handleValues(event) {
        this.publish({ values: event.detail.values });
    }

    handleLatitude(event) {
        this.publish({ latitude: this.toNumber(event.detail.value) });
    }

    handleLongitude(event) {
        this.publish({ longitude: this.toNumber(event.detail.value) });
    }

    handleUnit(event) {
        this.publish({ unitOfDistance: event.detail.value });
    }

    handleSubqueryObject(event) {
        this.publish({
            subquery: { selectFieldName: '', fromObject: event.detail.value, filter: emptyFilterGroup() }
        });
    }

    handleSubqueryField(event) {
        this.publish({ subquery: { ...this.subquery, selectFieldName: event.detail.value } });
    }

    handleSubqueryFilter(event) {
        if (!event.detail || event.detail.group === undefined) {
            return;
        }
        this.publish({ subquery: { ...this.subquery, filter: event.detail.group } });
    }

    handleRemove() {
        announce(this, 'remove');
    }

    /** Turns typed text into a number, or nothing when it is empty. */
    toNumber(text) {
        return text === '' || text === null || text === undefined ? undefined : Number(text);
    }
}