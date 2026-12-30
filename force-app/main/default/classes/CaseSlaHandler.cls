/**
 * Starts, recalculates and completes Case SLAs when Cases are saved (CRM-TEST-003).
 *
 *  - Created:            a new SLA starts now; due date and status come from the policy for the priority.
 *  - Priority changed:   the due date is recalculated from the ORIGINAL SLA start; status is refreshed.
 *                        The escalation level never goes down; a higher level is left for the monitor.
 *  - Closed:             SLA Status becomes Completed and monitoring stops. Nothing else is cleared.
 *  - Reopened:           a NEW SLA starts at the reopen time at level 0. Earlier history is kept.
 *  - No valid policy:    the Case still saves, SLA due date and status stay blank, the problem is logged
 *                        and the monitor is asked to look again (it logs it durably and retries later).
 *
 * Runs before save, so it only changes the Cases in memory. It is registered in Trigger_Setting__mdt
 * (record Case_SLA).
 *
 * !Tested-By: CaseSlaHandlerTest
 */
public with sharing class CaseSlaHandler implements Triggers.BeforeInsert, Triggers.BeforeUpdate {

    private static final Logger LOG = Logger.forComponent('CaseSlaHandler');

    /** Runs before new Cases are saved. */
    public void beforeInsert(Triggers.Context context) {
        Datetime now = CaseSlaCalculator.now();
        for (SObject record : context.NewList) {
            Case newCase = (Case) record;
            startNewSla(newCase, now);
            if (CaseSlaCalculator.isClosedStatus(newCase.Status)) {
                complete(newCase);
            }
        }
        Logger.flushMessages();
    }

    /** Runs before changed Cases are saved. Only closing, reopening and priority changes matter. */
    public void beforeUpdate(Triggers.Context context) {
        Datetime now = CaseSlaCalculator.now();
        Map<Id, SObject> oldById = context.OldMap;
        for (SObject record : context.NewList) {
            Case changed = (Case) record;
            Case previous = (Case) oldById.get(changed.Id);
            Boolean wasClosed = CaseSlaCalculator.isClosedStatus(previous.Status);
            Boolean isClosed = CaseSlaCalculator.isClosedStatus(changed.Status);

            if (isClosed && !wasClosed) {
                complete(changed);
            } else if (!isClosed && wasClosed) {
                startNewSla(changed, now);
            } else if (!isClosed && changed.Priority != previous.Priority) {
                recalculate(changed, now);
            }
        }
        Logger.flushMessages();
    }

    private static void startNewSla(Case record, Datetime now) {
        record.SLA_Start_Date__c = now;
        record.SLA_Escalation_Level__c = CaseSlaCalculator.LEVEL_NONE;
        apply(record, now);
    }

    private static void recalculate(Case record, Datetime now) {
        // Cases created before SLA tracking existed use their creation time as the original start.
        if (record.SLA_Start_Date__c == null) {
            record.SLA_Start_Date__c = record.CreatedDate != null ? record.CreatedDate : now;
        }
        if (record.SLA_Escalation_Level__c == null) {
            record.SLA_Escalation_Level__c = CaseSlaCalculator.LEVEL_NONE;
        }
        apply(record, now);
    }

    private static void complete(Case record) {
        record.SLA_Status__c = CaseSlaCalculator.STATUS_COMPLETED;
        record.SLA_Next_Evaluation__c = null;
    }

    private static void apply(Case record, Datetime now) {
        CaseSlaConfig.Policy policy = CaseSlaConfig.policyFor(record.Priority);
        if (policy == null) {
            record.SLA_Due_Date__c = null;
            record.SLA_Status__c = null;
            record.SLA_Next_Evaluation__c = now;
            LOG.error(CaseSlaConfig.problemFor(record.Priority) + ' The Case SLA is not tracked until this is fixed.', record.Id);
            return;
        }
        CaseSlaCalculator.Evaluation evaluation = CaseSlaCalculator.evaluate(
            record.SLA_Start_Date__c, CaseSlaCalculator.businessHoursFor(record), policy, now
        );
        record.SLA_Due_Date__c = evaluation.dueDate;
        record.SLA_Status__c = evaluation.status;
        Boolean escalationPending = evaluation.level > record.SLA_Escalation_Level__c.intValue();
        record.SLA_Next_Evaluation__c = escalationPending ? now : evaluation.nextEvaluation;
    }
}
