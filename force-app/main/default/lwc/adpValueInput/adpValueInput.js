import { LightningElement, api, wire } from 'lwc';
import getDateLiteralChoices from '@salesforce/apex/ADP_SoqlStudioController.getDateLiteralChoices';
import { RECIPE, NO_VALUE_COMPARISONS, LIST_COMPARISONS, asOptions, announce } from 'c/adpStudioUtils';

const TYPE_PICKLIST = ['PICKLIST', 'MULTI_PICKLIST'];
const TYPE_DATE = 'DATE_ONLY';
const TYPE_DATE_TIME = 'DATE_TIME';
const TYPE_NUMBER = 'NUMERIC';
const TYPE_YES_NO = 'BOOLEAN_FLAG';
/** Dropdown choice meaning "type an exact date" (as opposed to a date word like Today). */
const EXACT = 'EXACT';
const WORD = 'WORD';
const YES_NO_OPTIONS = [
    { label: 'Yes (true)', value: 'true' },
    { label: 'No (false)', value: 'false' }
];
const DATE_KIND_OPTIONS = [
    { label: 'A specific date', value: EXACT },
    { label: 'A date word (Today, Last month...)', value: WORD }
];

/**
 * The value part of one filter row. It shows the right kind of input for the chosen field and comparison:
 * a picklist for picklist fields, a date picker for dates, a yes/no choice for checkboxes, a number box for
 * numbers, and a text box only for text fields. Announces "change" with { values } in the recipe's shape.
 */
export default class AdpValueInput extends LightningElement {
    /** What the field allows: { dataType, valueKinds, picklistValues }. */
    @api filterChoices;
    /** The comparison chosen (for example EQUALS or IN_LIST). */
    @api comparison;
    /** The values chosen so far, in the recipe's shape: [{ kind, text, literalNumber }]. */
    @api values = [];

    dateWords = [];

    @wire(getDateLiteralChoices)
    wiredDateWords({ data }) {
        if (data) {
            this.dateWords = data;
        }
    }

    // ------------------------------------------------------------------ what to show

    get dataType() {
        return this.filterChoices ? this.filterChoices.dataType : undefined;
    }

    get needsNoValue() {
        return !this.comparison || NO_VALUE_COMPARISONS.includes(this.comparison);
    }

    get isList() {
        return LIST_COMPARISONS.includes(this.comparison);
    }

    get isPicklistDual() {
        return this.isPicklist && this.isList;
    }

    get isPicklist() {
        return TYPE_PICKLIST.includes(this.dataType) && this.picklistOptions.length > 0;
    }

    get picklistOptions() {
        return asOptions(this.filterChoices && this.filterChoices.picklistValues);
    }

    get selectedPicklistValues() {
        return (this.values || []).map((item) => item.text);
    }

    get showRows() {
        return !this.needsNoValue && !this.isPicklistDual;
    }

    get canAddRow() {
        return this.isList && !this.isPicklistDual;
    }

    get dateKindOptions() {
        return DATE_KIND_OPTIONS;
    }

    get dateWordOptions() {
        return this.dateWords.map((word) => ({ label: word.label, value: word.value }));
    }

    /** The recipe's kind for a typed value of this field's family. */
    get typedKind() {
        switch (this.dataType) {
            case TYPE_NUMBER:
                return RECIPE.NUMBER_VALUE;
            case TYPE_YES_NO:
                return RECIPE.BOOLEAN_VALUE;
            case TYPE_DATE:
                return RECIPE.DATE_VALUE;
            case TYPE_DATE_TIME:
                return RECIPE.DATETIME_VALUE;
            default:
                return RECIPE.TEXT_VALUE;
        }
    }

    /** The rows to draw: always at least one, with flags that say which input to show. */
    get rows() {
        const current = this.values && this.values.length ? this.values : [this.blankValue()];
        const isDate = this.dataType === TYPE_DATE || this.dataType === TYPE_DATE_TIME;
        return current.map((item, index) => {
            const isWord = item.kind === RECIPE.DATE_LITERAL;
            const word = isWord ? this.dateWords.find((choice) => choice.value === item.text) : undefined;
            return {
                key: 'value-' + index,
                index,
                text: item.text,
                literalNumber: item.literalNumber,
                dateKind: isWord ? WORD : EXACT,
                isDateRow: isDate,
                showDateWord: isDate && isWord,
                showDateNumber: isDate && isWord && Boolean(word && word.needsNumber),
                showExactDate: isDate && !isWord && this.dataType === TYPE_DATE,
                showExactDateTime: isDate && !isWord && this.dataType === TYPE_DATE_TIME,
                showYesNo: !isDate && this.dataType === TYPE_YES_NO,
                showNumber: !isDate && this.dataType === TYPE_NUMBER,
                showPicklist: !isDate && this.isPicklist,
                showText:
                    !isDate &&
                    this.dataType !== TYPE_YES_NO &&
                    this.dataType !== TYPE_NUMBER &&
                    !this.isPicklist,
                canRemove: this.isList && current.length > 1
            };
        });
    }

    get yesNoOptions() {
        return YES_NO_OPTIONS;
    }

    // ------------------------------------------------------------------ changes

    blankValue() {
        return { kind: this.typedKind, text: '' };
    }

    /** Sends the new list of values to the parent component. */
    publish(values) {
        announce(this, 'change', { values });
    }

    /** Replaces one value with an updated copy and publishes the list. */
    updateRow(index, patch) {
        const list = (this.values && this.values.length ? this.values : [this.blankValue()]).map((item) => ({ ...item }));
        list[index] = { ...list[index], ...patch };
        this.publish(list);
    }

    handleText(event) {
        this.updateRow(Number(event.target.dataset.index), { text: event.detail.value });
    }

    handleNumber(event) {
        this.updateRow(Number(event.target.dataset.index), { text: event.detail.value === null ? '' : String(event.detail.value) });
    }

    handleDateKind(event) {
        const isWord = event.detail.value === WORD;
        this.updateRow(Number(event.target.dataset.index), {
            kind: isWord ? RECIPE.DATE_LITERAL : this.typedKind,
            text: '',
            literalNumber: undefined
        });
    }

    handleDateWord(event) {
        this.updateRow(Number(event.target.dataset.index), { text: event.detail.value, literalNumber: undefined });
    }

    handleDateWordNumber(event) {
        const typed = parseInt(event.detail.value, 10);
        this.updateRow(Number(event.target.dataset.index), { literalNumber: Number.isNaN(typed) ? undefined : typed });
    }

    handleDualList(event) {
        this.publish(event.detail.value.map((text) => ({ kind: RECIPE.TEXT_VALUE, text })));
    }

    handleAdd() {
        const list = (this.values || []).map((item) => ({ ...item }));
        if (!list.length) {
            list.push(this.blankValue());
        }
        list.push(this.blankValue());
        this.publish(list);
    }

    handleRemove(event) {
        const removeAt = Number(event.target.dataset.index);
        this.publish((this.values || []).filter((item, position) => position !== removeAt));
    }
}