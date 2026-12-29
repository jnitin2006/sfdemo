import { LightningElement, api, wire } from 'lwc';
import { getRecord, notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import hasDesignerPermission from '@salesforce/customPermission/ADP_SOQL_Designer';
import IS_ACTIVE from '@salesforce/schema/ADP_Dataset__c.Is_Active__c';
import GENERATED_SOQL from '@salesforce/schema/ADP_Dataset__c.Generated_SOQL__c';
import OBJECT_NAME from '@salesforce/schema/ADP_Dataset__c.Object_API_Name__c';
import PREVIEW_COUNT from '@salesforce/schema/ADP_Dataset__c.Last_Preview_Count__c';
import VALIDATED_ON from '@salesforce/schema/ADP_Dataset__c.Last_Validated_On__c';
import activateDataset from '@salesforce/apex/ADP_SoqlStudioController.activateDataset';
import deactivateDataset from '@salesforce/apex/ADP_SoqlStudioController.deactivateDataset';
import countDataset from '@salesforce/apex/ADP_SoqlStudioController.countDataset';
import AdpSoqlStudioModal from 'c/adpSoqlStudioModal';
import { readableError } from 'c/adpStudioUtils';

const FIELDS = [IS_ACTIVE, GENERATED_SOQL, OBJECT_NAME, PREVIEW_COUNT, VALIDATED_ON];

/**
 * Summary card for a dataset record page: whether it is switched on, the query SOQL Studio built, the last
 * record count, and the buttons to edit it, switch it on or switch it off.
 */
export default class AdpDatasetSummary extends LightningElement {
    /** The dataset shown (filled in by Salesforce on a record page). */
    @api recordId;

    dataset;
    loadError;
    isWorking = false;
    isCounting = false;
    countedNow;
    countMessage;
    actionError;

    @wire(getRecord, { recordId: '$recordId', fields: FIELDS })
    wiredDataset({ data, error }) {
        if (data) {
            this.dataset = data.fields;
            this.loadError = undefined;
        } else if (error) {
            this.loadError = readableError(error);
        }
    }

    get isLoaded() {
        return Boolean(this.dataset);
    }

    get isOn() {
        return Boolean(this.dataset && this.dataset[IS_ACTIVE.fieldApiName].value);
    }

    get statusLabel() {
        return this.isOn ? 'Switched on' : 'Switched off';
    }

    get statusClass() {
        return this.isOn ? 'slds-badge slds-theme_success' : 'slds-badge';
    }

    get generatedSoql() {
        return this.dataset ? this.dataset[GENERATED_SOQL.fieldApiName].value : undefined;
    }

    get hasQuery() {
        return Boolean(this.generatedSoql);
    }

    get objectName() {
        return this.dataset ? this.dataset[OBJECT_NAME.fieldApiName].value : undefined;
    }

    /** The number just counted on this page, or the number remembered with the dataset. */
    get previewCount() {
        const remembered = this.dataset ? this.dataset[PREVIEW_COUNT.fieldApiName].value : null;
        const count = this.countedNow !== undefined ? this.countedNow : remembered;
        return count === null || count === undefined ? 'Not counted yet' : String(count);
    }

    get countDisabled() {
        return this.isCounting || this.isWorking || !this.hasQuery;
    }

    get validatedOn() {
        return this.dataset ? this.dataset[VALIDATED_ON.fieldApiName].value : undefined;
    }

    get canDesign() {
        return Boolean(hasDesignerPermission);
    }

    get editDisabled() {
        return !this.canDesign || this.isOn || this.isWorking;
    }

    get switchOnDisabled() {
        return !this.canDesign || this.isOn || this.isWorking || !this.hasQuery;
    }

    get switchOffDisabled() {
        return !this.canDesign || !this.isOn || this.isWorking;
    }

    get editHint() {
        if (!this.canDesign) {
            return 'Only people with the ADP SOQL Designer permission can edit datasets.';
        }
        return this.isOn ? 'This dataset is switched on, so it is locked. Switch it off to edit it.' : '';
    }

    /** Opens SOQL Studio in a popup for this dataset, and refreshes the page when something was saved. */
    async handleEdit() {
        const result = await AdpSoqlStudioModal.open({ size: 'full', recordId: this.recordId });
        if (result && result.datasetId) {
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        }
    }

    /** Counts the records the saved query matches (it can be slow on large objects, so only on request). */
    async handleCount() {
        this.isCounting = true;
        this.actionError = undefined;
        this.countMessage = undefined;
        try {
            const count = await countDataset({ datasetId: this.recordId });
            this.countedNow = count === null ? undefined : count;
            if (count === null) {
                this.countMessage = 'The records could not be counted. The query may be too large to count quickly.';
            }
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        } catch (error) {
            this.actionError = readableError(error);
        } finally {
            this.isCounting = false;
        }
    }

    handleSwitchOn() {
        return this.runAction(
            () => activateDataset({ datasetId: this.recordId }),
            'Dataset switched on',
            'The query passed all checks and the dataset is now locked and ready for jobs.'
        );
    }

    handleSwitchOff() {
        return this.runAction(
            () => deactivateDataset({ datasetId: this.recordId }),
            'Dataset switched off',
            'You can edit it again in SOQL Studio.'
        );
    }

    /** Runs a switch action, shows the result as a message, and refreshes the page data. */
    async runAction(action, title, message) {
        this.isWorking = true;
        this.actionError = undefined;
        try {
            await action();
            this.dispatchEvent(new ShowToastEvent({ title, message, variant: 'success' }));
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        } catch (error) {
            this.actionError = readableError(error);
        } finally {
            this.isWorking = false;
        }
    }
}