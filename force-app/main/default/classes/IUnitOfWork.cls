/**
 * Base interface for the Unit of Work pattern.
 *
 * A Unit of Work collects multiple DML operations (insert, update, delete) and
 * executes them together in the correct order when submitChanges() is called.
 *
 * Why use it:
 *  - Avoids scattered DML statements across handler code.
 *  - Automatically handles parent-child insert ordering via registerDependency().
 *  - Merges multiple updates to the same record into a single DML call.
 *  - Supports post-submit actions (e.g., fire a platform event after commit).
 *
 * In the trigger framework, you access this via ctx.UnitOfWork.
 * You never call submitChanges() directly - the framework does that for you.
 */
public interface IUnitOfWork {

    /** Register a new record for insert. */
    void registerNew(SObject record);

    /** Register a list of new records for insert. */
    void registerNew(List<SObject> recordList);

    /**
     * Register a new record for insert with a relationship dependency.
     * The related record will be inserted first, and its Id will be set on
     * the relationField of this record before this record is inserted.
     *
     * Example:
     *   Account acc = new Account(Name = 'Acme');
     *   Contact con = new Contact(LastName = 'Smith');
     *   uow.registerNew(acc);
     *   uow.registerNew(con, Contact.AccountId, acc);
     *   // acc is inserted first, then con gets acc.Id in AccountId
     */
    void registerNew(SObject record, SObjectField relationField, SObject related);

    /** Register an existing record for update. If already registered, fields are merged. */
    void registerUpdated(SObject record);

    /** Register a list of existing records for update. */
    void registerUpdated(List<SObject> recordList);

    /** Register an existing record for update with a relationship dependency. */
    void registerUpdated(SObject record, SObjectField relationField, SObject related);

    /**
     * Register specific fields of a record for update.
     * Only the listed fields will be included in the DML. If the record was already
     * registered, these fields are merged into the existing registration.
     *
     * Example:
     *   uow.registerUpdated(myRule, new Set<SObjectField>{ Rule__c.Is_Items_Complete__c });
     */
    void registerUpdated(SObject record, Set<SObjectField> updatedFields);

    /** Register specific fields for a list of records. */
    void registerUpdated(List<SObject> recordList, Set<SObjectField> updatedFields);

    /** Register an existing record for deletion. */
    void registerDeleted(SObject record);

    /** Register a list of existing records for deletion. */
    void registerDeleted(List<SObject> recordList);

    /**
     * Declare that 'record' depends on 'related' via the specified lookup field.
     * This ensures 'related' is processed before 'record' during DML submission.
     */
    void registerDependency(SObject record, SObjectField relationField, SObject related);

    /**
     * Register an action to run after all DML succeeds.
     * Useful for publishing platform events or triggering async work.
     */
    void registerPostSubmitAction(IUnitOfWorkAction action);

    /** Execute all registered DML operations. Called automatically by the framework. */
    void submitChanges();
}