import { LightningElement, api } from 'lwc';
import getChildListOptions from '@salesforce/apex/ADP_SoqlStudioController.getChildListOptions';
import { readableError, announce } from 'c/adpStudioUtils';

/**
 * Dropdown of the child lists of an object (for example the Contacts of an Account).
 * Announces "change" with { value, childObject } when the person picks one.
 */
export default class AdpRelationshipPicker extends LightningElement {
    /** The chosen child list's relationship name. */
    @api value;
    /** Text shown above the dropdown. */
    @api label = 'Child list';
    /** Names of child lists already used, so they are not offered twice. */
    @api usedNames = [];

    options = [];
    errorMessage;
    childObjects = {};
    _objectApiName;

    /** The parent object whose child lists are offered. */
    @api
    get objectApiName() {
        return this._objectApiName;
    }
    set objectApiName(newValue) {
        if (newValue === this._objectApiName) {
            return;
        }
        this._objectApiName = newValue;
        this.load();
    }

    get visibleOptions() {
        const used = new Set(this.usedNames || []);
        return this.options.filter((option) => !used.has(option.value) || option.value === this.value);
    }

    get isDisabled() {
        return !this._objectApiName;
    }

    async load() {
        this.options = [];
        this.childObjects = {};
        this.errorMessage = undefined;
        if (!this._objectApiName) {
            return;
        }
        try {
            const lists = await getChildListOptions({ objectApiName: this._objectApiName });
            this.options = lists.map((item) => ({
                label: item.label + ' (' + item.childObject + ')',
                value: item.relationshipName
            }));
            lists.forEach((item) => {
                this.childObjects[item.relationshipName] = item.childObject;
            });
        } catch (error) {
            this.errorMessage = readableError(error);
        }
    }

    handleChange(event) {
        event.stopPropagation();
        const value = event.detail.value;
        announce(this, 'change', { value, childObject: this.childObjects[value] });
    }
}