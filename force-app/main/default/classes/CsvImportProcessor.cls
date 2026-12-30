/**
 * Validates a CSV import request and saves one slice of rows (CRM-TEST-005).
 *
 * Security: everything runs in user mode. Every query and every insert, update, upsert or delete uses
 * AccessLevel.USER_MODE, so the running user's object, field and record access applies. Object and field names
 * placed in dynamic SOQL come only from schema describe results; cell values are always bind variables.
 * Deleting also needs the CSV_Import_Delete custom permission.
 *
 * Per slice the work is bulk-safe: one query per lookup mapping to find parents, one query to find the
 * records to update or delete, and one DML statement with partial success.
 */
public inherited sharing class CsvImportProcessor {

    public static final String DELETE_PERMISSION = 'CSV_Import_Delete';
    public static final Integer MAX_BATCH_SIZE = 2000;
    public static final String ACTION_CREATED = 'Created';
    public static final String ACTION_UPDATED = 'Updated';
    public static final String ACTION_DELETED = 'Deleted';

    private static final Set<String> OPERATIONS = new Set<String>{
        CsvImportRequest.OPERATION_INSERT, CsvImportRequest.OPERATION_UPDATE,
        CsvImportRequest.OPERATION_UPSERT, CsvImportRequest.OPERATION_DELETE
    };
    private static final Integer SHOWN_VALUE_LENGTH = 60;

    private final CsvImportRequest request;
    private final String operation;
    private final Schema.DescribeSObjectResult target;
    private final Map<String, Schema.DescribeFieldResult> targetFields;
    private final CsvImportValueConverter converter;
    private final List<ResolvedMapping> mappings = new List<ResolvedMapping>();
    private Schema.DescribeFieldResult matchField;

    /** The outcome of one CSV row. */
    public class RowResult {
        public Integer rowNumber;
        public List<String> values;
        public Boolean success = false;
        public Id recordId;
        public String action;
        public String message;

        public RowResult(Integer rowNumber, List<String> values) {
            this.rowNumber = rowNumber;
            this.values = values == null ? new List<String>() : values;
        }

        public void fail(String message) {
            this.success = false;
            this.message = message;
        }

        void succeed(Id recordId, String action) {
            this.success = true;
            this.recordId = recordId;
            this.action = action;
        }
    }

    /** A mapping after it has been checked against the schema. */
    private class ResolvedMapping {
        Integer column;
        Schema.DescribeFieldResult field;
        Schema.DescribeSObjectResult parent;
        Schema.DescribeFieldResult parentMatch;

        /** True when the cell holds a parent value to look up rather than an Id. */
        Boolean needsParentQuery() {
            return parentMatch != null && parentMatch.getName() != CsvImportSchemaService.ID_FIELD;
        }
    }

    /**
     * Checks the whole request before anything is saved.
     * @param request The request from the screen.
     */
    public CsvImportProcessor(CsvImportRequest request) {
        if (request == null) {
            throw new CsvImportException('The import request is empty.');
        }
        this.request = request;
        this.operation = request.operation;
        if (!OPERATIONS.contains(operation)) {
            throw new CsvImportException('Choose an operation: Insert, Update, Upsert or Delete.');
        }
        this.target = CsvImportSchemaService.describeObject(request.objectApiName);
        checkObjectAccess();
        this.targetFields = CsvImportSchemaService.describeFields(target.getName());
        Integer columnCount = request.headers == null ? 0 : request.headers.size();
        if (columnCount == 0) {
            throw new CsvImportException('The file has no header row.');
        }
        if (request.batchSize == null || request.batchSize < 1 || request.batchSize > MAX_BATCH_SIZE) {
            throw new CsvImportException('Batch size must be between 1 and ' + MAX_BATCH_SIZE + '.');
        }
        this.converter = new CsvImportValueConverter(request.dateFormat);
        if (operation != CsvImportRequest.OPERATION_INSERT) {
            resolveMatchField(columnCount);
        }
        if (operation != CsvImportRequest.OPERATION_DELETE) {
            resolveMappings(columnCount);
        }
    }

    /**
     * Saves a slice of rows with partial success.
     * @param firstRowNumber The file row number of the first row (1 = first row after the header).
     * @param rows The cell values of each row.
     * @return One result per row, in the same order.
     */
    public List<RowResult> process(Integer firstRowNumber, List<List<String>> rows) {
        List<RowResult> results = new List<RowResult>();
        for (Integer i = 0; i < rows.size(); i++) {
            results.add(new RowResult(firstRowNumber + i, rows[i]));
        }
        Map<Integer, Map<String, List<Id>>> parentIds = findParents(results);
        Map<String, List<Id>> targetIds = needsTargetQuery() ? findIds(target, matchField, valuesOf(results, request.matchColumn)) : null;

        List<SObject> records = new List<SObject>();
        List<RowResult> pending = new List<RowResult>();
        Set<String> seenKeys = new Set<String>();
        for (RowResult row : results) {
            try {
                records.add(buildRecord(row, parentIds, targetIds, seenKeys));
                pending.add(row);
            } catch (Exception badRow) {
                row.fail(badRow.getMessage());
            }
        }
        save(records, pending);
        return results;
    }

    // ---------------------------------------------------------------------------
    // Validation
    // ---------------------------------------------------------------------------

    private void checkObjectAccess() {
        String label = target.getLabel();
        Boolean allowed;
        if (operation == CsvImportRequest.OPERATION_INSERT) {
            allowed = target.isCreateable();
        } else if (operation == CsvImportRequest.OPERATION_UPDATE) {
            allowed = target.isUpdateable();
        } else if (operation == CsvImportRequest.OPERATION_UPSERT) {
            allowed = target.isCreateable() && target.isUpdateable();
        } else {
            if (!FeatureManagement.checkPermission(DELETE_PERMISSION)) {
                throw new CsvImportException('You do not have permission to delete records with the CSV import.');
            }
            allowed = target.isDeletable();
        }
        if (!allowed) {
            throw new CsvImportException('You do not have permission to ' + operation.toLowerCase() + ' ' + label + ' records.');
        }
    }

    private void resolveMatchField(Integer columnCount) {
        Schema.DescribeFieldResult field = String.isBlank(request.matchField) ? null : targetFields.get(request.matchField.toLowerCase());
        if (field == null) {
            throw new CsvImportException('Choose the field that identifies existing ' + target.getLabelPlural() + '.');
        }
        Boolean isId = field.getName() == CsvImportSchemaService.ID_FIELD;
        Boolean valid = operation == CsvImportRequest.OPERATION_UPSERT
            ? (isId || (field.isExternalId() && CsvImportSchemaService.isSupported(field)))
            : (CsvImportSchemaService.isMatchable(field) && CsvImportSchemaService.isTextMatchable(field));
        if (!valid) {
            throw new CsvImportException(field.getLabel() + ' cannot be used to identify records for ' + operation + '.');
        }
        checkColumn(request.matchColumn, columnCount, field.getLabel());
        this.matchField = field;
    }

    private void resolveMappings(Integer columnCount) {
        if (request.mappings == null || request.mappings.isEmpty()) {
            throw new CsvImportException('Map at least one column to a field.');
        }
        Set<String> mappedFields = new Set<String>();
        for (CsvImportRequest.Mapping mapping : request.mappings) {
            Schema.DescribeFieldResult field = String.isBlank(mapping.fieldApiName) ? null : targetFields.get(mapping.fieldApiName.toLowerCase());
            if (field == null || !CsvImportSchemaService.isSupported(field) || field.getName() == CsvImportSchemaService.ID_FIELD) {
                throw new CsvImportException('The field "' + mapping.fieldApiName + '" cannot be imported into ' + target.getLabel() + '.');
            }
            if (!canWrite(field)) {
                throw new CsvImportException('You do not have permission to set ' + field.getLabel() + ' when you ' + operation.toLowerCase() + ' records.');
            }
            if (!mappedFields.add(field.getName())) {
                throw new CsvImportException(field.getLabel() + ' is mapped to more than one column.');
            }
            checkColumn(mapping.column, columnCount, field.getLabel());

            ResolvedMapping resolved = new ResolvedMapping();
            resolved.column = mapping.column;
            resolved.field = field;
            if (field.getType() == Schema.DisplayType.REFERENCE && String.isNotBlank(mapping.parentMatchField)) {
                resolveParent(resolved, mapping);
            }
            mappings.add(resolved);
        }
    }

    private void resolveParent(ResolvedMapping resolved, CsvImportRequest.Mapping mapping) {
        Schema.DescribeFieldResult field = resolved.field;
        Schema.DescribeSObjectResult parent = String.isBlank(mapping.parentObject) && field.getReferenceTo().size() == 1
            ? field.getReferenceTo()[0].getDescribe()
            : CsvImportSchemaService.describeObject(mapping.parentObject);
        if (!field.getReferenceTo().contains(parent.getSObjectType())) {
            throw new CsvImportException(field.getLabel() + ' cannot point to ' + parent.getLabel() + ' records.');
        }
        if (!parent.isAccessible()) {
            throw new CsvImportException('You do not have access to ' + parent.getLabel() + ' records.');
        }
        Schema.DescribeFieldResult parentMatch = CsvImportSchemaService.describeFields(parent.getName()).get(mapping.parentMatchField.toLowerCase());
        if (parentMatch == null || !CsvImportSchemaService.isTextMatchable(parentMatch)) {
            throw new CsvImportException('"' + mapping.parentMatchField + '" cannot be used to find ' + parent.getLabel() + ' records.');
        }
        resolved.parent = parent;
        resolved.parentMatch = parentMatch;
    }

    private Boolean canWrite(Schema.DescribeFieldResult field) {
        if (operation == CsvImportRequest.OPERATION_INSERT) {
            return field.isCreateable();
        }
        if (operation == CsvImportRequest.OPERATION_UPDATE) {
            return field.isUpdateable();
        }
        return field.isCreateable() || field.isUpdateable();
    }

    private static void checkColumn(Integer column, Integer columnCount, String fieldLabel) {
        if (column == null || column < 0 || column >= columnCount) {
            throw new CsvImportException('Choose the column for ' + fieldLabel + '.');
        }
    }

    // ---------------------------------------------------------------------------
    // Finding parents and existing records
    // ---------------------------------------------------------------------------

    private Boolean needsTargetQuery() {
        return (operation == CsvImportRequest.OPERATION_UPDATE || operation == CsvImportRequest.OPERATION_DELETE)
            && matchField.getName() != CsvImportSchemaService.ID_FIELD;
    }

    private Map<Integer, Map<String, List<Id>>> findParents(List<RowResult> rows) {
        Map<Integer, Map<String, List<Id>>> byMapping = new Map<Integer, Map<String, List<Id>>>();
        for (Integer i = 0; i < mappings.size(); i++) {
            ResolvedMapping mapping = mappings[i];
            if (mapping.needsParentQuery()) {
                byMapping.put(i, findIds(mapping.parent, mapping.parentMatch, valuesOf(rows, mapping.column)));
            }
        }
        return byMapping;
    }

    /** Finds the records whose field equals one of the values, keyed by keyOf(value). */
    private static Map<String, List<Id>> findIds(Schema.DescribeSObjectResult objectDescribe, Schema.DescribeFieldResult field, Set<String> values) {
        Map<String, List<Id>> idsByValue = new Map<String, List<Id>>();
        if (values.isEmpty()) {
            return idsByValue;
        }
        String fieldName = field.getName();
        String soql = 'SELECT Id, ' + fieldName + ' FROM ' + objectDescribe.getName() + ' WHERE ' + fieldName + ' IN :queryValues LIMIT :rowLimit';
        Map<String, Object> binds = new Map<String, Object>{
            'queryValues' => new List<String>(values),
            'rowLimit' => Limits.getLimitQueryRows() - Limits.getQueryRows()
        };
        for (SObject record : Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE)) {
            String key = keyOf(String.valueOf(record.get(fieldName)), field);
            if (!idsByValue.containsKey(key)) {
                idsByValue.put(key, new List<Id>());
            }
            idsByValue.get(key).add(record.Id);
        }
        return idsByValue;
    }

    /** The lookup key for a value: lower case unless the field is case-sensitive, matching how SOQL compares it. */
    private static String keyOf(String value, Schema.DescribeFieldResult field) {
        String trimmed = value.trim();
        return field.isCaseSensitive() ? trimmed : trimmed.toLowerCase();
    }

    private static Set<String> valuesOf(List<RowResult> rows, Integer column) {
        Set<String> values = new Set<String>();
        for (RowResult row : rows) {
            String value = cell(row, column).trim();
            if (value != '') {
                values.add(value);
            }
        }
        return values;
    }

    private static Id single(Map<String, List<Id>> idsByValue, String value, Schema.DescribeSObjectResult objectDescribe, Schema.DescribeFieldResult field) {
        List<Id> ids = idsByValue == null ? null : idsByValue.get(keyOf(value, field));
        String shown = '"' + value.trim().abbreviate(SHOWN_VALUE_LENGTH) + '"';
        if (ids == null || ids.isEmpty()) {
            throw new CsvImportException('No ' + objectDescribe.getLabel() + ' found where ' + field.getLabel() + ' is ' + shown + '.');
        }
        if (ids.size() > 1) {
            throw new CsvImportException(ids.size() + ' ' + objectDescribe.getLabelPlural() + ' found where ' + field.getLabel() + ' is ' + shown + '; the match must be unique.');
        }
        return ids[0];
    }

    // ---------------------------------------------------------------------------
    // Building and saving records
    // ---------------------------------------------------------------------------

    private SObject buildRecord(RowResult row, Map<Integer, Map<String, List<Id>>> parentIds, Map<String, List<Id>> targetIds, Set<String> seenKeys) {
        SObject record = newRecord(row, targetIds, seenKeys);
        if (operation == CsvImportRequest.OPERATION_DELETE) {
            return record;
        }
        Boolean clearBlanks = request.blanksClearFields == true && operation != CsvImportRequest.OPERATION_INSERT;
        for (Integer i = 0; i < mappings.size(); i++) {
            ResolvedMapping mapping = mappings[i];
            String raw = cell(row, mapping.column);
            if (String.isBlank(raw)) {
                if (clearBlanks) {
                    record.put(mapping.field.getName(), null);
                }
                continue;
            }
            Object value = mapping.needsParentQuery()
                ? single(parentIds.get(i), raw, mapping.parent, mapping.parentMatch)
                : converter.convert(raw, mapping.field);
            record.put(mapping.field.getName(), value);
        }
        return record;
    }

    private SObject newRecord(RowResult row, Map<String, List<Id>> targetIds, Set<String> seenKeys) {
        Schema.SObjectType type = target.getSObjectType();
        if (operation == CsvImportRequest.OPERATION_INSERT) {
            return type.newSObject();
        }
        String key = cell(row, request.matchColumn).trim();
        Boolean matchById = matchField.getName() == CsvImportSchemaService.ID_FIELD;
        if (key == '') {
            if (operation == CsvImportRequest.OPERATION_UPSERT && matchById) {
                return type.newSObject();
            }
            throw new CsvImportException(matchField.getLabel() + ' is blank, so the record cannot be identified.');
        }
        if (!seenKeys.add(keyOf(key, matchField))) {
            throw new CsvImportException('Another row in the same batch already has ' + matchField.getLabel() + ' "' + key.abbreviate(SHOWN_VALUE_LENGTH) + '".');
        }
        if (operation == CsvImportRequest.OPERATION_UPSERT && !matchById) {
            SObject record = type.newSObject();
            record.put(matchField.getName(), converter.convert(key, matchField));
            return record;
        }
        Id recordId = matchById ? toTargetId(key) : single(targetIds, key, target, matchField);
        if (!matchById && !seenKeys.add(String.valueOf(recordId))) {
            throw new CsvImportException('Another row in the same batch already points to the same ' + target.getLabel() + '.');
        }
        return type.newSObject(recordId);
    }

    private Id toTargetId(String key) {
        try {
            Id recordId = Id.valueOf(key);
            if (recordId.getSObjectType() == target.getSObjectType()) {
                return recordId;
            }
        } catch (Exception notAnId) {
            // Reported below with a clearer message.
            System.debug(LoggingLevel.FINE, 'Not a record Id: ' + notAnId.getMessage());
        }
        throw new CsvImportException('"' + key.abbreviate(SHOWN_VALUE_LENGTH) + '" is not a valid ' + target.getLabel() + ' Id.');
    }

    private void save(List<SObject> records, List<RowResult> rows) {
        if (records.isEmpty()) {
            return;
        }
        if (operation == CsvImportRequest.OPERATION_INSERT) {
            applySaveResults(Database.insert(records, false, AccessLevel.USER_MODE), rows, ACTION_CREATED);
        } else if (operation == CsvImportRequest.OPERATION_UPDATE) {
            applySaveResults(Database.update(records, false, AccessLevel.USER_MODE), rows, ACTION_UPDATED);
        } else if (operation == CsvImportRequest.OPERATION_UPSERT) {
            List<SObject> typed = (List<SObject>) Type.forName('List<' + target.getName() + '>').newInstance();
            typed.addAll(records);
            List<Database.UpsertResult> results = Database.upsert(typed, matchField.getSObjectField(), false, AccessLevel.USER_MODE);
            for (Integer i = 0; i < results.size(); i++) {
                if (results[i].isSuccess()) {
                    rows[i].succeed(results[i].getId(), results[i].isCreated() ? ACTION_CREATED : ACTION_UPDATED);
                } else {
                    rows[i].fail(errorText(results[i].getErrors()));
                }
            }
        } else {
            List<Id> ids = new List<Id>();
            for (SObject record : records) {
                ids.add(record.Id);
            }
            List<Database.DeleteResult> results = Database.delete(ids, false, AccessLevel.USER_MODE);
            for (Integer i = 0; i < results.size(); i++) {
                if (results[i].isSuccess()) {
                    rows[i].succeed(results[i].getId(), ACTION_DELETED);
                } else {
                    rows[i].fail(errorText(results[i].getErrors()));
                }
            }
        }
    }

    private static void applySaveResults(List<Database.SaveResult> results, List<RowResult> rows, String action) {
        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                rows[i].succeed(results[i].getId(), action);
            } else {
                rows[i].fail(errorText(results[i].getErrors()));
            }
        }
    }

    private static String errorText(List<Database.Error> errors) {
        List<String> messages = new List<String>();
        for (Database.Error error : errors) {
            String fields = error.getFields() == null || error.getFields().isEmpty() ? '' : ' (' + String.join(error.getFields(), ', ') + ')';
            messages.add(error.getMessage() + fields);
        }
        return String.join(messages, '; ');
    }

    private static String cell(RowResult row, Integer column) {
        if (column == null || column < 0 || column >= row.values.size() || row.values[column] == null) {
            return '';
        }
        return row.values[column];
    }
}
