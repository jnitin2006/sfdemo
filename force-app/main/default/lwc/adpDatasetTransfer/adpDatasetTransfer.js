import { LightningElement, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import hasDesignerPermission from '@salesforce/customPermission/ADP_SOQL_Designer';
import getDatasets from '@salesforce/apex/ADP_DatasetTransferController.getDatasets';
import exportDatasets from '@salesforce/apex/ADP_DatasetTransferController.exportDatasets';
import importDatasets from '@salesforce/apex/ADP_DatasetTransferController.importDatasets';
import { readableError } from 'c/adpStudioUtils';

const EXPORT_FILE_NAME = 'adp-datasets.json';
const SKIP = 'SKIP';
const REPLACE = 'REPLACE';
const CLASH_OPTIONS = [
    { label: 'Skip it and keep the one I have', value: SKIP },
    { label: 'Replace it (only if it is switched off)', value: REPLACE }
];
const DATASET_COLUMNS = [
    { label: 'Dataset', fieldName: 'name', type: 'text' },
    { label: 'Searches', fieldName: 'objectApiName', type: 'text' },
    { label: 'Switched on', fieldName: 'isActive', type: 'boolean' },
    { label: 'Records at last count', fieldName: 'lastPreviewCount', type: 'number' }
];
const RESULT_COLUMNS = [
    { label: 'Dataset', fieldName: 'name', type: 'text' },
    { label: 'Result', fieldName: 'statusLabel', type: 'text', initialWidth: 120 },
    { label: 'What happened', fieldName: 'message', type: 'text', wrapText: true }
];
const STATUS_LABELS = { CREATED: 'Created', REPLACED: 'Replaced', SKIPPED: 'Skipped', FAILED: 'Failed' };

/**
 * Moves datasets between orgs. Export saves the chosen datasets into a file; Import reads such a file and
 * creates the datasets here, fully checked and switched off. Nothing in the file is trusted: every dataset
 * goes through the same checks as a normal save in SOQL Studio.
 */
export default class AdpDatasetTransfer extends LightningElement {
    datasetColumns = DATASET_COLUMNS;
    resultColumns = RESULT_COLUMNS;
    clashOptions = CLASH_OPTIONS;

    datasets = [];
    selectedIds = [];
    exportError;
    isExporting = false;

    fileName;
    fileText;
    onNameClash = SKIP;
    importError;
    importResults = [];
    isImporting = false;

    wiredDatasets;

    @wire(getDatasets)
    wiredList(result) {
        this.wiredDatasets = result;
        if (result.data) {
            this.datasets = result.data;
        } else if (result.error) {
            this.exportError = readableError(result.error);
        }
    }

    // ------------------------------------------------------------------ export

    get hasDatasets() {
        return this.datasets.length > 0;
    }

    get exportDisabled() {
        return this.selectedIds.length === 0 || this.isExporting;
    }

    handleSelection(event) {
        this.selectedIds = event.detail.selectedRows.map((row) => row.datasetId);
    }

    async handleExport() {
        this.isExporting = true;
        this.exportError = undefined;
        try {
            const text = await exportDatasets({ datasetIds: this.selectedIds });
            this.download(text);
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Export ready',
                    message: this.selectedIds.length + ' dataset(s) saved to ' + EXPORT_FILE_NAME + '.',
                    variant: 'success'
                })
            );
        } catch (error) {
            this.exportError = readableError(error);
        } finally {
            this.isExporting = false;
        }
    }

    /** Hands the file text to the browser as a download. */
    download(text) {
        const address = URL.createObjectURL(new Blob([text], { type: 'application/json' }));
        const link = document.createElement('a');
        link.href = address;
        link.download = EXPORT_FILE_NAME;
        document.body.appendChild(link);
        link.click();
        document.body.removeChild(link);
        URL.revokeObjectURL(address);
    }

    // ------------------------------------------------------------------ import

    get canImport() {
        return Boolean(hasDesignerPermission);
    }

    get noPermission() {
        return !this.canImport;
    }

    get importDisabled() {
        return !this.canImport || !this.fileText || this.isImporting;
    }

    get hasResults() {
        return this.importResults.length > 0;
    }

    get fileLabel() {
        return this.fileName ? 'Chosen file: ' + this.fileName : 'No file chosen yet.';
    }

    handleClash(event) {
        this.onNameClash = event.detail.value;
    }

    handleFile(event) {
        const file = event.target.files && event.target.files[0];
        this.fileText = undefined;
        this.fileName = undefined;
        this.importResults = [];
        this.importError = undefined;
        if (!file) {
            return;
        }
        const reader = new FileReader();
        reader.onload = () => {
            this.fileText = String(reader.result);
            this.fileName = file.name;
        };
        reader.onerror = () => {
            this.importError = 'The file could not be read. Try choosing it again.';
        };
        reader.readAsText(file);
    }

    async handleImport() {
        this.isImporting = true;
        this.importError = undefined;
        this.importResults = [];
        try {
            const rows = await importDatasets({ fileText: this.fileText, onNameClash: this.onNameClash });
            this.importResults = rows.map((row, index) => ({
                ...row,
                key: 'row-' + index,
                statusLabel: STATUS_LABELS[row.status] || row.status
            }));
            await refreshApex(this.wiredDatasets);
        } catch (error) {
            this.importError = readableError(error);
        } finally {
            this.isImporting = false;
        }
    }
}