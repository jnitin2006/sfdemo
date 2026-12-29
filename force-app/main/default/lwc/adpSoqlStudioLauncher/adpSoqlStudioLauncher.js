import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import AdpSoqlStudioModal from 'c/adpSoqlStudioModal';

const DATASET_OBJECT = 'ADP_Dataset__c';

/**
 * A button that opens SOQL Studio in a popup. Place it on a dataset record page to edit that dataset,
 * or on an app or home page to start a new one. After a save it opens the saved dataset.
 */
export default class AdpSoqlStudioLauncher extends NavigationMixin(LightningElement) {
    /** Filled in by Salesforce on a dataset record page. Empty elsewhere. */
    @api recordId;

    get buttonLabel() {
        return this.recordId ? 'Edit in SOQL Studio' : 'New dataset in SOQL Studio';
    }

    async handleOpen() {
        const result = await AdpSoqlStudioModal.open({ size: 'full', recordId: this.recordId });
        if (result && result.datasetId) {
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: { recordId: result.datasetId, objectApiName: DATASET_OBJECT, actionName: 'view' }
            });
        }
    }
}