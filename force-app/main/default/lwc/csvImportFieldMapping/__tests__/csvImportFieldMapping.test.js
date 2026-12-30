import { createElement } from 'lwc';
import CsvImportFieldMapping from 'c/csvImportFieldMapping';

const ROWS = [
    {
        key: '0',
        column: 0,
        header: 'Last Name',
        sample: 'Smith',
        fieldApiName: 'LastName',
        fieldLabel: 'Field for Last Name',
        isLookup: false
    },
    {
        key: '1',
        column: 1,
        header: 'Parent',
        sample: 'Acme',
        fieldApiName: 'WhoId',
        fieldLabel: 'Field for Parent',
        isLookup: true,
        showParentObject: true,
        parentObject: 'Contact',
        parentObjectLabel: 'Parent object for Parent',
        parentObjectOptions: [
            { label: 'Contact', value: 'Contact' },
            { label: 'Lead', value: 'Lead' }
        ],
        parentMatchField: 'Id',
        parentMatchLabel: 'Parent field for Parent',
        parentMatchOptions: [{ label: 'Contact ID (Id)', value: 'Id' }]
    }
];

describe('c-csv-import-field-mapping', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    function render() {
        const element = createElement('c-csv-import-field-mapping', { is: CsvImportFieldMapping });
        element.rows = ROWS;
        element.fieldOptions = [{ label: 'Last Name (LastName)', value: 'LastName' }];
        document.body.appendChild(element);
        return element;
    }

    it('shows one line per column with lookup choices only for lookups', () => {
        const element = render();
        const lines = element.shadowRoot.querySelectorAll('tbody tr');
        expect(lines).toHaveLength(2);
        expect(lines[0].querySelector('th').textContent).toBe('Last Name');
        expect(lines[0].querySelectorAll('lightning-combobox')).toHaveLength(1);
        expect(lines[1].querySelectorAll('lightning-combobox')).toHaveLength(3);
        expect(lines[1].querySelector('[data-name="parentObject"]').label).toBe('Parent object for Parent');
    });

    it('reports changes with the column and setting name', () => {
        const element = render();
        const handler = jest.fn();
        element.addEventListener('mappingchange', handler);
        const combobox = element.shadowRoot.querySelector('[data-column="1"][data-name="parentObject"]');
        combobox.dispatchEvent(new CustomEvent('change', { detail: { value: 'Lead' } }));
        expect(handler).toHaveBeenCalledTimes(1);
        expect(handler.mock.calls[0][0].detail).toEqual({ column: 1, name: 'parentObject', value: 'Lead' });
    });
});
