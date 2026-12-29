import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';

const DATASET_OBJECT = 'ADP_Dataset__c';

/**
 * Shows SOQL Studio as a full page. It is the target of the dataset New and Edit actions, and it can also
 * be placed on a Lightning app or home page. After a save it opens the saved dataset; after Cancel it goes
 * back to where the person came from (the dataset, or the dataset list).
 */
export default class AdpSoqlStudioPage extends NavigationMixin(LightningElement) {
    /** The dataset to edit. Leave empty to build a new one. */
    @api recordId;

    handleSaved(event) {
        this.openRecord(event.detail.datasetId);
    }

    handleCancel() {
        if (this.recordId) {
            this.openRecord(this.recordId);
        } else {
            this[NavigationMixin.Navigate]({
                type: 'standard__objectPage',
                attributes: { objectApiName: DATASET_OBJECT, actionName: 'home' }
            });
        }
    }

    /** Opens a dataset's record page. */
    openRecord(datasetId) {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: datasetId, objectApiName: DATASET_OBJECT, actionName: 'view' }
        });
    }
}