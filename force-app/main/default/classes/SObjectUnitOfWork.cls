/**
 * Unit of Work implementation for SObject DML operations.
 *
 * Collects insert, update, and delete operations, then executes them in the
 * correct order based on registered dependencies (parent before child).
 *
 * Key features:
 *  - Automatic field merging: if you register the same record Id twice,
 *    the fields are merged into a single DML call (no duplicate Id errors).
 *  - Dependency graph: register parent-child relationships and the UoW inserts
 *    parents first, then populates lookup fields on children before inserting them.
 *  - Batched DML: records are grouped by dependency level into minimal DML calls.
 *  - Post-submit actions: register callbacks that run after successful DML.
 *
 * In the trigger framework, this is used internally by TriggerSObjectUnitOfWork.
 * Handlers access it via ctx.UnitOfWork.registerUpdated(...) etc.
 *
 * !Tested-By: SObjectUnitOfWorkTest
 */
public virtual class SObjectUnitOfWork implements IUnitOfWork {

    public class UnitOfWorkException extends Exception {}

    // =========================================================================
    // RESULT CLASSES
    // Returned by submitChanges() to report success/failure details.
    // =========================================================================

    /** Outcome of a submitChanges() call. Check isSuccess() and getFailedItems(). */
    public class SubmitResult {
        private Integer totalCount;
        private Integer submitCount;
        private List<SubmitResultItem> items;

        private SubmitResult(Integer totalCount, Integer submitCount, List<SubmitResultItem> items) {
            this.totalCount = totalCount;
            this.submitCount = submitCount;
            this.items = items;
        }

        /** Total number of DML operations that were planned. */
        public Integer getTotalCount() {
            return totalCount;
        }

        /** Number of DML operations actually executed before failure (or all if success). */
        public Integer getSubmittedCount() {
            return submitCount;
        }

        /** True if all DML operations succeeded. */
        public Boolean isSuccess() {
            return items == null || items.isEmpty();
        }

        /** List of records that failed, with their error details. Null if all succeeded. */
        public List<SubmitResultItem> getFailedItems() {
            return items;
        }
    }

    /** Error details for a single record that failed DML. */
    public class SubmitResultItem {
        private SObjectType objectType;
        private SObject record;
        private List<Database.Error> errors;
        private Boolean isUpsert;

        private SubmitResultItem(SObjectType objectType, SObject record, List<Database.Error> errors, Boolean isUpsert) {
            this.objectType = objectType;
            this.record = record;
            this.errors = errors;
            this.isUpsert = isUpsert;
        }

        /** True if this failure was from an upsert (insert or update) operation. */
        public Boolean isUpdateOrInsert() {
            return isUpsert;
        }

        /** True if this failure was from a delete operation. */
        public Boolean isDelete() {
            return !isUpsert;
        }

        public SObjectType getObjectType() {
            return objectType;
        }

        public SObject getRecord() {
            return record;
        }

        public List<Database.Error> getErrors() {
            return errors;
        }
    }

    // =========================================================================
    // IDENTITY HASHING (internal)
    // SObject instances can't be used directly as Map keys because their hashCode
    // changes when field values change. This wrapper assigns a stable identity hash
    // so we can track SObject instances in the dependency graph.
    // =========================================================================

    private class RecordKey {
        public final sObject Record;
        private final Integer identityHash;

        public RecordKey(sObject obj, Integer identityHash) {
            this.Record = obj;
            this.identityHash = identityHash;
        }

        public Integer hashCode() {
            return identityHash;
        }

        public Boolean equals(Object obj) {
            // Reference equality: same object in memory
            return obj != null && Record === ((RecordKey)obj).Record;
        }
    }

    // =========================================================================
    // INTERNAL STATE
    // =========================================================================

    // Counter for generating unique hash codes for RecordKey instances
    private Integer hashSequence = 1;

    // Lookup cache: SObjectType -> list of RecordKey instances for that type
    private Map<SObjectType, List<RecordKey>> identityBucketMap = new Map<SObjectType, List<RecordKey>>();

    // Records registered for update, keyed by Id (enables automatic field merging)
    private Map<Id, sObject> updateMap = new Map<Id, sObject>();

    // Dependency graph: tracks insert/update ordering between records
    private final DependencyGraph upsertGraph = new DependencyGraph();

    // Records to delete (executed after all inserts/updates)
    private final List<sObject> recordsForDelete = new List<sObject>();

    // Callbacks to execute after DML succeeds
    private final List<IUnitOfWorkAction> submitActions = new List<IUnitOfWorkAction>();

    // When true (default): registering the same Id twice merges fields silently.
    // When false: registering the same Id twice throws an exception.
    private Boolean overwriteImplicitFieldsOnUpdate = true;

    public void overwriteImplicitFieldsOnUpdate(Boolean overwrite) {
        overwriteImplicitFieldsOnUpdate = overwrite;
    }

    // =========================================================================
    // REGISTER NEW (insert)
    // =========================================================================

    public void registerNew(SObject record) {
        registerNew(record, null, null);
    }

    public void registerNew(List<SObject> recordList) {
        for (sObject obj : recordList) {
            registerNew(obj, null, null);
        }
    }

    /**
     * Register a record for insert, optionally with a lookup dependency.
     * If 'related' is provided, the related record will be inserted first,
     * and its Id will be written to 'relationField' on this record.
     */
    public void registerNew(SObject record, SObjectField relationField, SObject related) {
        if (record.Id != null) {
            throw new UnitOfWorkException('Only non-inserted records can be registered as new.');
        }

        upsertGraph.addNode(record);

        if (related != null) {
            registerDependency(record, relationField, related);
        }
    }

    // =========================================================================
    // REGISTER UPDATED (update with automatic field merging)
    // =========================================================================

    public void registerUpdated(SObject record) {
        registerUpdated(record, null, null);
    }

    public void registerUpdated(List<SObject> recordList) {
        for (sObject obj : recordList) {
            registerUpdated(obj, null, null);
        }
    }

    /**
     * Register a record for update. If the same Id was already registered,
     * the new record's populated fields are merged into the existing registration.
     * This prevents "duplicate Id in list" errors when multiple handlers update
     * different fields on the same record.
     */
    public void registerUpdated(SObject record, SObjectField relationField, SObject related) {
        if (record.Id == null) {
            throw new UnitOfWorkException('Only existing records can be registered for update.');
        }

        if (updateMap.containsKey(record.Id)) {
            if (!overwriteImplicitFieldsOnUpdate) {
                throw new UnitOfWorkException('Record already registered. To include additional changes specify the fields to be updated.');
            }

            sObject obj = updateMap.get(record.Id);

            // Merge: copy all populated fields from the new instance into the existing one
            if (record !== obj) {
                Map<String, Object> valueMap = record.getPopulatedFieldsAsMap();

                for (String key : valueMap.keySet()) {
                    if (key == 'Id') continue;
                    obj.put(key, valueMap.get(key));
                }
            }
        } else {
            updateMap.put(record.Id, record);
            upsertGraph.addNode(record);
        }

        if (related != null) {
            registerDependency(record, relationField, related);
        }
    }

    /** Copy specific field values from source to target SObject. */
    private static void copyFields(sObject source, sObject target, Set<SObjectField> fields) {
        if (source === target) return;

        for (SObjectField field : fields) {
            target.put(field, source.get(field));
        }
    }

    /**
     * Register only specific fields for update (partial update).
     * Creates a minimal SObject instance with only the listed fields.
     * If already registered, merges just these fields into the existing registration.
     */
    public void registerUpdated(SObject record, Set<SObjectField> updatedFields) {
        if (record.Id == null) {
            throw new UnitOfWorkException('Only existing records can be registered for update.');
        }

        if (updatedFields == null || updatedFields.isEmpty()) {
            throw new UnitOfWorkException('Updated fields must be specified for partial updates.');
        }

        if (updateMap.containsKey(record.Id)) {
            copyFields(record, updateMap.get(record.Id), updatedFields);
        } else {
            sObject obj = record.getSObjectType().newSObject(record.Id);
            copyFields(record, obj, updatedFields);
            updateMap.put(obj.Id, obj);
            upsertGraph.addNode(obj);
        }
    }

    public void registerUpdated(List<SObject> records, Set<SObjectField> updatedFields) {
        for (SObject record : records) {
            registerUpdated(record, updatedFields);
        }
    }

    // =========================================================================
    // REGISTER DELETED
    // =========================================================================

    public void registerDeleted(sObject record) {
        if (record.Id == null) {
            throw new UnitOfWorkException('Only existing records can be registered for deletion.');
        }

        recordsForDelete.add(record);
    }

    public void registerDeleted(List<SObject> recordList) {
        for (SObject record : recordList) {
            registerDeleted(record);
        }
    }

    // =========================================================================
    // DEPENDENCIES
    // =========================================================================

    /**
     * Declare that 'record' depends on 'related' (via relationField).
     * This means 'related' will be DML'd first so its Id is available.
     */
    public void registerDependency(SObject record, SObjectField relationField, SObject related) {
        upsertGraph.addEdge(toGraphRecord(related), toGraphRecord(record), relationField);
    }

    /**
     * Resolves a record to its graph node. For existing records (with Id),
     * returns the internal merged instance from updateMap.
     */
    private SObject toGraphRecord(SObject record) {
        if (record == null) {
            throw new UnitOfWorkException('Dependency record cannot be be null.');
        }

        if (record.Id == null) {
            if (!upsertGraph.containsNode(record)) {
                throw new UnitOfWorkException('Cannot add a dependency from/to a record that is not registered.');
            }
            return record;
        } else {
            SObject existing = updateMap.get(record.Id);

            if (existing == null) {
                throw new UnitOfWorkException('Cannot add a dependency from/to a record that is not registered.');
            }

            return existing;
        }
    }

    /** Register a callback to execute after all DML succeeds. */
    public void registerPostSubmitAction(IUnitOfWorkAction action) {
        submitActions.add(action);
    }

    // =========================================================================
    // SUBMIT CHANGES
    // Executes all registered DML in dependency order.
    // =========================================================================

    public void submitChanges() {
        submitChanges(true, true);
    }

    public void submitChanges(Boolean useSavepoint) {
        submitChanges(useSavepoint, true);
    }

    /**
     * Execute all registered DML operations:
     *  1. Sort records by dependency (topological order)
     *  2. Group into batches (each batch = one DML call)
     *  3. Execute upserts batch by batch (parents first, children second)
     *  4. After each batch, populate lookup fields on dependent records
     *  5. Execute deletes
     *  6. Run post-submit actions
     *
     * @param useSavepoint  If true, wraps everything in a savepoint (auto-rollback on failure)
     * @param throwOnError  If true, throws on first failure. If false, returns error details.
     */
    public virtual SubmitResult submitChanges(Boolean useSavepoint, Boolean throwOnError) {
        Savepoint sp = null;
        SubmitResult okResult = null;

        // Nothing to do?
        if (upsertGraph.isEmpty() && recordsForDelete.isEmpty()) {
            return new SubmitResult(0, 0, null);
        }

        // Build execution plan: group records into DML batches by dependency level
        List<List<sObject>> batchGroups = buildBatchGroups(upsertGraph);

        Integer upsertCount = batchGroups.size();
        Integer totalOpCount = upsertCount + (recordsForDelete.isEmpty() ? 0 : 1);

        if (useSavepoint) {
            sp = Database.setSavepoint();
        }

        try {
            // Execute upsert batches in dependency order
            for (Integer i = 0; i < upsertCount; i++) {
                List<sObject> records = batchGroups[i];

                System.debug(LoggingLevel.DEBUG, 'Executing upsert ' + i + ', size: ' + records.size());

                // Mixed-type DML requires same types grouped together
                records.sort();

                SubmitResult uresult = performUpsert(records, i + 1, totalOpCount, throwOnError);

                if (!uresult.isSuccess()) {
                    return uresult;
                }

                // Now that parents have real Ids, populate lookup fields on their children
                for (sObject r : records) {
                    for (DependencyGraph.EdgeResult edge : upsertGraph.getOutgoingEdges(r)) {
                        if (edge.Value != null) {
                            sObject dep = (sObject)edge.Target;
                            sObjectField field = (sObjectField)edge.Value;
                            dep.put(field, r.Id);
                        }
                    }
                }
            }

            // Execute deletes (after all upserts)
            if (!recordsForDelete.isEmpty()) {
                SubmitResult dresult = performDelete(recordsForDelete, upsertCount + 1, totalOpCount, throwOnError);

                if (!dresult.isSuccess()) {
                    return dresult;
                }
            }

            // Run post-submit callbacks
            executeActions(submitActions);

            okResult = new SubmitResult(totalOpCount, totalOpCount, null);

        } finally {
            // Rollback on failure if savepoint was used
            if (sp != null && okResult == null) {
                Database.rollback(sp);
            }

            // Clear all internal state regardless of outcome
            upsertGraph.clear();
            recordsForDelete.clear();
            identityBucketMap.clear();
            updateMap.clear();
            submitActions.clear();
        }

        return okResult;
    }

    private static void executeActions(List<IUnitOfWorkAction> actions) {
        for (IUnitOfWorkAction action : actions) {
            action.doAction();
        }
    }

    // =========================================================================
    // BATCH GROUPING (internal)
    // Converts the dependency graph into ordered batches for DML execution.
    // Records with no dependencies go in batch 0. Records that depend on batch 0
    // go in batch 1. And so on.
    // =========================================================================

    /** Find or create a stable RecordKey wrapper for the given SObject instance. */
    private RecordKey toRecordKey(sObject obj) {
        RecordKey result = null;
        System.assert(obj != null, 'Node object cannot be null.');

        SObjectType mapKey = obj.getSObjectType();
        List<RecordKey> keys = identityBucketMap.get(mapKey);

        if (keys == null) {
            keys = new List<RecordKey>();
            identityBucketMap.put(mapKey, keys);
        } else {
            // Reuse existing key for the same object instance
            for (Integer i = 0, sz = keys.size(); i < sz; i++) {
                RecordKey k = keys[i];
                if (k.Record === obj) {
                    return k;
                }
            }
        }

        Integer idHash = hashSequence++ * 999961;
        result = new RecordKey(obj, idHash);
        keys.add(result);
        return result;
    }

    /**
     * Build DML batch groups from the dependency graph.
     * Each group is a list of records that can be DML'd together.
     * Groups are ordered: group 0 first (no dependencies), group 1 next, etc.
     */
    private List<List<sObject>> buildBatchGroups(DependencyGraph graph) {
        Integer maxBatch = -1;
        Map<RecordKey, Integer> batchMap = new Map<RecordKey, Integer>();

        // Topological sort ensures parents come before children
        List<Object> sortedRecords = graph.getSortedNodes();

        for (Object obj : sortedRecords) {
            RecordKey key = toRecordKey((sObject)obj);
            Integer maxDep = -1;

            // This record's batch must be > all its dependencies' batches
            for (DependencyGraph.EdgeResult edge : graph.getIncomingEdges(obj)) {
                RecordKey incomingKey = toRecordKey((sObject)edge.Source);
                Integer dep = batchMap.get(incomingKey);

                if (dep != null) {
                    maxDep = Math.max(maxDep, dep);
                }
            }

            batchMap.put(key, maxDep + 1);
            maxBatch = Math.max(maxBatch, maxDep + 1);
        }

        // Group records by their batch number
        List<List<sObject>> batchGroups = new List<List<sObject>>(maxBatch + 1);

        for (RecordKey key : batchMap.keySet()) {
            Integer b = batchMap.get(key);

            List<sObject> grp = batchGroups[b];

            if (grp == null) {
                grp = new List<sObject>();
                batchGroups[b] = grp;
            }

            grp.add(key.Record);
        }

        return batchGroups;
    }

    // =========================================================================
    // DML EXECUTION (internal)
    // =========================================================================

    /** Execute a single upsert DML call. Uses allOrNone=false for per-record error capture. */
    private static SubmitResult performUpsert(List<sObject> records, Integer batchNumber, Integer batchCount, Boolean throwOnError) {
        List<Database.UpsertResult> opResult = Database.upsert(records, false);
        List<SubmitResultItem> errorItems = new List<SubmitResultItem>();

        for (Integer i = 0, sz = opResult.size(); i < sz; i++) {
            Database.UpsertResult ur = opResult[i];

            if (!ur.isSuccess()) {
                errorItems.add(new SubmitResultItem(records[i].getSObjectType(), records[i], ur.getErrors(), true));
            }
        }

        if (!errorItems.isEmpty() && throwOnError) {
            String message = buildDmlErrorSummary('Failed to upsert one or more records: ', errorItems);
            throw new UnitOfWorkException(message);
        }

        return new SubmitResult(batchCount, batchNumber, errorItems);
    }

    /** Execute a single delete DML call. Uses allOrNone=false for per-record error capture. */
    private static SubmitResult performDelete(List<sObject> records, Integer batchNumber, Integer batchCount, Boolean throwOnError) {
        List<Database.DeleteResult> opResult = Database.delete(records, false);
        List<SubmitResultItem> errorItems = new List<SubmitResultItem>();

        for (Integer i = 0, sz = opResult.size(); i < sz; i++) {
            Database.DeleteResult dr = opResult[i];

            if (!dr.isSuccess()) {
                errorItems.add(new SubmitResultItem(records[i].getSObjectType(), records[i], dr.getErrors(), false));
            }
        }

        if (!errorItems.isEmpty() && throwOnError) {
            String message = buildDmlErrorSummary('Failed to delete one or more records: ', errorItems);
            throw new UnitOfWorkException(message);
        }

        return new SubmitResult(batchCount, batchNumber, errorItems);
    }

    /** Build a human-readable error summary string from failed DML results. */
    private static String buildDmlErrorSummary(String message, List<SubmitResultItem> items) {
        List<String> errorList = new List<String>();

        for (SubmitResultItem item : items) {
            SObject record = item.getRecord();
            String idSpec = record.Id != null ? (String)record.Id : '(new)';
            String strType = String.valueOf(item.getObjectType());

            for (Database.Error err : item.getErrors()) {
                List<String> fields = err.getFields();

                if (fields != null && !fields.isEmpty()) {
                    String fieldSpec = String.join(fields, ',');
                    errorList.add('{' + strType + ' ' + idSpec + ' :: ' + fieldSpec + '}: ' + err.getMessage());
                } else {
                    errorList.add('{' + strType + ' ' + idSpec + '}: ' + err.getMessage());
                }
            }
        }

        return message + String.join(errorList, '; ');
    }
}