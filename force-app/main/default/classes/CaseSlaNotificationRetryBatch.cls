/**
 * Retries Case SLA escalation notifications that failed for a temporary reason (CRM-TEST-003).
 * It updates the existing history rows (never adds new ones), so retries cannot duplicate history.
 * After the configured number of retries a row becomes Permanently Failed and is not tried again.
 *
 * Sharing: WITHOUT SHARING on purpose, for the same reason as CaseSlaMonitorBatch: trusted system
 * automation that must reach every failed escalation. No user input and no dynamic SOQL.
 *
 * !Tested-By: CaseSlaEscalationServiceTest
 */
public without sharing class CaseSlaNotificationRetryBatch implements Database.Batchable<SObject> {

    /** True when at least one notification is waiting to be retried. */
    public static Boolean hasWork() {
        return ![
            SELECT Id FROM Case_SLA_Escalation__c
            WHERE Notification_Result__c = :CaseSlaEscalationService.RESULT_FAILED
            WITH SYSTEM_MODE LIMIT 1
        ].isEmpty();
    }

    public Database.QueryLocator start(Database.BatchableContext context) {
        String failed = CaseSlaEscalationService.RESULT_FAILED;
        return Database.getQueryLocator([
            SELECT Id, Case__c, Escalation_Level__c, Retry_Count__c, Notification_Result__c
            FROM Case_SLA_Escalation__c
            WHERE Notification_Result__c = :failed
            WITH SYSTEM_MODE
            ORDER BY Escalation_Date__c
        ]);
    }

    public void execute(Database.BatchableContext context, List<Case_SLA_Escalation__c> scope) {
        CaseSlaEscalationService.retryFailed(scope);
    }

    public void finish(Database.BatchableContext context) {
        // Remaining failures are retried after the next monitor run, not straight away.
        return;
    }
}
