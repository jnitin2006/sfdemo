import { LightningElement, api } from 'lwc';
import { RECIPE, newKey, announce, moveItem, removeAt, replaceAt } from 'c/adpStudioUtils';

const DIRECTION_OPTIONS = [
    { label: 'A–Z', title: 'A to Z, smallest first', value: 'ASCENDING' },
    { label: 'Z–A', title: 'Z to A, largest first', value: 'DESCENDING' }
];
const EMPTY_PLACEMENT_OPTIONS = [
    { label: 'Auto', title: 'Let Salesforce decide where empty values go', value: 'DEFAULT_ORDER' },
    { label: 'Empty 1st', title: 'Empty values come first', value: 'NULLS_FIRST' },
    { label: 'Empty last', title: 'Empty values come last', value: 'NULLS_LAST' }
];

/**
 * The "Sort" tab of a query block: how the results are ordered (the ORDER BY part).
 * Announces "change" with { orderBy } in the recipe's shape.
 */
/** Marks which choice is on, so a row can draw its choices as a small switch (no dropdown to be clipped by the card). */
function choicesFor(options, current) {
    return options.map((option) => ({
        ...option,
        pressed: option.value === current,
        className: option.value === current ? 'ob__seg-btn ob__seg-btn_on' : 'ob__seg-btn'
    }));
}

export default class AdpOrderByPanel extends LightningElement {
    /** The object the sort fields belong to. */
    @api objectApiName;
    /** The sort rules so far: [{ fieldPath, direction, nullHandling }]. */
    @api orderBy = [];

    get items() {
        return this.orderBy || [];
    }

    get chosenPaths() {
        return this.items.map((item) => item.fieldPath);
    }

    get rows() {
        return this.items.map((item, index) => ({
            key: item.key || item.fieldPath,
            index,
            fieldPath: item.fieldPath,
            directionChoices: choicesFor(DIRECTION_OPTIONS, item.direction || RECIPE.ASCENDING),
            emptyChoices: choicesFor(EMPTY_PLACEMENT_OPTIONS, item.nullHandling || RECIPE.DEFAULT_ORDER),
            position: index + 1
        }));
    }

    get hasRows() {
        return this.items.length > 0;
    }

    get noObject() {
        return !this.objectApiName;
    }

    /**
     * The pop-up hands back every ticked field. Rules that stay keep their order and settings, unticked ones
     * are dropped, and newly ticked fields become new rules at the end.
     */
    handleFieldsChosen(event) {
        event.stopPropagation();
        const values = event.detail.values || [];
        const kept = this.items.filter((item) => values.includes(item.fieldPath));
        const added = values
            .filter((path) => !this.chosenPaths.includes(path))
            .map((path) => ({ key: newKey(), fieldPath: path, direction: RECIPE.ASCENDING, nullHandling: RECIPE.DEFAULT_ORDER }));
        this.publish([...kept, ...added]);
    }

    handleDirection(event) {
        this.updateItem(event, { direction: event.currentTarget.dataset.value });
    }

    handleEmptyPlacement(event) {
        this.updateItem(event, { nullHandling: event.currentTarget.dataset.value });
    }

    handleRemove(event) {
        this.publish(removeAt(this.items, Number(event.target.dataset.index)));
    }

    handleMove(event) {
        const reordered = moveItem(this.items, Number(event.target.dataset.index), Number(event.target.dataset.step));
        if (reordered) {
            this.publish(reordered);
        }
    }

    /** Changes one sort rule and sends the new list on. */
    updateItem(event, patch) {
        this.publish(replaceAt(this.items, Number(event.currentTarget.dataset.index), patch));
    }

    publish(orderBy) {
        announce(this, 'change', { orderBy });
    }
}