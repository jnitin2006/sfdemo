import { LightningElement, api, wire } from 'lwc';
import getObjectChoices from '@salesforce/apex/ADP_SoqlStudioController.getObjectChoices';
import { asOptions, readableError, announce } from 'c/adpStudioUtils';

/**
 * Dropdown of the objects the person may search (the FROM part of a query).
 * Announces "change" with { value } when the person picks one.
 */
export default class AdpObjectPicker extends LightningElement {
    /** The chosen object's API name. */
    @api value;
    /** Text shown above the dropdown. */
    @api label = 'Search in (object)';
    /** Turns the dropdown off, for example once child lists depend on the choice. */
    @api disabled = false;

    options = [];
    errorMessage;

    @wire(getObjectChoices)
    wiredChoices({ data, error }) {
        if (data) {
            this.options = asOptions(data);
            this.errorMessage = undefined;
        } else if (error) {
            this.errorMessage = readableError(error);
        }
    }

    handleChange(event) {
        event.stopPropagation();
        announce(this, 'change', { value: event.detail.value });
    }
}