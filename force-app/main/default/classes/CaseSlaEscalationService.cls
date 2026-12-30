/**
 * Evaluates open Cases against their SLA and escalates them (CRM-TEST-003). Used by
 * CaseSlaMonitorBatch (new escalations) and CaseSlaNotificationRetryBatch (failed notifications).
 *
 * For each Case:
 *  1. Work out status and level from the policy and business hours.
 *  2. Save status, due date and next evaluation time. Raise the level only upwards, and only to the
 *     highest level reached (levels skipped by a late run are not sent).
 *  3. At level 2 or more, set Case Status to Escalated and IsEscalated.
 *  4. Record one Case_SLA_Escalation__c row per Case, SLA start and level. Its Unique_Key__c stops
 *     repeated runs and retries from creating duplicate history or duplicate notifications.
 *  5. Send a Custom Notification and store the result (Sent, Failed, No Recipients).
 *
 * Cases with no valid SLA policy are logged and checked again 24 hours later, not on every run.
 * Runs as trusted system automation: reads and writes in system mode.
 *
 * !Tested-By: CaseSlaEscalationServiceTest
 */
public inherited sharing class CaseSlaEscalationService {

    public static final String RESULT_PENDING = 'Pending';
    public static final String RESULT_SENT = 'Sent';
    public static final String RESULT_FAILED = 'Failed';
    public static final String RESULT_PERMANENTLY_FAILED = 'Permanently Failed';
    public static final String RESULT_NO_RECIPIENTS = 'No Recipients';

    public static final String CASE_STATUS_ESCALATED = 'Escalated';
    @TestVisible private static final Integer INVALID_CONFIG_RECHECK_HOURS = 24;
    private static final Integer MAX_TEXT = 32000;

    private static final Logger LOG = Logger.forComponent('CaseSlaEscalationService');

    /** Sends one escalation notification. Throws an exception when sending fails. */
    public interface Notifier {
        void send(Case record, Integer level, Set<Id> recipients);
    }

    @TestVisible private static Notifier notifierOverride;

    /** Evaluates and escalates the given Cases. They must have been queried with caseFields(). */
    public static void evaluate(List<Case> cases) {
        Datetime now = CaseSlaCalculator.now();
        CaseSlaConfig.Settings settings = CaseSlaConfig.settings();
        for (String problem : settings.problems) {
            LOG.warn(problem, null);
        }

        List<Case> updates = new List<Case>();
        Map<Id, Case_SLA_Escalation__c> escalationByCase = new Map<Id, Case_SLA_Escalation__c>();
        Map<Id, Case> casesById = new Map<Id, Case>();

        for (Case record : cases) {
            if (record.IsClosed) {
                continue;
            }
            casesById.put(record.Id, record);
            Case change = new Case(Id = record.Id);
            CaseSlaConfig.Policy policy = CaseSlaConfig.policyFor(record.Priority);
            if (policy == null) {
                LOG.error(CaseSlaConfig.problemFor(record.Priority) + ' The Case will be checked again in '
                    + INVALID_CONFIG_RECHECK_HOURS + ' hours.', record.Id);
                change.SLA_Next_Evaluation__c = now.addHours(INVALID_CONFIG_RECHECK_HOURS);
                updates.add(change);
                continue;
            }

            Datetime start = record.SLA_Start_Date__c != null ? record.SLA_Start_Date__c : record.CreatedDate;
            CaseSlaCalculator.Evaluation evaluation = CaseSlaCalculator.evaluate(
                start, CaseSlaCalculator.businessHoursFor(record), policy, now
            );
            Integer storedLevel = record.SLA_Escalation_Level__c == null ? 0 : record.SLA_Escalation_Level__c.intValue();

            change.SLA_Start_Date__c = start;
            change.SLA_Due_Date__c = evaluation.dueDate;
            change.SLA_Status__c = evaluation.status;
            change.SLA_Next_Evaluation__c = evaluation.nextEvaluation;

            if (evaluation.level > storedLevel) {
                change.SLA_Escalation_Level__c = evaluation.level;
                change.SLA_Last_Escalation_Date__c = now;
                if (evaluation.level >= CaseSlaCalculator.LEVEL_BREACHED && record.Status != CASE_STATUS_ESCALATED) {
                    change.Status = CASE_STATUS_ESCALATED;
                    change.IsEscalated = true;
                }
                escalationByCase.put(record.Id, new Case_SLA_Escalation__c(
                    Case__c = record.Id,
                    Escalation_Level__c = evaluation.level,
                    Escalation_Date__c = now,
                    SLA_Status__c = evaluation.status,
                    Notification_Result__c = RESULT_PENDING,
                    Retry_Count__c = 0,
                    Unique_Key__c = uniqueKey(record.Id, start, evaluation.level)
                ));
            }
            updates.add(change);
        }

        Set<Id> updatedCaseIds = saveCases(updates);
        List<Case_SLA_Escalation__c> newEscalations = insertNewEscalations(escalationByCase, updatedCaseIds);
        notify(newEscalations, casesById, settings);
        Logger.flushMessages();
    }

    /** Retries notifications that failed earlier. Updates the existing history rows; never adds rows. */
    public static void retryFailed(List<Case_SLA_Escalation__c> failed) {
        CaseSlaConfig.Settings settings = CaseSlaConfig.settings();
        Set<Id> caseIds = new Set<Id>();
        for (Case_SLA_Escalation__c escalation : failed) {
            caseIds.add(escalation.Case__c);
        }
        Map<Id, Case> casesById = new Map<Id, Case>(queryCases(caseIds));

        List<Case_SLA_Escalation__c> toSend = new List<Case_SLA_Escalation__c>();
        List<Case_SLA_Escalation__c> closedOut = new List<Case_SLA_Escalation__c>();
        for (Case_SLA_Escalation__c escalation : failed) {
            Case record = casesById.get(escalation.Case__c);
            Integer retries = escalation.Retry_Count__c == null ? 0 : escalation.Retry_Count__c.intValue();
            escalation.Retry_Count__c = retries + 1;
            if (record == null || record.IsClosed) {
                escalation.Notification_Result__c = RESULT_PERMANENTLY_FAILED;
                escalation.Failure_Reason__c = 'Not retried: the Case is closed or no longer exists.';
                closedOut.add(escalation);
            } else {
                toSend.add(escalation);
            }
        }
        updateEscalations(closedOut);
        notify(toSend, casesById, settings);
        Logger.flushMessages();
    }

    /** The Case fields the service needs. */
    public static List<Case> queryCases(Set<Id> caseIds) {
        return [
            SELECT Id, CaseNumber, Subject, Priority, Status, IsClosed, OwnerId, BusinessHoursId, CreatedDate,
                   SLA_Start_Date__c, SLA_Due_Date__c, SLA_Status__c, SLA_Escalation_Level__c
            FROM Case
            WHERE Id IN :caseIds
            WITH SYSTEM_MODE
        ];
    }

    /** The history key for one escalation level of one SLA period of a Case. */
    public static String uniqueKey(Id caseId, Datetime slaStart, Integer level) {
        return String.valueOf(caseId) + '|' + slaStart.getTime() + '|' + level;
    }

    private static Set<Id> saveCases(List<Case> updates) {
        Set<Id> saved = new Set<Id>();
        List<Database.SaveResult> results = Database.update(updates, false, AccessLevel.SYSTEM_MODE);
        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                saved.add(updates[i].Id);
            } else {
                LOG.error('Could not save the Case SLA: ' + errorText(results[i].getErrors()), updates[i].Id);
            }
        }
        return saved;
    }

    private static List<Case_SLA_Escalation__c> insertNewEscalations(Map<Id, Case_SLA_Escalation__c> escalationByCase, Set<Id> savedCaseIds) {
        Set<String> keys = new Set<String>();
        for (Case_SLA_Escalation__c escalation : escalationByCase.values()) {
            keys.add(escalation.Unique_Key__c);
        }
        Set<String> existingKeys = new Set<String>();
        if (!keys.isEmpty()) {
            for (Case_SLA_Escalation__c existing : [
                SELECT Unique_Key__c FROM Case_SLA_Escalation__c WHERE Unique_Key__c IN :keys WITH SYSTEM_MODE
            ]) {
                existingKeys.add(existing.Unique_Key__c);
            }
        }

        List<Case_SLA_Escalation__c> toInsert = new List<Case_SLA_Escalation__c>();
        for (Case_SLA_Escalation__c escalation : escalationByCase.values()) {
            if (savedCaseIds.contains(escalation.Case__c) && !existingKeys.contains(escalation.Unique_Key__c)) {
                toInsert.add(escalation);
            }
        }

        List<Case_SLA_Escalation__c> inserted = new List<Case_SLA_Escalation__c>();
        List<Database.SaveResult> results = Database.insert(toInsert, false, AccessLevel.SYSTEM_MODE);
        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                inserted.add(toInsert[i]);
            } else if (!isDuplicate(results[i].getErrors())) {
                // A duplicate means another run already recorded this escalation, so it is skipped quietly.
                LOG.error('Could not record the SLA escalation: ' + errorText(results[i].getErrors()), toInsert[i].Case__c);
            }
        }
        return inserted;
    }

    private static void notify(List<Case_SLA_Escalation__c> escalations, Map<Id, Case> casesById, CaseSlaConfig.Settings settings) {
        if (escalations.isEmpty()) {
            return;
        }
        List<Case> cases = new List<Case>();
        for (Case_SLA_Escalation__c escalation : escalations) {
            cases.add(casesById.get(escalation.Case__c));
        }
        CaseSlaRecipientResolver resolver = new CaseSlaRecipientResolver(cases, settings.fallbackGroup);
        Notifier notifier = notifierOverride != null ? notifierOverride : new CustomNotificationSender(settings.notificationType);

        for (Case_SLA_Escalation__c escalation : escalations) {
            Case record = casesById.get(escalation.Case__c);
            Integer level = escalation.Escalation_Level__c.intValue();
            Set<Id> recipients = resolver.recipientsFor(record, level);
            if (recipients.isEmpty()) {
                escalation.Notification_Result__c = RESULT_NO_RECIPIENTS;
                escalation.Failure_Reason__c = 'No active recipient was found and the fallback group has no active users.';
                LOG.warn('SLA escalation level ' + level + ' has no active recipients.', record.Id);
                continue;
            }
            escalation.Recipients__c = resolver.describe(recipients).left(MAX_TEXT);
            try {
                notifier.send(record, level, recipients);
                escalation.Notification_Result__c = RESULT_SENT;
                escalation.Failure_Reason__c = null;
            } catch (Exception failure) {
                Integer retries = escalation.Retry_Count__c == null ? 0 : escalation.Retry_Count__c.intValue();
                escalation.Notification_Result__c = retries >= settings.maxRetries ? RESULT_PERMANENTLY_FAILED : RESULT_FAILED;
                escalation.Failure_Reason__c = (failure.getTypeName() + ': ' + failure.getMessage()).left(MAX_TEXT);
                LOG.error(failure, record.Id);
            }
        }
        updateEscalations(escalations);
    }

    private static void updateEscalations(List<Case_SLA_Escalation__c> escalations) {
        if (escalations.isEmpty()) {
            return;
        }
        List<Database.SaveResult> results = Database.update(escalations, false, AccessLevel.SYSTEM_MODE);
        for (Integer i = 0; i < results.size(); i++) {
            if (!results[i].isSuccess()) {
                LOG.error('Could not update the SLA escalation history: ' + errorText(results[i].getErrors()), escalations[i].Case__c);
            }
        }
    }

    private static Boolean isDuplicate(List<Database.Error> errors) {
        for (Database.Error error : errors) {
            if (error.getStatusCode() == StatusCode.DUPLICATE_VALUE) {
                return true;
            }
        }
        return false;
    }

    private static String errorText(List<Database.Error> errors) {
        List<String> messages = new List<String>();
        for (Database.Error error : errors) {
            messages.add(error.getStatusCode() + ': ' + error.getMessage());
        }
        return String.join(messages, '; ');
    }

    /** Sends a Salesforce Custom Notification that opens the Case. */
    public inherited sharing class CustomNotificationSender implements Notifier {
        private final String typeName;
        private Id typeId;

        public CustomNotificationSender(String typeName) {
            this.typeName = typeName;
        }

        public void send(Case record, Integer level, Set<Id> recipients) {
            if (typeId == null) {
                List<CustomNotificationType> types = [
                    SELECT Id FROM CustomNotificationType WHERE DeveloperName = :typeName WITH SYSTEM_MODE LIMIT 1
                ];
                if (types.isEmpty()) {
                    throw new IllegalArgumentException('Custom notification type "' + typeName + '" was not found.');
                }
                typeId = types[0].Id;
            }
            Set<String> recipientIds = new Set<String>();
            for (Id recipient : recipients) {
                recipientIds.add(recipient);
            }
            Messaging.CustomNotification notification = new Messaging.CustomNotification();
            notification.setNotificationTypeId(typeId);
            notification.setTargetId(record.Id);
            notification.setTitle('Case ' + record.CaseNumber + ': SLA escalation level ' + level);
            notification.setBody(bodyFor(record, level));
            notification.send(recipientIds);
        }

        private String bodyFor(Case record, Integer level) {
            String reason = level == CaseSlaCalculator.LEVEL_WARNING
                ? 'is close to its SLA due date'
                : (level == CaseSlaCalculator.LEVEL_BREACHED ? 'has breached its SLA' : 'has breached its SLA by more than the director threshold');
            return 'Case ' + record.CaseNumber + ' (' + record.Priority + ') ' + reason + '.';
        }
    }
}
