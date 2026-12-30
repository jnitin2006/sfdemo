/**
 * Scheduled Case SLA monitor (CRM-TEST-003). Finds open Cases whose next SLA check is due and passes them
 * to CaseSlaEscalationService. When it finishes it starts CaseSlaNotificationRetryBatch if any notifications
 * failed earlier.
 *
 * Scales to millions of Cases: only open Cases with SLA_Next_Evaluation__c in the past are read, and that
 * field is cleared once a Case closes or reaches the last escalation level, so the set stays small. A
 * QueryLocator streams the records in chunks rather than loading them into memory.
 *
 * Sharing: WITHOUT SHARING on purpose. This is trusted system automation started by an administrator's
 * schedule; it must check every open Case whatever the running user can see. It exposes no data to users,
 * runs no dynamic SOQL and takes no user input.
 *
 * !Tested-By: CaseSlaEscalationServiceTest, CaseSlaMonitorSchedulerTest
 */
public without sharing class CaseSlaMonitorBatch implements Database.Batchable<SObject> {

    private final Datetime runTime;

    public CaseSlaMonitorBatch() {
        this.runTime = CaseSlaCalculator.now();
    }

    public Database.QueryLocator start(Database.BatchableContext context) {
        Datetime dueBy = runTime;
        return Database.getQueryLocator([
            SELECT Id
            FROM Case
            WHERE IsClosed = FALSE AND SLA_Next_Evaluation__c != NULL AND SLA_Next_Evaluation__c <= :dueBy
            WITH SYSTEM_MODE
            ORDER BY SLA_Next_Evaluation__c
        ]);
    }

    public void execute(Database.BatchableContext context, List<Case> scope) {
        // Re-read the Cases so the latest values are used, even if they changed after the batch started.
        CaseSlaEscalationService.evaluate(CaseSlaEscalationService.queryCases(new Map<Id, Case>(scope).keySet()));
    }

    public void finish(Database.BatchableContext context) {
        if (CaseSlaNotificationRetryBatch.hasWork()) {
            Database.executeBatch(new CaseSlaNotificationRetryBatch(), CaseSlaConfig.settings().batchSize);
        }
    }
}
