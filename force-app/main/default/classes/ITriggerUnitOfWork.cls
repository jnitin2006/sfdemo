/**
 * Extended Unit of Work interface for trigger execution contexts.
 *
 * Adds the ability to attach contextual data to the DML operation. This data
 * becomes readable by handlers in the NEXT trigger cycle (the one fired by the DML).
 *
 * How it works:
 *  1. Handler A calls ctx.UnitOfWork.setContext('Bypass - X', true)
 *  2. Handler A calls ctx.UnitOfWork.registerUpdated(someRecord)
 *  3. After all handlers finish, the framework commits the DML
 *  4. The DML fires a new trigger cycle
 *  5. In that new cycle, Handler B calls ctx.hasValue('Bypass - X') -> returns true
 *
 * Common use case: setting bypass flags so cascaded triggers know to skip re-processing.
 *
 * Example:
 *   // In an After handler that updates a parent record:
 *   ctx.UnitOfWork.setContext('Bypass - RuleTrigger', true);
 *   ctx.UnitOfWork.registerUpdated(new Rule__c(Id = ruleId, Is_Items_Complete__c = true));
 *   // When Rule__c trigger fires from this update, RuleEvaluationHandler sees the bypass and skips.
 */
public interface ITriggerUnitOfWork extends IUnitOfWork {

    /** Set an operation-level context value (available to all handlers in the next cycle). */
    void setContext(String key, Object value);

    /** Set a record-specific context value (readable via ctx.getValue(key, recordId) in next cycle). */
    void setContext(Id record, String key, Object value);

    /** Set a record-specific context value using an SObject (uses record.Id internally). */
    void setContext(SObject record, String key, Object value);

    /** Set the same context value for multiple records by Id. */
    void setContext(List<Id> records, String key, Object value);

    /** Set the same context value for multiple records by SObject. */
    void setContext(List<SObject> records, String key, Object value);
}