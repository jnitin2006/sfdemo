import { createElement } from 'lwc';
import CsvImportWizard from 'c/csvImportWizard';
import getObjectOptions from '@salesforce/apex/CsvImportController.getObjectOptions';
import getFieldOptions from '@salesforce/apex/CsvImportController.getFieldOptions';
import getParentMatchFields from '@salesforce/apex/CsvImportController.getParentMatchFields';
import canDelete from '@salesforce/apex/CsvImportController.canDelete';
import stageRows from '@salesforce/apex/CsvImportController.stageRows';
import startImport from '@salesforce/apex/CsvImportController.startImport';
import getImportStatus from '@salesforce/apex/CsvImportController.getImportStatus';

jest.mock(
    '@salesforce/apex/CsvImportController.getObjectOptions',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/CsvImportController.getFieldOptions', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/CsvImportController.getParentMatchFields', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/CsvImportController.canDelete', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/CsvImportController.stageRows', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/CsvImportController.startImport', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/CsvImportController.getImportStatus', () => ({ default: jest.fn() }), { virtual: true });

const OBJECTS = [
    { label: 'Contact', value: 'Contact', createable: true, updateable: true, deletable: true },
    { label: 'Account', value: 'Account', createable: true, updateable: true, deletable: true }
];
const FIELDS = [
    { apiName: 'Id', label: 'Contact ID', type: 'ID', textMatchable: true },
    { apiName: 'LastName', label: 'Last Name', type: 'STRING', createable: true, updateable: true, required: true },
    {
        apiName: 'AccountId',
        label: 'Account ID',
        type: 'REFERENCE',
        createable: true,
        updateable: true,
        referenceTo: ['Account'],
        relationshipName: 'Account'
    }
];
const PARENT_FIELDS = [
    { apiName: 'Id', label: 'Account ID' },
    { apiName: 'Name', label: 'Account Name' }
];
const CSV = 'Last Name,Account.Name\nSmith,Acme\nJones,Globex\n';

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

async function flush(times = 3) {
    for (let i = 0; i < times; i++) {
        // eslint-disable-next-line no-await-in-loop
        await flushPromises();
    }
}

function render(properties = {}) {
    const element = createElement('c-csv-import-wizard', { is: CsvImportWizard });
    Object.assign(element, properties);
    document.body.appendChild(element);
    getObjectOptions.emit(OBJECTS);
    return element;
}

const find = (element, selector) => element.shadowRoot.querySelector(selector);

function choose(element, selector, value) {
    find(element, selector).dispatchEvent(new CustomEvent('change', { detail: { value } }));
}

async function setUp(element, operation = 'Insert', csv = CSV) {
    const input = find(element, 'lightning-input[data-id="file"]');
    Object.defineProperty(input, 'files', {
        configurable: true,
        value: [{ name: 'contacts.csv', text: () => Promise.resolve(csv) }]
    });
    input.dispatchEvent(new CustomEvent('change'));
    await flush();
    choose(element, 'lightning-combobox[data-id="object"]', 'Contact');
    choose(element, 'lightning-combobox[data-id="operation"]', operation);
    await flush();
}

describe('c-csv-import-wizard', () => {
    beforeEach(() => {
        canDelete.mockResolvedValue(false);
        getFieldOptions.mockResolvedValue(FIELDS);
        getParentMatchFields.mockResolvedValue(PARENT_FIELDS);
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('offers only the objects and operations the admin allowed, and Delete only with permission', async () => {
        const element = render({ allowedObjects: 'contact', allowedOperations: 'Insert,Delete' });
        await flush();
        expect(find(element, 'lightning-combobox[data-id="object"]').options).toEqual([
            { label: 'Contact (Contact)', value: 'Contact' }
        ]);
        expect(find(element, 'lightning-combobox[data-id="operation"]').options.map((option) => option.value)).toEqual([
            'Insert'
        ]);
    });

    it('offers Delete when the user has the delete permission', async () => {
        canDelete.mockResolvedValue(true);
        const element = render();
        await flush();
        expect(find(element, 'lightning-combobox[data-id="operation"]').options.map((option) => option.value)).toEqual([
            'Insert',
            'Update',
            'Upsert',
            'Delete'
        ]);
    });

    it('reads the file, maps columns including the parent relationship and runs the import', async () => {
        stageRows.mockResolvedValue('068000000000001AAA');
        startImport.mockResolvedValue('707000000000001AAA');
        getImportStatus.mockResolvedValue({
            status: 'Completed',
            done: true,
            percent: 100,
            batchesProcessed: 1,
            totalBatches: 1,
            processed: 2,
            succeeded: 1,
            failed: 1,
            files: [
                { title: 'Successes', contentDocumentId: '069000000000001AAA', isError: false },
                { title: 'Errors', contentDocumentId: '069000000000002AAA', isError: true }
            ]
        });
        const element = render();
        await setUp(element);
        expect(find(element, '[data-id="file-summary"]').textContent).toContain('2 rows');

        find(element, 'lightning-button[data-id="next"]').click();
        await flush();
        expect(getFieldOptions).toHaveBeenCalledWith({ objectApiName: 'Contact' });
        expect(getParentMatchFields).toHaveBeenCalledWith({ objectApiName: 'Account' });
        const rows = find(element, 'c-csv-import-field-mapping').rows;
        expect(rows.map((row) => row.fieldApiName)).toEqual(['LastName', 'AccountId']);
        expect(rows[1].parentMatchField).toBe('Name');
        expect(rows[1].parentMatchOptions.map((option) => option.value)).toEqual(['Id', 'Name']);

        find(element, 'lightning-button[data-id="review"]').click();
        await flush();
        find(element, 'lightning-button[data-id="start"]').click();
        await flush(5);

        expect(stageRows).toHaveBeenCalledWith(
            expect.objectContaining({ partNumber: 1, startRow: 1, rowsJson: JSON.stringify([['Smith', 'Acme'], ['Jones', 'Globex']]) })
        );
        const request = JSON.parse(startImport.mock.calls[0][0].requestJson);
        expect(request).toEqual(
            expect.objectContaining({
                objectApiName: 'Contact',
                operation: 'Insert',
                matchField: null,
                batchSize: 200,
                partIds: ['068000000000001AAA'],
                mappings: [
                    { column: 0, fieldApiName: 'LastName', parentObject: null, parentMatchField: null },
                    { column: 1, fieldApiName: 'AccountId', parentObject: 'Account', parentMatchField: 'Name' }
                ]
            })
        );
        expect(find(element, '[data-id="totals"]').textContent).toContain('1 succeeded, 1 failed');
        const links = element.shadowRoot.querySelectorAll('a');
        expect(links[1].getAttribute('href')).toBe('/sfc/servlet.shepherd/document/download/069000000000002AAA');
    });

    it('needs a match column for update and typed DELETE for delete', async () => {
        canDelete.mockResolvedValue(true);
        const element = render();
        await flush();
        await setUp(element, 'Delete', 'Name\nAcme\n');
        find(element, 'lightning-button[data-id="next"]').click();
        await flush();
        expect(find(element, 'c-csv-import-field-mapping')).toBeNull();
        expect(find(element, 'lightning-combobox[data-id="match-field"]').value).toBe('Id');

        find(element, 'lightning-button[data-id="review"]').click();
        await flush();
        expect(find(element, '[data-id="error"]').textContent).toContain('column that holds it');

        choose(element, 'lightning-combobox[data-id="match-column"]', '0');
        find(element, 'lightning-button[data-id="review"]').click();
        await flush();
        expect(find(element, 'lightning-button[data-id="start"]').disabled).toBe(true);
        find(element, 'lightning-input[data-id="delete-confirmation"]').dispatchEvent(
            new CustomEvent('change', { detail: { value: 'DELETE' } })
        );
        await flush();
        expect(find(element, 'lightning-button[data-id="start"]').disabled).toBe(false);
    });

    it('rejects empty files and files over the row limit', async () => {
        const element = render({ maxRows: 1 });
        await setUp(element, 'Insert', 'Last Name\n');
        expect(find(element, '[data-id="error"]').textContent).toContain('header row and at least one data row');
        await setUp(element);
        expect(find(element, '[data-id="error"]').textContent).toContain('The limit is 1');
    });

    it('shows a readable message when the server fails', async () => {
        getFieldOptions.mockRejectedValue({ body: { message: 'You cannot read Contact.' } });
        const element = render();
        await setUp(element);
        find(element, 'lightning-button[data-id="next"]').click();
        await flush();
        expect(find(element, '[data-id="error"]').textContent).toBe('You cannot read Contact.');
        expect(find(element, 'c-csv-import-field-mapping')).toBeNull();
    });
});
