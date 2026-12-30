import { LightningElement, api, wire } from 'lwc';
import getObjectOptions from '@salesforce/apex/CsvImportController.getObjectOptions';
import getFieldOptions from '@salesforce/apex/CsvImportController.getFieldOptions';
import getParentMatchFields from '@salesforce/apex/CsvImportController.getParentMatchFields';
import canDelete from '@salesforce/apex/CsvImportController.canDelete';
import stageRows from '@salesforce/apex/CsvImportController.stageRows';
import startImport from '@salesforce/apex/CsvImportController.startImport';
import getImportStatus from '@salesforce/apex/CsvImportController.getImportStatus';
import { readableError } from 'c/adpStudioUtils';
import {
    OPERATIONS,
    DATE_FORMATS,
    parseCsv,
    autoMap,
    isLookup,
    matchFieldsFor,
    guessColumn,
    missingRequiredFields,
    chunkRows,
    parseList,
    newImportKey,
    downloadUrl
} from 'c/csvImportUtils';

const STEP_SETUP = 'setup';
const STEP_MAP = 'map';
const STEP_REVIEW = 'review';
const STEP_RUNNING = 'running';
const POLL_MILLISECONDS = 3000;
const DELETE_WORD = 'DELETE';
const ID_FIELD = 'Id';

/**
 * Loads records of any object from a CSV file: insert, update, upsert or delete, with lookups matched by
 * Id, External ID or any other text field of the parent. The file is read in the browser, uploaded in parts
 * and processed by a background job; the screen then shows progress and links to the success and error files.
 * Everything runs with the user's own access. Admins can narrow the choices with the App Builder properties.
 */
export default class CsvImportWizard extends LightningElement {
    @api cardTitle = 'CSV Import';
    /** Comma-separated object API names to offer. Blank offers every object the user can change. */
    @api allowedObjects = '';
    /** Comma-separated operations to offer: Insert, Update, Upsert, Delete. */
    @api allowedOperations = OPERATIONS.join(',');
    @api maxRows = 50000;
    @api defaultBatchSize = 200;
    /** Rows uploaded per request. */
    @api partSize = 2000;

    step = STEP_SETUP;
    error = '';
    busy = false;
    busyText = '';

    objects = [];
    deleteAllowed = false;
    fileName = '';
    headers = [];
    rows = [];
    objectApiName = '';
    operation = '';
    dateFormat = DATE_FORMATS[0].value;
    blanksClearFields = false;
    batchSize;

    fields = [];
    parentFields = {};
    mappings = [];
    matchField = '';
    matchColumn = -1;
    deleteConfirmation = '';

    jobId;
    status;
    pollTimer;

    @wire(getObjectOptions)
    wiredObjects({ data, error }) {
        if (data) {
            const allowed = parseList(this.allowedObjects);
            this.objects = allowed.length ? data.filter((option) => allowed.includes(option.value.toLowerCase())) : data;
        } else if (error) {
            this.error = readableError(error);
        }
    }

    connectedCallback() {
        this.batchSize = this.defaultBatchSize;
        canDelete()
            .then((allowed) => {
                this.deleteAllowed = allowed === true;
            })
            .catch(() => {
                this.deleteAllowed = false;
            });
    }

    disconnectedCallback() {
        this.stopPolling();
    }

    // ---------------------------------------------------------------------------
    // Step flags
    // ---------------------------------------------------------------------------

    get isSetup() {
        return this.step === STEP_SETUP;
    }
    get isMap() {
        return this.step === STEP_MAP;
    }
    get isReview() {
        return this.step === STEP_REVIEW;
    }
    get isRunning() {
        return this.step === STEP_RUNNING;
    }
    get isDelete() {
        return this.operation === 'Delete';
    }
    get needsMatch() {
        return !!this.operation && this.operation !== 'Insert';
    }
    get showMappedCount() {
        return !this.isDelete;
    }
    get showBlankOption() {
        return this.operation === 'Update' || this.operation === 'Upsert';
    }

    // ---------------------------------------------------------------------------
    // Options
    // ---------------------------------------------------------------------------

    get objectOptions() {
        return this.objects.map((option) => ({ label: `${option.label} (${option.value})`, value: option.value }));
    }

    get selectedObject() {
        return this.objects.find((option) => option.value === this.objectApiName);
    }

    get operationOptions() {
        const allowed = parseList(this.allowedOperations);
        const object = this.selectedObject;
        return OPERATIONS.filter((operation) => allowed.includes(operation.toLowerCase()))
            .filter((operation) => {
                if (!object) {
                    return operation !== 'Delete' || this.deleteAllowed;
                }
                switch (operation) {
                    case 'Insert':
                        return object.createable;
                    case 'Update':
                        return object.updateable;
                    case 'Upsert':
                        return object.createable && object.updateable;
                    default:
                        return object.deletable && this.deleteAllowed;
                }
            })
            .map((operation) => ({ label: operation, value: operation }));
    }

    get dateFormatOptions() {
        return DATE_FORMATS;
    }

    get rowCount() {
        return this.rows.length;
    }

    get hasFile() {
        return this.rows.length > 0;
    }

    get setupIncomplete() {
        return !this.hasFile || !this.objectApiName || !this.operation || this.busy;
    }

    get writableFields() {
        return this.fields.filter((field) => {
            if (field.apiName === ID_FIELD) {
                return false;
            }
            if (this.operation === 'Insert') {
                return field.createable;
            }
            if (this.operation === 'Update') {
                return field.updateable;
            }
            return field.createable || field.updateable;
        });
    }

    get fieldOptions() {
        return this.writableFields.map((field) => ({ label: `${field.label} (${field.apiName})`, value: field.apiName }));
    }

    get matchFieldOptions() {
        return matchFieldsFor(this.fields, this.operation).map((field) => ({
            label: `${field.label} (${field.apiName})`,
            value: field.apiName
        }));
    }

    get columnOptions() {
        return this.headers.map((header, column) => ({ label: header || `Column ${column + 1}`, value: String(column) }));
    }

    get matchColumnValue() {
        return this.matchColumn >= 0 ? String(this.matchColumn) : '';
    }

    get mappingRows() {
        return this.mappings.map((mapping) => {
            const field = this.fieldByName(mapping.fieldApiName);
            const header = this.headers[mapping.column] || `Column ${mapping.column + 1}`;
            const lookup = isLookup(field);
            const targets = lookup ? field.referenceTo || [] : [];
            return {
                key: String(mapping.column),
                column: mapping.column,
                header,
                sample: this.rows.length ? this.rows[0][mapping.column] : '',
                fieldApiName: mapping.fieldApiName,
                fieldLabel: `Field for ${header}`,
                isLookup: lookup,
                showParentObject: targets.length > 1,
                parentObject: mapping.parentObject,
                parentObjectLabel: `Parent object for ${header}`,
                parentObjectOptions: targets.map((name) => ({ label: name, value: name })),
                parentMatchField: mapping.parentMatchField,
                parentMatchLabel: `Parent field for ${header}`,
                parentMatchOptions: (this.parentFields[mapping.parentObject] || []).map((option) => ({
                    label: `${option.label} (${option.apiName})`,
                    value: option.apiName
                }))
            };
        });
    }

    get mappedCount() {
        return this.mappings.filter((mapping) => mapping.fieldApiName).length;
    }

    get missingRequired() {
        return this.operation === 'Insert' ? missingRequiredFields(this.writableFields, this.mappings).join(', ') : '';
    }

    get startDisabled() {
        return this.busy || (this.isDelete && this.deleteConfirmation !== DELETE_WORD);
    }

    get objectLabel() {
        const object = this.selectedObject;
        return object ? object.label : this.objectApiName;
    }

    get matchSummary() {
        const field = this.fieldByName(this.matchField);
        return field ? `${field.label}, from column "${this.headers[this.matchColumn]}"` : '';
    }

    get progress() {
        return this.status ? this.status.percent : 0;
    }

    get statusText() {
        if (!this.status) {
            return 'Starting...';
        }
        return `${this.status.status}: ${this.status.batchesProcessed} of ${this.status.totalBatches} batches`;
    }

    get isDone() {
        return !!this.status && this.status.done;
    }

    get resultFiles() {
        return ((this.status && this.status.files) || []).map((file) => ({
            ...file,
            url: downloadUrl(file.contentDocumentId),
            iconName: file.isError ? 'utility:error' : 'utility:success'
        }));
    }

    // ---------------------------------------------------------------------------
    // Setup step
    // ---------------------------------------------------------------------------

    async handleFile(event) {
        const file = event.target.files && event.target.files[0];
        this.error = '';
        this.headers = [];
        this.rows = [];
        this.fileName = '';
        if (!file) {
            return;
        }
        try {
            const parsed = parseCsv(await file.text());
            if (!parsed.headers.length || !parsed.rows.length) {
                this.error = 'The file needs a header row and at least one data row.';
                return;
            }
            if (parsed.rows.length > this.maxRows) {
                this.error = `The file has ${parsed.rows.length} rows. The limit is ${this.maxRows}.`;
                return;
            }
            this.fileName = file.name;
            this.headers = parsed.headers;
            this.rows = parsed.rows;
        } catch {
            this.error = 'The file could not be read as CSV text.';
        }
    }

    handleObjectChange(event) {
        this.objectApiName = event.detail.value;
        if (!this.operationOptions.some((option) => option.value === this.operation)) {
            this.operation = '';
        }
    }

    handleOperationChange(event) {
        this.operation = event.detail.value;
    }

    handleDateFormatChange(event) {
        this.dateFormat = event.detail.value;
    }

    handleBlanksChange(event) {
        this.blanksClearFields = event.target.checked;
    }

    handleBatchSizeChange(event) {
        this.batchSize = Number(event.detail.value);
    }

    async goToMapping() {
        this.error = '';
        const batchSize = Number(this.batchSize);
        if (!Number.isInteger(batchSize) || batchSize < 1 || batchSize > 2000) {
            this.error = 'Batch size must be a whole number between 1 and 2000.';
            return;
        }
        this.setBusy('Reading the fields...');
        try {
            this.fields = await getFieldOptions({ objectApiName: this.objectApiName });
            this.mappings = this.isDelete ? [] : autoMap(this.headers, this.writableFields);
            const matchOptions = matchFieldsFor(this.fields, this.operation);
            const guessed = matchOptions.find((field) => guessColumn(this.headers, field) >= 0) || matchOptions[0];
            this.matchField = this.needsMatch && guessed ? guessed.apiName : '';
            this.matchColumn = this.needsMatch && guessed ? guessColumn(this.headers, guessed) : -1;
            await this.loadParentFields(this.mappings.map((mapping) => mapping.parentObject));
            this.step = STEP_MAP;
        } catch (failure) {
            this.error = readableError(failure);
        } finally {
            this.setBusy('');
        }
    }

    // ---------------------------------------------------------------------------
    // Mapping step
    // ---------------------------------------------------------------------------

    handleMatchFieldChange(event) {
        this.matchField = event.detail.value;
        const column = guessColumn(this.headers, this.fieldByName(this.matchField));
        if (column >= 0) {
            this.matchColumn = column;
        }
    }

    handleMatchColumnChange(event) {
        this.matchColumn = Number(event.detail.value);
    }

    async handleMappingChange(event) {
        const { column, name, value } = event.detail;
        let parentObject;
        this.mappings = this.mappings.map((mapping) => {
            if (mapping.column !== column) {
                return mapping;
            }
            const changed = { ...mapping, [name]: value || '' };
            if (name === 'fieldApiName') {
                const field = this.fieldByName(value);
                changed.parentObject = isLookup(field) ? (field.referenceTo || [])[0] || '' : '';
                changed.parentMatchField = isLookup(field) ? ID_FIELD : '';
            } else if (name === 'parentObject') {
                changed.parentMatchField = ID_FIELD;
            }
            parentObject = changed.parentObject;
            return changed;
        });
        try {
            await this.loadParentFields([parentObject]);
        } catch (failure) {
            this.error = readableError(failure);
        }
    }

    goBackToSetup() {
        this.error = '';
        this.step = STEP_SETUP;
    }

    goToReview() {
        this.error = this.mappingProblem();
        if (!this.error) {
            this.deleteConfirmation = '';
            this.step = STEP_REVIEW;
        }
    }

    mappingProblem() {
        if (this.needsMatch && (!this.matchField || this.matchColumn < 0)) {
            return 'Choose the field that identifies existing records and the column that holds it.';
        }
        if (!this.isDelete && this.mappedCount === 0) {
            return 'Map at least one column to a field.';
        }
        const used = new Set();
        for (const mapping of this.mappings.filter((item) => item.fieldApiName)) {
            if (used.has(mapping.fieldApiName)) {
                return `${this.fieldByName(mapping.fieldApiName).label} is mapped to more than one column.`;
            }
            used.add(mapping.fieldApiName);
            if (isLookup(this.fieldByName(mapping.fieldApiName)) && (!mapping.parentObject || !mapping.parentMatchField)) {
                return `Choose how to find the parent record for column "${this.headers[mapping.column]}".`;
            }
        }
        return '';
    }

    // ---------------------------------------------------------------------------
    // Review and run
    // ---------------------------------------------------------------------------

    handleDeleteConfirmation(event) {
        this.deleteConfirmation = (event.detail.value || '').trim();
    }

    goBackToMapping() {
        this.error = '';
        this.step = STEP_MAP;
    }

    async handleStart() {
        if (this.startDisabled) {
            return;
        }
        this.error = '';
        const importKey = newImportKey();
        const parts = chunkRows(this.rows, this.partSize);
        const partIds = [];
        try {
            for (let i = 0; i < parts.length; i++) {
                this.setBusy(`Uploading rows: part ${i + 1} of ${parts.length}...`);
                // Parts are uploaded one after another to keep each request small and in file order.
                // eslint-disable-next-line no-await-in-loop
                const partId = await stageRows({
                    importKey,
                    partNumber: i + 1,
                    startRow: parts[i].startRow,
                    rowsJson: JSON.stringify(parts[i].rows)
                });
                partIds.push(partId);
            }
            this.setBusy('Starting the import...');
            this.jobId = await startImport({ requestJson: JSON.stringify(this.buildRequest(partIds)) });
            this.status = undefined;
            this.step = STEP_RUNNING;
            this.poll();
        } catch (failure) {
            this.error = readableError(failure);
        } finally {
            this.setBusy('');
        }
    }

    buildRequest(partIds) {
        return {
            objectApiName: this.objectApiName,
            operation: this.operation,
            headers: this.headers,
            mappings: this.isDelete
                ? []
                : this.mappings
                      .filter((mapping) => mapping.fieldApiName)
                      .map((mapping) => ({
                          column: mapping.column,
                          fieldApiName: mapping.fieldApiName,
                          parentObject: mapping.parentObject || null,
                          parentMatchField: mapping.parentMatchField || null
                      })),
            matchField: this.needsMatch ? this.matchField : null,
            matchColumn: this.needsMatch ? this.matchColumn : null,
            dateFormat: this.dateFormat,
            blanksClearFields: this.showBlankOption && this.blanksClearFields,
            batchSize: Number(this.batchSize),
            partIds,
            fileName: this.fileName
        };
    }

    async poll() {
        this.stopPolling();
        try {
            this.status = await getImportStatus({ jobId: this.jobId });
            if (!this.status.done) {
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                this.pollTimer = setTimeout(() => this.poll(), POLL_MILLISECONDS);
            }
        } catch (failure) {
            this.error = readableError(failure);
        }
    }

    stopPolling() {
        if (this.pollTimer) {
            clearTimeout(this.pollTimer);
            this.pollTimer = undefined;
        }
    }

    handleStartOver() {
        this.stopPolling();
        this.step = STEP_SETUP;
        this.error = '';
        this.fileName = '';
        this.headers = [];
        this.rows = [];
        this.mappings = [];
        this.matchField = '';
        this.matchColumn = -1;
        this.jobId = undefined;
        this.status = undefined;
        const input = this.template.querySelector('lightning-input[data-id="file"]');
        if (input) {
            input.value = null;
        }
    }

    // ---------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------

    fieldByName(apiName) {
        return this.fields.find((field) => field.apiName === apiName);
    }

    async loadParentFields(objectNames) {
        const missing = [...new Set(objectNames.filter((name) => name && !this.parentFields[name]))];
        if (!missing.length) {
            return;
        }
        const loaded = await Promise.all(missing.map((name) => getParentMatchFields({ objectApiName: name })));
        const parentFields = { ...this.parentFields };
        missing.forEach((name, index) => {
            parentFields[name] = loaded[index];
        });
        this.parentFields = parentFields;
    }

    setBusy(text) {
        this.busy = !!text;
        this.busyText = text;
    }
}
