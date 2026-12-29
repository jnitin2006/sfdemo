import { LightningElement, api } from 'lwc';
import getFieldChoices from '@salesforce/apex/ADP_SoqlStudioController.getFieldChoices';
import { RECIPE, asOptions, readableError, announce, moveItem, removeAt, replaceAt } from 'c/adpStudioUtils';

/**
 * The "Fields" tab of a query block: which fields to show (the SELECT part).
 * The person picks a field, presses Add, and can then change how each field is shown (for example
 * as its label) or remove it. Announces "change" with { selection } in the recipe's shape.
 */
export default class AdpSelectPanel extends LightningElement {
    /** The object the fields belong to. */
    @api objectApiName;
    /** What is chosen so far: { fields: [{ fieldPath, fieldFunction }] }. */
    @api selection = { fields: [] };

    errorMessage;
    functionOptionsByPath = {};

    get fields() {
        return (this.selection && this.selection.fields) || [];
    }

    get chosenPaths() {
        return this.fields.map((item) => item.fieldPath);
    }

    get rows() {
        return this.fields.map((item, index) => ({
            key: item.fieldPath,
            index,
            fieldPath: item.fieldPath,
            fieldFunction: item.fieldFunction || RECIPE.NONE,
            functionOptions: this.menuOptions(item),
        }));
    }

    /** The "show as" choices for one field, ready for its menu. A single choice means there is nothing to pick. */
    menuOptions(item) {
        const choices = this.functionOptionsByPath[item.fieldPath] || [];
        const current = item.fieldFunction || RECIPE.NONE;
        return choices.length > 1
            ? choices.map((choice) => ({
                  value: choice.value,
                  label: 'Show as: ' + choice.label,
                  menuValue: 'fn:' + choice.value,
                  isChosen: choice.value === current
              }))
            : [];
    }

    get showEmptyHint() {
        return !this.hasRows;
    }

    get hasRows() {
        return this.fields.length > 0;
    }

    get noObject() {
        return !this.objectApiName;
    }

    connectedCallback() {
        this.fields.forEach((item) => this.loadFunctionOptions(item.fieldPath));
    }

    /** Looks up how a field may be shown (as stored, as its label, and so on). */
    async loadFunctionOptions(fieldPath) {
        if (this.functionOptionsByPath[fieldPath] || !this.objectApiName) {
            return;
        }
        try {
            const choices = await getFieldChoices({ objectApiName: this.objectApiName, fieldPath });
            this.functionOptionsByPath = { ...this.functionOptionsByPath, [fieldPath]: asOptions(choices.selectFunctions) };
        } catch (error) {
            this.errorMessage = readableError(error);
        }
    }

    /**
     * The pop-up hands back every ticked field. Fields that stay keep their place and their "show as" choice,
     * fields that were unticked are dropped, and newly ticked fields are added at the end.
     */
    handleFieldsChosen(event) {
        event.stopPropagation();
        const values = event.detail.values || [];
        const kept = this.fields.filter((item) => values.includes(item.fieldPath));
        const added = values
            .filter((path) => !this.chosenPaths.includes(path))
            .map((path) => ({ fieldPath: path, fieldFunction: RECIPE.NONE }));
        added.forEach((item) => this.loadFunctionOptions(item.fieldPath));
        this.publish([...kept, ...added]);
    }

    /** One menu on a chip: move it earlier or later, or choose how the field is shown. */
    handleMenu(event) {
        event.stopPropagation();
        const index = Number(event.target.dataset.index);
        const [kind, value] = String(event.detail.value).split(':');
        if (kind === 'fn') {
            this.publish(replaceAt(this.fields, index, { fieldFunction: value }));
        } else if (kind === 'move') {
            const reordered = moveItem(this.fields, index, Number(value));
            if (reordered) {
                this.publish(reordered);
            }
        }
    }

    handleRemove(event) {
        this.publish(removeAt(this.fields, Number(event.target.dataset.index)));
    }

    publish(fields) {
        this.errorMessage = undefined;
        announce(this, 'change', { selection: { ...this.selection, fields } });
    }
}