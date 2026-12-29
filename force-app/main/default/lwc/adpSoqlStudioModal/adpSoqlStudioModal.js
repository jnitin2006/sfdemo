import { api } from 'lwc';
import LightningModal from 'lightning/modal';

/**
 * Shows SOQL Studio in a popup. Open it with AdpSoqlStudioModal.open({ size: 'full', recordId }).
 * The popup closes with { datasetId, warnings } after a save, or with nothing after Cancel.
 */
export default class AdpSoqlStudioModal extends LightningModal {
    /** The dataset to edit. Leave empty to build a new one. */
    @api recordId;

    handleSaved(event) {
        this.close(event.detail);
    }

    handleCancel() {
        this.close();
    }
}