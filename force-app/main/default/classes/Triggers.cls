/**
 *
 * How it works:
 *  1. Each object has one Apex trigger that calls Triggers.run(ObjectType.SObjectType).
 *  2. The framework reads Trigger_Setting__mdt records to find which handler classes to execute.
 *  3. Handlers run in Order__c sequence: ascending for BEFORE, descending (reversed) for AFTER.
 *  4. All DML from handlers is collected in a Unit of Work and committed after all handlers finish.
 *
 * Features:
 *  - Enable/disable handlers via metadata without code deployment.
 *  - Multiple handlers per object with controlled execution order.
 *  - Record type filtering: handlers only process records matching configured record types.
 *  - Permission-based bypass: skip handlers when the user has a specific custom permission.
 *  - Context value sharing: pass data between handlers and across trigger cycles.
 *  - Recursion protection: throws an exception if nesting exceeds MAX_RECURSION_DEPTH (16).
 *
 * Usage in a trigger:
 *   trigger AccountTrigger on Account (before insert, after insert, before update, after update) {
 *       Triggers.run(Account.SObjectType);
 *   }
 *
 * !Tested-By: TriggersTest
 */
public without sharing class Triggers {

    // =========================================================================
    // HANDLER INTERFACES
    // Implement one or more of these in your handler class to respond to
    // specific trigger operations. The framework auto-detects which interfaces
    // your class implements and only calls it for matching operations.
    //
    // Example:
    //   public class MyHandler implements Triggers.BeforeInsert, Triggers.AfterUpdate {
    //       public void beforeInsert(Triggers.Context ctx) { ... }
    //       public void afterUpdate(Triggers.Context ctx) { ... }
    //   }
    // =========================================================================

    public interface BeforeInsert {
        void beforeInsert(Context context);
    }

    public interface AfterInsert {
        void afterInsert(Context context);
    }

    public interface BeforeUpdate {
        void beforeUpdate(Context context);
    }

    public interface AfterUpdate {
        void afterUpdate(Context context);
    }

    public interface BeforeDelete {
        void beforeDelete(Context context);
    }

    public interface AfterDelete {
        void afterDelete(Context context);
    }

    public interface AfterUndelete {
        void afterUndelete(Context context);
    }

    // =========================================================================
    // FILTERED HANDLER BASE CLASS
    // Extend this if your handler needs to:
    //   - Skip execution entirely based on a condition (override isEnabled)
    //   - Filter which individual records to process (override appliesTo)
    //
    // Example:
    //   public class MyHandler extends Triggers.FilteredHandler implements Triggers.BeforeUpdate {
    //       public override Boolean isEnabled(Triggers.Context ctx) {
    //           return !ctx.hasValue('Bypass - MyObject');
    //       }
    //       public override Boolean appliesTo(Triggers.Context ctx, SObject record) {
    //           return record.get('Status__c') == 'Active';
    //       }
    //       public void beforeUpdate(Triggers.Context ctx) { ... }
    //   }
    // =========================================================================

    public abstract class FilteredHandler {

        /**
         * Return false to skip this handler entirely for the current trigger execution.
         * Useful for bypass patterns where another handler signals "don't run me."
         */
        public virtual Boolean isEnabled(Context context) {
            return true;
        }

        /**
         * Return false to exclude a specific record from processing.
         * This works alongside record type filtering - a record must pass BOTH filters.
         */
        public virtual Boolean appliesTo(Context context, sObject record) {
            return true;
        }
    }

    // =========================================================================
    // SETTINGS LOADER INTERFACE
    // Abstraction for fetching handler configuration. The default implementation
    // queries Trigger_Setting__mdt. Replace via setLoader() in tests to inject mocks.
    // =========================================================================

    public interface ITriggerSettingLoader {
        List<Trigger_Setting__mdt> getActiveSettings(SObjectType objectType);
    }

    // =========================================================================
    // BYPASS CONTROLS
    // Use these static methods to programmatically skip trigger handlers.
    // Bypasses are scoped to the current context frame and inherited by child frames.
    //
    // Example - bypass all Account handlers during a data migration:
    //   Triggers.bypass(Account.SObjectType);
    //   insert accounts; // no Account trigger handlers will fire
    //   Triggers.clearBypass(Account.SObjectType);
    // =========================================================================

    /** Skip all handlers for the given object type in the current scope. */
    public static void bypass(SObjectType objectType) {
        currentFrame.bypass(objectType);
    }

    /** Re-enable handlers for the given object type in the current scope. */
    public static void clearBypass(SObjectType objectType) {
        currentFrame.bypass(objectType, false);
    }

    /** Skip ALL handlers for ALL objects in the current scope. */
    public static void bypassAll() {
        currentFrame.setBypassAll(true);
    }

    /** Re-enable all handlers after a global bypass. */
    public static void clearBypassAll() {
        currentFrame.setBypassAll(false);
    }

    // =========================================================================
    // TRIGGER UNIT OF WORK (internal)
    // Wraps SObjectUnitOfWork with context-sharing capabilities.
    //
    // How context sharing works:
    //   1. Handler calls ctx.UnitOfWork.setContext('Bypass - X', true)
    //   2. The value is stored in the UoW's internal map (NOT yet readable by ctx.getValue)
    //   3. After ALL handlers finish, the framework calls submitChangesInternal()
    //   4. submitChangesInternal() pushes all stored values into a new ContextFrame
    //   5. The DML fires, triggering the next trigger cycle
    //   6. In that next cycle, handlers CAN read the value via ctx.hasValue('Bypass - X')
    //
    // This means UoW context is for CROSS-CYCLE communication (Handler A in cycle 1
    // passes data to Handler B in cycle 2). For INTRA-CYCLE sharing between sibling
    // handlers, use Triggers.setContextValue() instead.
    // =========================================================================

    private class TriggerSObjectUnitOfWork extends SObjectUnitOfWork implements ITriggerUnitOfWork {

        // Operation-level values: shared with ALL handlers in the next trigger cycle
        private final Map<String, Object> valueMap = new Map<String, Object>();

        // Record-level values: keyed by (name + recordId), shared in next cycle
        private final Map<String, Map<Id, Object>> valueRecordMap = new Map<String, Map<Id, Object>>();

        // Safety lock: only the framework can submit, not individual handlers
        private Boolean canSubmit = false;

        public void setContext(String name, Object value) {
            valueMap.put(name, value);
        }

        public void setContext(Id record, String name, Object value) {
            if (record == null) {
                throw new SObjectUnitOfWork.UnitOfWorkException('Record ID cannot be null.');
            }

            Map<Id, Object> recordMap = valueRecordMap.get(name);

            if (recordMap == null) {
                recordMap = new Map<Id, Object>();
                valueRecordMap.put(name, recordMap);
            }

            recordMap.put(record, value);
        }

        public void setContext(SObject record, String name, Object value) {
            setContext(record.Id, name, value);
        }

        public void setContext(List<Id> recordList, String name, Object value) {
            for (Integer i = 0, sz = recordList.size(); i < sz; i++) {
                setContext(recordList[i], name, value);
            }
        }

        public void setContext(List<SObject> recordList, String name, Object value) {
            for (Integer i = 0, sz = recordList.size(); i < sz; i++) {
                setContext(recordList[i].Id, name, value);
            }
        }

        /** Called only by the framework after all handlers finish. Never call directly. */
        private void submitChangesInternal(Boolean useSavepoint) {
            canSubmit = true;
            submitChanges(useSavepoint, true);
        }

        /**
         * Pushes stored context values into a new frame, then executes DML.
         * The new frame is visible to any triggers that fire as a result of the DML.
         * After DML completes, the frame is removed (values no longer visible).
         */
        public override SubmitResult submitChanges(Boolean useSavepoint, Boolean throwOnError) {
            if (!canSubmit) {
                throw new SObjectUnitOfWork.UnitOfWorkException('Operation not allowed within trigger handler execution.');
            }

            // Push a child frame so cascaded triggers can read our context values
            beginContext();

            try {
                // Copy operation-level values into the frame
                for (String key : valueMap.keySet()) {
                    currentFrame.setValue(key, valueMap.get(key));
                }

                // Copy record-level values into the frame
                for (String mapKey : valueRecordMap.keySet()) {
                    Map<Id, Object> recordMap = valueRecordMap.get(mapKey);

                    for (Id record : recordMap.keySet()) {
                        currentFrame.setValue(mapKey, record, recordMap.get(record));
                    }
                }

                return super.submitChanges(useSavepoint, throwOnError);
            } finally {
                // Pop the frame - context values are no longer visible after DML completes
                endContext();
                canSubmit = false;
            }
        }
    }

    /** Exception thrown by the trigger framework for configuration or runtime errors. */
    public class TriggerException extends Exception {}

    // =========================================================================
    // CONTEXT CLASS
    // Passed to every handler method. Provides access to:
    //   - The records being processed (NewList, OldList, NewMap, OldMap)
    //   - Operation type helpers (isInsert, isUpdate, isDelete, isBefore, isAfter)
    //   - Field change detection (isFieldChanged, isAnyFieldChanged)
    //   - Context values from prior trigger cycles (getValue, hasValue)
    //   - The shared Unit of Work for registering DML (UnitOfWork)
    //
    // Important: NewList/OldList contain ONLY the records that passed through
    // record type filtering and appliesTo() checks. They may be a subset of
    // the full Trigger.new/old.
    // =========================================================================

    public class Context {
        private TriggerSObjectUnitOfWork uow;
        private ContextFrame frame;
        private List<sObject> newRecordsFiltered;
        private List<sObject> oldRecordsFiltered;
        private List<sObject> newRecords;
        private List<sObject> oldRecords;
        private Map<Id, sObject> newRecordsMapFiltered;
        private Map<Id, sObject> oldRecordsMapFiltered;
        private Boolean isAfterFilter = false;
        private SObjectType sObjectType;
        private TriggerOperation operationType;

        public Context(SObjectType sObjectType, List<SObject> newRecords, List<SObject> oldRecords, TriggerOperation operationType) {
            this.sObjectType = sObjectType;
            this.newRecords = newRecords;
            this.oldRecords = oldRecords;
            this.operationType = operationType;
            // Capture the active frame at construction time so getValue() reads from
            // the correct scope even if the frame stack changes during execution
            this.frame = currentFrame;
        }

        /** True if running in Before Insert, Before Update, or Before Delete. */
        public Boolean isBefore() {
            return operationType == TriggerOperation.BEFORE_INSERT ||
                operationType == TriggerOperation.BEFORE_UPDATE ||
                operationType == TriggerOperation.BEFORE_DELETE;
        }

        /** True if running in After Insert, After Update, After Delete, or After Undelete. */
        public Boolean isAfter() {
            return !isBefore();
        }

        /** True if the operation is an insert (before or after). */
        public Boolean isInsert() {
            return operationType == TriggerOperation.BEFORE_INSERT || operationType == TriggerOperation.AFTER_INSERT;
        }

        /** True if the operation is an update (before or after). */
        public Boolean isUpdate() {
            return operationType == TriggerOperation.BEFORE_UPDATE || operationType == TriggerOperation.AFTER_UPDATE;
        }

        /** True if the operation is a delete (before or after). */
        public Boolean isDelete() {
            return operationType == TriggerOperation.BEFORE_DELETE || operationType == TriggerOperation.AFTER_DELETE;
        }

        /** True if the operation is an undelete (after only). */
        public Boolean isUndelete() {
            return operationType == TriggerOperation.AFTER_UNDELETE;
        }

        /** Get the old (prior) version of a record by its Id. Only available in update/delete. */
        public SObject getPrior(Id recordId) {
            return this.OldMap.get(recordId);
        }

        /** Get the old (prior) version of a record. Shorthand for getPrior(record.Id). */
        public SObject getPrior(SObject record) {
            return this.OldMap.get(record.Id);
        }

        // --- Internal: called by the framework to set filtered record lists ---
        private void setFilterData(List<sObject> newRecordsFiltered, List<sObject> oldRecordsFiltered) {
            this.newRecordsFiltered = newRecordsFiltered;
            this.oldRecordsFiltered = oldRecordsFiltered;
            this.newRecordsMapFiltered = null;
            this.oldRecordsMapFiltered = null;
            this.isAfterFilter = true;
        }

        private void clearFilterData() {
            this.newRecordsFiltered = null;
            this.oldRecordsFiltered = null;
            this.newRecordsMapFiltered = null;
            this.oldRecordsMapFiltered = null;
            this.isAfterFilter = false;
        }

        /**
         * The shared Unit of Work for this trigger execution.
         * Use this to register records for insert, update, or delete.
         * DML is automatically committed after all handlers finish.
         *
         * Example:
         *   ctx.UnitOfWork.registerUpdated(new Account(Id = acc.Id, Name = 'New Name'));
         */
        public ITriggerUnitOfWork UnitOfWork {
            get {
                if (uow == null) {
                    uow = new TriggerSObjectUnitOfWork();
                }
                return uow;
            }
        }

        /** The filtered list of new/current records for this handler to process. */
        public List<SObject> NewList {
            get {
                assertFilter();
                return newRecordsFiltered;
            }
        }

        /** The filtered list of old (prior) records. Null for insert/undelete operations. */
        public List<SObject> OldList {
            get {
                assertFilter();
                return oldRecordsFiltered;
            }
        }

        /** Map version of NewList, keyed by record Id. Lazily built on first access. */
        public Map<Id, SObject> NewMap {
            get {
                assertFilter();
                if (newRecordsMapFiltered == null) {
                    newRecordsMapFiltered = new Map<Id,sObject>(newRecordsFiltered);
                }
                return newRecordsMapFiltered;
            }
        }

        /** Map version of OldList, keyed by record Id. Lazily built on first access. */
        public Map<Id, SObject> OldMap {
           get {
                assertFilter();
                if (oldRecordsMapFiltered == null && oldRecordsFiltered != null) {
                    oldRecordsMapFiltered = new Map<Id,sObject>(oldRecordsFiltered);
                }
                return oldRecordsMapFiltered;
            }
        }

        /** The SObject type being processed in this trigger (e.g., Account.SObjectType). */
        public SObjectType ObjectType {
            get {
                return sObjectType;
            }
        }

        /**
         * Read a named context value set by a prior trigger cycle.
         * Returns null if the value doesn't exist.
         *
         * Example: Object val = ctx.getValue('Bypass - RuleTrigger');
         */
        public Object getValue(String name) {
            return frame.getValue(name);
        }

        /**
         * Read a record-specific context value set by a prior trigger cycle.
         *
         * Example: Object val = ctx.getValue('Is_Complete', parentRuleId);
         */
        public Object getValue(String name, Id record) {
            return frame.getValue(name, record);
        }

        /** Returns true if a named context value exists and is not null. */
        public Boolean hasValue(String name) {
            return frame.getValue(name) != null;
        }

        /** Returns true if a record-specific context value exists and is not null. */
        public Boolean hasValue(String name, Id record) {
            return frame.getValue(name, record) != null;
        }

        /**
         * Check if a field value changed between old and new versions of the record.
         * For insert operations, always returns true (every field is "new").
         *
         * Example:
         *   if (ctx.isFieldChanged(rule, Rule__c.Condition_Logic__c)) { ... }
         */
        public Boolean isFieldChanged(sObject record, SObjectField field) {
            if (oldRecords == null) return true;

            sObject old = this.OldMap.get(record.Id);
            return record.get(field) != old.get(field);
        }

        /**
         * Check if ANY of the specified fields changed. Returns true on first match.
         * For insert operations, always returns true.
         *
         * Example:
         *   Set<SObjectField> fields = new Set<SObjectField>{ Rule__c.Name, Rule__c.Status__c };
         *   if (ctx.isAnyFieldChanged(rule, fields)) { ... }
         */
        public Boolean isAnyFieldChanged(sObject record, Set<SObjectField> fields) {
            if (oldRecords == null) return true;

            sObject old = this.OldMap.get(record.Id);

            for (SObjectField field : fields) {
                if (record.get(field) != old.get(field)) return true;
            }

            return false;
        }

        /** Throws if handler code tries to access NewList/OldList before filtering is done. */
        private void assertFilter() {
            if (!this.isAfterFilter) {
                throw new TriggerException('Context data cannot be accessed before record filtering is completed.');
            }
        }
    }

    // =========================================================================
    // CONTEXT FRAME (internal)
    // A stack-based data structure that holds key-value pairs and bypass settings.
    // Each trigger cycle pushes a new frame (child) on top. When the cycle ends,
    // the frame is popped. Value lookups traverse up the stack (child -> parent)
    // so child frames inherit parent values automatically.
    //
    // This is what makes bypass patterns work across cascaded triggers:
    //   Cycle 1 handler sets: ctx.UnitOfWork.setContext('Bypass - X', true)
    //   UoW submit pushes a child frame with that value
    //   Cycle 2 handler reads: ctx.hasValue('Bypass - X') -> walks up to find it -> true
    // =========================================================================

    @TestVisible
    private class ContextFrame {
        private final ContextFrame parent;
        private final Map<String, Object> valueMap;
        private final Map<String, Map<Id, Object>> recordValueMap;
        private final Map<SObjectType, Boolean> bypassMap;
        private Boolean bypassAll = false;

        public ContextFrame(ContextFrame parent) {
            this.parent = parent;
            this.valueMap = new Map<String, Object>();
            this.recordValueMap = new Map<String, Map<Id, Object>>();
            this.bypassMap = new Map<SObjectType, Boolean>();
        }

        public ContextFrame parent() {
            return parent;
        }

        /** Look up a value by name. If not found in this frame, check parent. */
        public Object getValue(String name) {
            Object result = valueMap.get(name);

            if (result == null && parent != null) {
                return parent.getValue(name);
            }

            return result;
        }

        /** Look up a record-specific value. If not found in this frame, check parent. */
        public Object getValue(String name, Id record) {
            Object result = null;
            Map<Id, Object> recordMap = recordValueMap.get(name);

            if (recordMap != null)
                result = recordMap.get(record);

            if (result == null && parent != null)
                return parent.getValue(name, record);

            return result;
        }

        public void setValue(String name, Object value) {
            valueMap.put(name, value);
        }

        public void setValue(String name, Id record, Object value) {
            Map<Id, Object> recordMap = recordValueMap.get(name);

            if (recordMap == null) {
                recordMap = new Map<Id, Object>();
                recordValueMap.put(name, recordMap);
            }

            recordMap.put(record, value);
        }

        /** Check if this object type is bypassed. Traverses up to parent if not found locally. */
        public Boolean isBypassed(SObjectType objectType) {
            Boolean result = bypassMap.get(objectType);

            if (result != null) {
                return result;
            } else {
                return parent != null ? parent.isBypassed(objectType) : false;
            }
        }

        public void bypass(SObjectType objectType) {
            bypass(objectType, true);
        }

        public void bypass(SObjectType objectType, Boolean bypass) {
            bypassMap.put(objectType, bypass);
        }

        public void setBypassAll(Boolean bypass) {
            bypassAll = bypass;
        }

        public Boolean isBypassAll() {
            return bypassAll;
        }
    }

    // =========================================================================
    // DATABASE LOADER (internal)
    // Default implementation that reads handler configuration from
    // Trigger_Setting__mdt custom metadata. Results are cached per object type
    // for the duration of the transaction.
    // =========================================================================

    private class DatabaseLoader implements ITriggerSettingLoader {
        public List<Trigger_Setting__mdt> getActiveSettings(SObjectType objectType) {
            return [
                SELECT DeveloperName, Type__c, Component_Name__c, Record_Types__c, Bypass_Permission__c, Include_Empty_Record_Type__c
                FROM Trigger_Setting__mdt
                WHERE Enabled__c = TRUE AND SObject__r.QualifiedApiName = :String.valueOf(objectType)
                ORDER BY Order__c, DeveloperName
            ];
        }
    }

    // =========================================================================
    // STATIC STATE
    // These variables persist for the entire Apex transaction.
    // =========================================================================

    /** Maximum allowed nesting depth before the framework throws to prevent infinite loops. */
    public static final Integer MAX_RECURSION_DEPTH = 16;

    /** The top of the context frame stack. All value lookups start here. */
    public static ContextFrame currentFrame = new ContextFrame(null);

    /** Tracks how many nested trigger cycles are currently active. */
    private static Integer currentDepth = 0;

    /** Cache: handler settings per object type (queried once, reused for the transaction). */
    private static final Map<SObjectType, List<Trigger_Setting__mdt>> handlerMap = new Map<SObjectType, List<Trigger_Setting__mdt>>();

    /** Cache: resolved record type IDs per handler class name. */
    private static final Map<String, Set<Id>> handlerRecordTypesMap = new Map<String, Set<Id>>();

    /** The active settings loader. Replaceable for unit testing via setLoader(). */
    private static ITriggerSettingLoader defaultLoader = new DatabaseLoader();

    /** Maps each trigger operation to its corresponding handler interface type. */
    private static final Map<TriggerOperation, Type> handlerOperationMap = new Map<TriggerOperation, Type> {
        TriggerOperation.BEFORE_INSERT => BeforeInsert.class,
        TriggerOperation.AFTER_INSERT => AfterInsert.class,
        TriggerOperation.BEFORE_UPDATE => BeforeUpdate.class,
        TriggerOperation.AFTER_UPDATE => AfterUpdate.class,
        TriggerOperation.BEFORE_DELETE => BeforeDelete.class,
        TriggerOperation.AFTER_DELETE => AfterDelete.class,
        TriggerOperation.AFTER_UNDELETE => AfterUndelete.class
    };

    // =========================================================================
    // PUBLIC ENTRY POINTS
    // Call one of these from your Apex trigger. Nothing else.
    // =========================================================================

    /**
     * Execute all configured handlers for the given object type.
     * This is the standard entry point for all triggers.
     *
     * Usage:
     *   trigger AccountTrigger on Account (before insert, after update, ...) {
     *       Triggers.run(Account.SObjectType);
     *   }
     */
    public static void run(SObjectType objectType) {
        runWithContext(objectType, new Context(objectType, Trigger.new, Trigger.old, Trigger.operationType));
    }

    /**
     * Execute a specific handler class directly, bypassing metadata configuration.
     * Useful when you need a handler to run unconditionally regardless of metadata settings.
     */
    public static void run(SObjectType objectType, Type handlerClass) {
        runHandlerWithContext(objectType, handlerClass, new Context(objectType, Trigger.new, Trigger.old, Trigger.operationType));
    }

    // =========================================================================
    // EXECUTION ENGINE (internal)
    // =========================================================================

    /**
     * Core execution loop. Loads handlers, runs them in order, then commits UoW DML.
     * BEFORE handlers run in ascending Order__c (1, 2, 3).
     * AFTER handlers run in DESCENDING Order__c (3, 2, 1) - this is intentional
     * so that higher-order handlers (which often depend on lower-order results)
     * execute first in the after phase.
     */
    @testVisible
    private static void runWithContext(SObjectType objectType, Context ctx) {
        // Respect any active bypasses
        if (currentFrame.isBypassed(objectType) || currentFrame.isBypassAll()) return;

        List<Trigger_Setting__mdt> handlerList = loadActiveHandlers(objectType);
        if (handlerList.isEmpty()) return;

        // Guard against infinite recursion
        if (currentDepth > MAX_RECURSION_DEPTH) {
            throw new TriggerException('Maximum trigger recursion depth exceeded.');
        }

        currentDepth++;

        try {
            if (ctx.isBefore()) {
                // BEFORE: run handlers in ascending order (1 -> 2 -> 3)
                for (Integer i = 0, sz = handlerList.size(); i < sz; i++) {
                    executeHandler(handlerList[i], ctx);
                }
            } else {
                // AFTER: run handlers in descending order (3 -> 2 -> 1)
                for (Integer i = handlerList.size() - 1; i >= 0; i--) {
                    executeHandler(handlerList[i], ctx);
                }
            }

            // Commit all DML registered by handlers during this cycle
            if (ctx.uow != null) {
                ctx.uow.submitChangesInternal(true);
            }

        } finally {
            Logger.flushMessages();
            currentDepth--;
        }
    }

    /** Same as runWithContext but for a single explicitly-specified handler class. */
    @testVisible
    private static void runHandlerWithContext(SObjectType objectType, Type handlerClass, Context ctx) {
        if (currentFrame.isBypassed(objectType) || currentFrame.isBypassAll()) return;

        if (currentDepth > MAX_RECURSION_DEPTH) {
            throw new TriggerException('Maximum trigger recursion depth exceeded.');
        }

        currentDepth++;

        try {
            executeHandlerClass(handlerClass, ctx, null, true);

            if (ctx.uow != null) {
                ctx.uow.submitChangesInternal(true);
            }

        } finally {
            Logger.flushMessages();
            currentDepth--;
        }
    }

    /**
     * Resolves a single Trigger_Setting__mdt record into an Apex class and executes it.
     * Handles permission-based bypass and record type lookup before delegating to executeHandlerClass.
     */
    private static void executeHandler(Trigger_Setting__mdt setting, Context ctx) {
        // Only Apex handlers are supported (future: Flow, etc.)
        if (setting.Type__c != 'Apex') return;

        String className = setting.Component_Name__c;
        Type apexClass = Type.forName(className);

        if (apexClass == null) {
            throw new TriggerException('Class "' + className + '" was not found or is not accessible.');
        }

        // Skip if the running user has the configured bypass permission
        if (String.isNotBlank(setting.Bypass_Permission__c) && FeatureManagement.checkPermission(setting.Bypass_Permission__c))
            return;

        // Get pre-resolved record type IDs for this handler (may be null = no filter)
        Set<Id> recordTypeIds = handlerRecordTypesMap.get(className);

        executeHandlerClass(apexClass, ctx, recordTypeIds, setting.Include_Empty_Record_Type__c);
    }

    /**
     * The main handler execution method. This is where the actual work happens:
     *  1. Checks if the handler class implements the current operation's interface
     *  2. Checks isEnabled() if the handler extends FilteredHandler
     *  3. Filters records by record type and appliesTo()
     *  4. Calls the appropriate handler method with the filtered record lists
     *  5. Catches and logs exceptions (only at top-level, not in nested/batch contexts)
     */
    private static void executeHandlerClass(Type apexClass, Context ctx, Set<Id> recordTypeIds, Boolean handleEmptyRT) {
        // Skip if this class doesn't implement the interface for the current operation
        // e.g., a BeforeInsert-only handler won't run during AfterUpdate
        if (!handlerOperationMap.get(ctx.operationType).isAssignableFrom(apexClass)) {
            return;
        }

        List<sObject> newList = null;
        List<sObject> oldList = null;

        Object apexObject = apexClass.newInstance();
        FilteredHandler filteredObject = apexObject instanceOf FilteredHandler ? (FilteredHandler)apexObject : null;

        // Check handler-level enable/disable (e.g., bypass pattern)
        if (filteredObject != null && !filteredObject.isEnabled(ctx)) return;

        Boolean isInsert = ctx.isInsert();
        Boolean isDelete = ctx.isDelete();
        newList = newListLike(ctx.newRecords);
        oldList = newListLike(ctx.oldRecords);

        Integer sz = isDelete ? ctx.oldRecords.size() : ctx.newRecords.size();

        // Filter records: apply record type filter + appliesTo() for each record
        for (Integer i = 0; i < sz; i++) {
            sObject record = isDelete ? ctx.oldRecords[i] : ctx.newRecords[i];

            // Custom record-level filter from the handler
            if (filteredObject != null && !filteredObject.appliesTo(ctx, record)) continue;

            // Record type filter from metadata configuration
            if (recordTypeIds != null && !recordTypeIds.isEmpty()) {
                Id currentRecordTypeId = (Id)record.get('RecordTypeId');
                if (!recordTypeIds.contains(currentRecordTypeId) && !(handleEmptyRT && currentRecordTypeId == null)) continue;
            }

            if (isDelete) {
                oldList.add(record);
            } else {
                newList.add(record);

                if (!isInsert && !ctx.isUndelete()) {
                    oldList.add(ctx.oldRecords[i]);
                }
            }
        }

        // If all records were filtered out, skip execution entirely
        if (isDelete && oldList.isEmpty()) return;
        if (!isDelete && newList.isEmpty()) return;

        try {
            // Set the filtered lists on the context so NewList/OldList/NewMap/OldMap work
            ctx.setFilterData(newList, oldList);

            // Dispatch to the correct handler method
            switch on ctx.operationType {
                when BEFORE_INSERT {
                    ((BeforeInsert)apexObject).beforeInsert(ctx);
                }
                when AFTER_INSERT {
                    ((AfterInsert)apexObject).afterInsert(ctx);
                }
                when BEFORE_UPDATE {
                    ((BeforeUpdate)apexObject).beforeUpdate(ctx);
                }
                when AFTER_UPDATE {
                    ((AfterUpdate)apexObject).afterUpdate(ctx);
                }
                when BEFORE_DELETE {
                    ((BeforeDelete)apexObject).beforeDelete(ctx);
                }
                when AFTER_DELETE {
                    ((AfterDelete)apexObject).afterDelete(ctx);
                }
                when AFTER_UNDELETE {
                    ((AfterUndelete)apexObject).afterUndelete(ctx);
                }
            }
        } catch (Exception ex) {
            // Log exceptions only at the outermost trigger level in synchronous context.
            // Nested handlers and async contexts handle their own logging.
            if (currentDepth <= 1 && !System.isBatch() && !System.isQueueable() && !System.isScheduled() && !System.isFuture()) {
                Logger.forComponent(apexClass.getName()).error(ex);
            }
            throw ex;
        } finally {
            ctx.clearFilterData();
        }
    }

    // =========================================================================
    // HANDLER LOADING & CACHING
    // =========================================================================

    /**
     * Loads and caches handler settings for the given object type.
     * First call queries the database; subsequent calls return the cached list.
     * Also pre-resolves record type developer names into IDs for faster filtering.
     */
    private static List<Trigger_Setting__mdt> loadActiveHandlers(SObjectType objectType) {
        List<Trigger_Setting__mdt> handlerList = handlerMap.get(objectType);

        if (handlerList == null) {
            handlerList = defaultLoader.getActiveSettings(objectType);
            handlerMap.put(objectType, handlerList);

            // Pre-resolve record type names to IDs for each handler that has a filter
            Map<String, RecordTypeInfo> rtInfoMap = null;

            for (Trigger_Setting__mdt setting : handlerList) {
                if (String.isNotBlank(setting.Record_Types__c)) {
                    // Lazy-load the describe (only if at least one handler uses RT filtering)
                    if (rtInfoMap == null) {
                        rtInfoMap = objectType.getDescribe().getRecordTypeInfosByDeveloperName();
                    }

                    Set<Id> recordTypeIds = new Set<Id>();

                    for (String name : splitLines(setting.Record_Types__c)) {
                        if (String.isNotBlank(name) && rtInfoMap.containsKey(name)) {
                            recordTypeIds.add(rtInfoMap.get(name).getRecordTypeId());
                        }
                    }

                    handlerRecordTypesMap.put(setting.Component_Name__c, recordTypeIds);
                }
            }
        }

        return handlerList;
    }

    /** Replace the settings loader (for unit testing with mock metadata). */
    @testVisible
    private static void setLoader(ITriggerSettingLoader loader) {
        defaultLoader = loader;
    }

    // =========================================================================
    // CONTEXT FRAME MANAGEMENT (public)
    // Use these to manually push/pop context frames when you need scoped values
    // outside the normal trigger cycle (e.g., in service classes or batch jobs).
    // =========================================================================

    /**
     * Push a new child frame onto the context stack.
     * Values set after this call are scoped to this frame and will disappear when endContext() is called.
     */
    public static void beginContext() {
        currentFrame = new ContextFrame(currentFrame);
    }

    /**
     * Pop the current frame off the context stack, restoring the parent frame.
     * Throws if you try to pop the root frame (mismatched begin/end calls).
     */
    public static void endContext() {
        if (currentFrame.parent() == null) {
            throw new TriggerException('Cannot leave top-level context. There is a likely mismatch of beginContext/endContext calls.');
        }

        currentFrame = currentFrame.parent();
    }

    // =========================================================================
    // INTRA-CYCLE CONTEXT VALUES
    // Use these to share data between sibling handlers within the SAME trigger cycle.
    // Unlike UoW.setContext() (which is only readable in the NEXT cycle), these are
    // immediately readable by subsequent handlers in the current cycle.
    //
    // Requires an active context (beginContext() must have been called, which the
    // framework does automatically during trigger execution).
    //
    // Example:
    //   // Handler A (runs first):
    //   Triggers.setContextValue('ComputedTotal', recordId, 500);
    //
    //   // Handler B (runs second, same cycle):
    //   Integer total = (Integer) ctx.getValue('ComputedTotal', recordId); // 500
    // =========================================================================

    /** Set a named value directly on the current context frame (immediately readable). */
    public static void setContextValue(String name, Object value) {
        if (currentFrame.parent() == null) {
            throw new TriggerException('Cannot set a value without starting a context first.');
        }

        currentFrame.setValue(name, value);
    }

    /** Set a record-specific value directly on the current context frame (immediately readable). */
    public static void setContextValue(String name, Id record, Object value) {
        if (currentFrame.parent() == null) {
            throw new TriggerException('Cannot set a value without starting a context first.');
        }

        currentFrame.setValue(name, record, value);
    }

    // =========================================================================
    // UTILITIES
    // =========================================================================

    /** Splits a multiline string (newline-separated) into a list of trimmed strings. */
    private static List<String> splitLines(String str) {
        return String.isBlank(str) ? new List<String>() : str.split('\n|\r\n');
    }

    /**
     * Creates a new empty List of the same concrete SObject type as the input.
     * This preserves the ability to cast (e.g., (List<Account>) newList) which
     * would fail if we used a generic new List<SObject>().
     */
    private static List<sObject> newListLike(List<sObject> listObj) {
        if (listObj == null) return null;
        List<sObject> result = listObj.clone();
        result.clear();
        return result;
    }
}