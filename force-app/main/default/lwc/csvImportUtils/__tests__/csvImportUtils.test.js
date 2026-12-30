import {
    parseCsv,
    detectDelimiter,
    autoMap,
    matchFieldsFor,
    guessColumn,
    missingRequiredFields,
    chunkRows,
    parseList,
    newImportKey,
    downloadUrl
} from 'c/csvImportUtils';

const FIELDS = [
    { apiName: 'Id', label: 'Contact ID', type: 'ID', textMatchable: true },
    { apiName: 'LastName', label: 'Last Name', type: 'STRING', createable: true, updateable: true, required: true },
    { apiName: 'Email', label: 'Email', type: 'EMAIL', createable: true, updateable: true, textMatchable: true },
    {
        apiName: 'AccountId',
        label: 'Account ID',
        type: 'REFERENCE',
        createable: true,
        updateable: true,
        referenceTo: ['Account'],
        relationshipName: 'Account'
    },
    { apiName: 'Legacy_Id__c', label: 'Legacy Id', type: 'STRING', createable: true, externalId: true, textMatchable: true },
    { apiName: 'Badge__c', label: 'Badge', type: 'STRING', createable: true, unique: true, textMatchable: true },
    { apiName: 'Score__c', label: 'Score', type: 'DOUBLE', createable: true, externalId: true, textMatchable: false }
];

describe('c-csv-import-utils', () => {
    describe('parseCsv', () => {
        it('reads quoted values, doubled quotes, line breaks in quotes, CRLF and a byte order mark', () => {
            const text = '\uFEFFName,Notes\r\n"Acme, Inc","He said ""hi""\nthen left"\r\nPlain,\r\n\r\n';
            const result = parseCsv(text);
            expect(result.headers).toEqual(['Name', 'Notes']);
            expect(result.rows).toEqual([
                ['Acme, Inc', 'He said "hi"\nthen left'],
                ['Plain', '']
            ]);
        });

        it('detects semicolons and tabs as delimiters', () => {
            expect(detectDelimiter('a;b;c\n1,2;3')).toBe(';');
            expect(detectDelimiter('a\tb\n')).toBe('\t');
            expect(detectDelimiter('"x;y",z')).toBe(',');
            expect(parseCsv('a;b\n1;2').rows).toEqual([['1', '2']]);
        });

        it('handles a file without a final line break and empty input', () => {
            expect(parseCsv('A,B\n1,2').rows).toEqual([['1', '2']]);
            expect(parseCsv('')).toEqual({ headers: [], rows: [], delimiter: ',' });
        });
    });

    describe('autoMap', () => {
        it('maps by API name or label and once per field', () => {
            const result = autoMap(['last name', 'EMAIL', 'Email', 'Unknown', 'Id'], FIELDS);
            expect(result.map((mapping) => mapping.fieldApiName)).toEqual(['LastName', 'Email', '', '', '']);
        });

        it('maps relationship notation to the lookup and parent match field', () => {
            const [byName, byId] = autoMap(['Account.Name', 'AccountId'], FIELDS);
            expect(byName).toEqual({ column: 0, fieldApiName: 'AccountId', parentObject: 'Account', parentMatchField: 'Name' });
            expect(byId.fieldApiName).toBe('');
        });

        it('expects a record Id when the header names the lookup field itself', () => {
            const [mapping] = autoMap(['Account ID'], FIELDS);
            expect(mapping).toEqual({ column: 0, fieldApiName: 'AccountId', parentObject: 'Account', parentMatchField: 'Id' });
        });
    });

    describe('matching', () => {
        it('offers Id and External IDs for upsert, and unique text fields for update', () => {
            expect(matchFieldsFor(FIELDS, 'Upsert').map((field) => field.apiName)).toEqual(['Id', 'Legacy_Id__c', 'Score__c']);
            expect(matchFieldsFor(FIELDS, 'Update').map((field) => field.apiName)).toEqual(['Id', 'Legacy_Id__c', 'Badge__c']);
        });

        it('guesses the column of the match field', () => {
            expect(guessColumn(['Name', 'legacy_id__c'], FIELDS[4])).toBe(1);
            expect(guessColumn(['Name'], FIELDS[4])).toBe(-1);
            expect(guessColumn(['Name'], undefined)).toBe(-1);
        });

        it('lists required fields that are not mapped', () => {
            expect(missingRequiredFields(FIELDS, [{ fieldApiName: 'Email' }])).toEqual(['Last Name']);
            expect(missingRequiredFields(FIELDS, [{ fieldApiName: 'LastName' }])).toEqual([]);
        });
    });

    describe('helpers', () => {
        it('splits rows into numbered parts', () => {
            const parts = chunkRows([['a'], ['b'], ['c']], 2);
            expect(parts).toEqual([
                { startRow: 1, rows: [['a'], ['b']] },
                { startRow: 3, rows: [['c']] }
            ]);
            expect(chunkRows([], 2)).toEqual([]);
        });

        it('parses admin lists', () => {
            expect(parseList(' Account, ,Contact ')).toEqual(['account', 'contact']);
            expect(parseList(undefined)).toEqual([]);
        });

        it('creates a key the server accepts', () => {
            expect(newImportKey()).toMatch(/^[0-9a-f]{32}$/);
            expect(newImportKey()).not.toBe(newImportKey());
        });

        it('builds a download link', () => {
            expect(downloadUrl('069000000000001')).toBe('/sfc/servlet.shepherd/document/download/069000000000001');
        });
    });
});
