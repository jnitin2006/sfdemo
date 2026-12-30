/**
 * Helpers for the CSV import wizard (CRM-TEST-005): reading CSV text, suggesting a column-to-field mapping
 * and splitting rows into upload parts. Nothing here talks to the server, so it is easy to test.
 */

export const OPERATIONS = ['Insert', 'Update', 'Upsert', 'Delete'];

export const DATE_FORMATS = [
    { label: 'yyyy-MM-dd (2026-01-31)', value: 'yyyy-MM-dd' },
    { label: 'MM/dd/yyyy (01/31/2026)', value: 'MM/dd/yyyy' },
    { label: 'dd/MM/yyyy (31/01/2026)', value: 'dd/MM/yyyy' },
    { label: 'dd.MM.yyyy (31.01.2026)', value: 'dd.MM.yyyy' }
];

const DELIMITERS = [',', ';', '\t', '|'];
const ID_FIELD = 'Id';
const DOWNLOAD_PATH = '/sfc/servlet.shepherd/document/download/';

/**
 * Picks the delimiter that appears most often in the first line, ignoring text inside quotes.
 * @param {string} text The CSV text.
 * @returns {string} The delimiter; a comma when nothing else is found.
 */
export function detectDelimiter(text) {
    const counts = new Map(DELIMITERS.map((delimiter) => [delimiter, 0]));
    let inQuotes = false;
    for (const char of text || '') {
        if (char === '"') {
            inQuotes = !inQuotes;
        } else if (!inQuotes && (char === '\n' || char === '\r')) {
            break;
        } else if (!inQuotes && counts.has(char)) {
            counts.set(char, counts.get(char) + 1);
        }
    }
    let best = ',';
    counts.forEach((count, delimiter) => {
        if (count > counts.get(best)) {
            best = delimiter;
        }
    });
    return best;
}

/**
 * Reads CSV text (RFC 4180): quoted values, doubled quotes, line breaks inside quotes, CRLF or LF line ends
 * and a leading byte order mark. Completely empty lines are skipped.
 * @param {string} text The CSV text.
 * @param {string} [delimiter] The delimiter; detected when not given.
 * @returns {{headers: string[], rows: string[][], delimiter: string}} The header row and the data rows.
 */
export function parseCsv(text, delimiter) {
    const source = (text || '').replace(/^\uFEFF/, '');
    const separator = delimiter || detectDelimiter(source);
    const lines = [];
    let row = [];
    let value = '';
    let inQuotes = false;
    let rowHasContent = false;

    const endValue = () => {
        row.push(value);
        rowHasContent = rowHasContent || value !== '';
        value = '';
    };
    const endRow = () => {
        endValue();
        if (rowHasContent || row.length > 1) {
            lines.push(row);
        }
        row = [];
        rowHasContent = false;
    };

    for (let i = 0; i < source.length; i++) {
        const char = source[i];
        if (inQuotes) {
            if (char === '"' && source[i + 1] === '"') {
                value += '"';
                i++;
            } else if (char === '"') {
                inQuotes = false;
            } else {
                value += char;
            }
        } else if (char === '"') {
            inQuotes = true;
            rowHasContent = true;
        } else if (char === separator) {
            endValue();
        } else if (char === '\r' || char === '\n') {
            if (char === '\r' && source[i + 1] === '\n') {
                i++;
            }
            endRow();
        } else {
            value += char;
        }
    }
    if (value !== '' || row.length > 0) {
        endRow();
    }

    const headers = (lines.shift() || []).map((header) => header.trim());
    return { headers, rows: lines, delimiter: separator };
}

function normalise(text) {
    return (text || '').toLowerCase().replace(/[\s_\-.]/g, '');
}

/**
 * Whether a field points at another record.
 * @param {object} field A field option.
 * @returns {boolean} True for lookup and master-detail fields.
 */
export function isLookup(field) {
    return !!field && field.type === 'REFERENCE';
}

/**
 * Suggests which field each column fills, by API name or label (ignoring case, spaces and underscores).
 * A header like "Account.External_Id__c" maps to the AccountId lookup and matches the parent by External_Id__c.
 * A header that names a lookup field itself (for example "AccountId") expects the parent's record Id.
 * Each field is suggested for one column at most.
 * @param {string[]} headers The CSV header row.
 * @param {object[]} fields The field options from the server.
 * @returns {object[]} One mapping per column: {column, fieldApiName, parentObject, parentMatchField}.
 */
export function autoMap(headers, fields) {
    const byName = new Map();
    const byRelationship = new Map();
    (fields || []).forEach((field) => {
        if (field.apiName === ID_FIELD || !(field.createable || field.updateable)) {
            return;
        }
        [field.apiName, field.label].forEach((name) => {
            const key = normalise(name);
            if (key && !byName.has(key)) {
                byName.set(key, field);
            }
        });
        if (field.relationshipName) {
            byRelationship.set(field.relationshipName.toLowerCase(), field);
        }
    });

    const used = new Set();
    return (headers || []).map((header, column) => {
        const mapping = { column, fieldApiName: '', parentObject: '', parentMatchField: '' };
        const text = (header || '').trim();
        const dot = text.indexOf('.');
        let field;
        let parentMatchField = '';
        if (dot > 0) {
            field = byRelationship.get(text.substring(0, dot).toLowerCase());
            parentMatchField = text.substring(dot + 1);
        } else {
            field = byName.get(normalise(text));
        }
        if (field && !used.has(field.apiName)) {
            used.add(field.apiName);
            mapping.fieldApiName = field.apiName;
            if (isLookup(field)) {
                mapping.parentObject = (field.referenceTo || [])[0] || '';
                mapping.parentMatchField = parentMatchField || ID_FIELD;
            }
        }
        return mapping;
    });
}

/**
 * The fields that can identify existing records for an operation.
 * Upsert needs Id or an External ID; Update and Delete also accept unique text fields.
 * @param {object[]} fields The field options.
 * @param {string} operation The operation.
 * @returns {object[]} Matching field options.
 */
export function matchFieldsFor(fields, operation) {
    return (fields || []).filter((field) => {
        if (field.apiName === ID_FIELD) {
            return true;
        }
        if (operation === 'Upsert') {
            return field.externalId;
        }
        return field.textMatchable && (field.externalId || field.unique || field.idLookup);
    });
}

/**
 * Finds the column that most likely holds the match field.
 * @param {string[]} headers The CSV header row.
 * @param {object} field The match field option.
 * @returns {number} The column number, or -1.
 */
export function guessColumn(headers, field) {
    if (!field) {
        return -1;
    }
    const names = [normalise(field.apiName), normalise(field.label)];
    return (headers || []).findIndex((header) => names.includes(normalise(header)));
}

/**
 * Lists required fields that are not mapped (checked for Insert, where they must be filled).
 * @param {object[]} fields The field options.
 * @param {object[]} mappings The current mappings.
 * @returns {string[]} Labels of the missing required fields.
 */
export function missingRequiredFields(fields, mappings) {
    const mapped = new Set((mappings || []).filter((mapping) => mapping.fieldApiName).map((mapping) => mapping.fieldApiName));
    return (fields || []).filter((field) => field.required && !mapped.has(field.apiName)).map((field) => field.label);
}

/**
 * Splits rows into upload parts. Row numbers start at 1 for the first row after the header.
 * @param {string[][]} rows The data rows.
 * @param {number} size Rows per part.
 * @returns {{startRow: number, rows: string[][]}[]} The parts.
 */
export function chunkRows(rows, size) {
    const partSize = Math.max(1, Math.floor(size) || 1);
    const parts = [];
    for (let start = 0; start < (rows || []).length; start += partSize) {
        parts.push({ startRow: start + 1, rows: rows.slice(start, start + partSize) });
    }
    return parts;
}

/**
 * Turns a comma-separated admin setting into a clean list.
 * @param {string} text For example "Account, Contact".
 * @returns {string[]} The trimmed, non-empty values in lower case.
 */
export function parseList(text) {
    return (text || '')
        .split(',')
        .map((item) => item.trim().toLowerCase())
        .filter((item) => item);
}

/**
 * A random key that ties the uploaded parts of one import together.
 * @returns {string} 32 hexadecimal characters.
 */
export function newImportKey() {
    const bytes = new Uint8Array(16);
    crypto.getRandomValues(bytes);
    return Array.from(bytes, (byte) => byte.toString(16).padStart(2, '0')).join('');
}

/**
 * The link that downloads a Salesforce File.
 * @param {string} contentDocumentId The file's ContentDocument Id.
 * @returns {string} A relative download URL.
 */
export function downloadUrl(contentDocumentId) {
    return DOWNLOAD_PATH + encodeURIComponent(contentDocumentId);
}
