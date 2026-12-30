/**
 * Tests for the scheduled Case SLA monitor: CaseSlaEscalationService, CaseSlaRecipientResolver,
 * CaseSlaMonitorBatch and CaseSlaNotificationRetryBatch (CRM-TEST-003).
 *
 * Critical Case created Monday 09:00 PT: warning window 10:30, due 11:00, director threshold 13:00.
 */
@IsTest
private class CaseSlaEscalationServiceTest {

    private static final Datetime IN_WARNING = CaseSlaTestData.MONDAY_9AM.addMinutes(95);
    private static final Datetime BREACHED = CaseSlaTestData.MONDAY_9AM.addMinutes(125);
    private static final Datetime PAST_DIRECTOR = CaseSlaTestData.MONDAY_9AM.addMinutes(245);

    @TestSetup
    static void createUsers() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            User director = CaseSlaTestData.user('sladir', null, true);
            insert as system director;
            User manager = CaseSlaTestData.user('slamgr', director.Id, true);
            insert as system manager;
            User agent = CaseSlaTestData.user('slaagt', manager.Id, true);
            insert as system agent;
            User exManager = CaseSlaTestData.user('slaold', null, false);
            insert as system exManager;
            User orphan = CaseSlaTestData.user('slaorp', exManager.Id, true);
            insert as system orphan;
            User standby = CaseSlaTestData.user('slastb', null, true);
            insert as system standby;
        }
    }

    private static User userByAlias(String alias) {
        return [SELECT Id FROM User WHERE Alias = :alias WITH SYSTEM_MODE LIMIT 1];
    }

    private static Case createCase(String priority, Id ownerId) {
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);
        Case record = CaseSlaTestData.newCase(priority, ownerId);
        insert as system record;
        return record;
    }

    private static void runMonitor(Datetime atTime, Set<Id> caseIds) {
        CaseSlaTestData.setNow(atTime);
        CaseSlaEscalationService.evaluate(CaseSlaEscalationService.queryCases(caseIds));
    }

    @IsTest
    static void evaluate_warningWindow_notifiesOwner() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        Id agentId = userByAlias('slaagt').Id;
        Case record = createCase('Critical', agentId);

        runMonitor(IN_WARNING, new Set<Id>{ record.Id });

        Case saved = CaseSlaTestData.reload(record.Id);
        Assert.areEqual(CaseSlaCalculator.STATUS_WARNING, saved.SLA_Status__c, 'Status changes to Warning (AC-03)');
        Assert.areEqual(1, saved.SLA_Escalation_Level__c, 'Level 1 escalation');
        Assert.areEqual(IN_WARNING, saved.SLA_Last_Escalation_Date__c, 'Escalation date recorded');
        Assert.areEqual(saved.SLA_Due_Date__c, saved.SLA_Next_Evaluation__c, 'Next check is at the due date');
        List<Case_SLA_Escalation__c> history = CaseSlaTestData.history(record.Id);
        Assert.areEqual(1, history.size(), 'One history row');
        Assert.areEqual(CaseSlaEscalationService.RESULT_SENT, history[0].Notification_Result__c, 'Notification sent');
        Assert.areEqual(new Set<Id>{ agentId }, stub.sent[0], 'Level 1 notifies the Case owner');
    }

    @IsTest
    static void evaluate_breached_escalatesCaseAndNotifiesOwnerAndManager() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        Id agentId = userByAlias('slaagt').Id;
        Id managerId = userByAlias('slamgr').Id;
        Case record = createCase('Critical', agentId);

        runMonitor(BREACHED, new Set<Id>{ record.Id });

        Case saved = CaseSlaTestData.reload(record.Id);
        Assert.areEqual(CaseSlaCalculator.STATUS_BREACHED, saved.SLA_Status__c, 'Status changes to Breached (AC-04)');
        Assert.areEqual(2, saved.SLA_Escalation_Level__c, 'Level 2 escalation');
        Assert.areEqual('Escalated', saved.Status, 'Case Status set to Escalated at level 2');
        Assert.isTrue(saved.IsEscalated, 'Case flagged as escalated');
        Assert.areEqual(1, CaseSlaTestData.history(record.Id).size(), 'Only the highest level reached is sent');
        Assert.areEqual(new Set<Id>{ agentId, managerId }, stub.sent[0], 'Level 2 notifies the owner and the manager');
    }

    @IsTest
    static void evaluate_pastDirectorThreshold_notifiesDirectorAndStopsMonitoring() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        Case record = createCase('Critical', userByAlias('slaagt').Id);

        runMonitor(IN_WARNING, new Set<Id>{ record.Id });
        runMonitor(CaseSlaTestData.MONDAY_9AM.addMinutes(235), new Set<Id>{ record.Id });
        Assert.areEqual(2, CaseSlaTestData.reload(record.Id).SLA_Escalation_Level__c, 'Not yet 2 business hours past due');
        runMonitor(PAST_DIRECTOR, new Set<Id>{ record.Id });

        Case saved = CaseSlaTestData.reload(record.Id);
        Assert.areEqual(3, saved.SLA_Escalation_Level__c, 'Level 3 once more than 2 business hours past due (AC-05)');
        Assert.isNull(saved.SLA_Next_Evaluation__c, 'Nothing more to check');
        Assert.areEqual(3, CaseSlaTestData.history(record.Id).size(), 'One history row per level');
        Assert.areEqual(new Set<Id>{ userByAlias('sladir').Id }, stub.sent[2], 'Level 3 notifies the director');
    }

    @IsTest
    static void evaluate_runRepeatedly_noDuplicateEscalations() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        Case record = createCase('Critical', userByAlias('slaagt').Id);

        runMonitor(BREACHED, new Set<Id>{ record.Id });
        runMonitor(BREACHED.addMinutes(15), new Set<Id>{ record.Id });
        runMonitor(BREACHED.addMinutes(30), new Set<Id>{ record.Id });

        Assert.areEqual(1, CaseSlaTestData.history(record.Id).size(), 'No duplicate history (AC-08)');
        Assert.areEqual(1, stub.sent.size(), 'No duplicate notifications (AC-08)');
    }

    @IsTest
    static void evaluate_existingHistoryRow_isNotDuplicated() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        Case record = createCase('Critical', userByAlias('slaagt').Id);
        Case saved = CaseSlaTestData.reload(record.Id);
        insert as system new Case_SLA_Escalation__c(
            Case__c = record.Id, Escalation_Level__c = 1, Notification_Result__c = 'Sent',
            Unique_Key__c = CaseSlaEscalationService.uniqueKey(record.Id, saved.SLA_Start_Date__c, 1)
        );

        runMonitor(IN_WARNING, new Set<Id>{ record.Id });

        Assert.areEqual(1, CaseSlaTestData.history(record.Id).size(), 'An escalation already recorded is not added again');
        Assert.areEqual(0, stub.sent.size(), 'and not sent again');
        Assert.areEqual(1, CaseSlaTestData.reload(record.Id).SLA_Escalation_Level__c, 'The Case level is still brought up to date');
    }

    @IsTest
    static void retry_temporaryFailure_updatesSameHistoryRow() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        stub.failuresLeft = 1;
        Case record = createCase('Critical', userByAlias('slaagt').Id);
        runMonitor(IN_WARNING, new Set<Id>{ record.Id });
        Case_SLA_Escalation__c failed = CaseSlaTestData.history(record.Id)[0];
        Assert.areEqual(CaseSlaEscalationService.RESULT_FAILED, failed.Notification_Result__c, 'First attempt failed');
        Assert.isTrue(failed.Failure_Reason__c.contains('Temporary notification failure'), 'Failure reason recorded');
        Assert.isTrue(CaseSlaNotificationRetryBatch.hasWork(), 'There is a failed notification to retry');

        Test.startTest();
        Database.executeBatch(new CaseSlaNotificationRetryBatch());
        Test.stopTest();

        List<Case_SLA_Escalation__c> history = CaseSlaTestData.history(record.Id);
        Assert.areEqual(1, history.size(), 'The retry does not add history (AC-12)');
        Assert.areEqual(CaseSlaEscalationService.RESULT_SENT, history[0].Notification_Result__c, 'Retry succeeded');
        Assert.areEqual(1, history[0].Retry_Count__c, 'One retry counted');
        Assert.isNull(history[0].Failure_Reason__c, 'Failure reason cleared after success');
    }

    @IsTest
    static void retry_keepsFailing_stopsAfterMaxRetries() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaConfig.testSetting = CaseSlaTestData.setting(15, 200, 1, CaseSlaTestData.FALLBACK_GROUP);
        CaseSlaConfig.reset();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        stub.failuresLeft = 5;
        Case record = createCase('Critical', userByAlias('slaagt').Id);
        runMonitor(IN_WARNING, new Set<Id>{ record.Id });

        CaseSlaEscalationService.retryFailed(CaseSlaTestData.history(record.Id));

        Case_SLA_Escalation__c row = CaseSlaTestData.history(record.Id)[0];
        Assert.areEqual(CaseSlaEscalationService.RESULT_PERMANENTLY_FAILED, row.Notification_Result__c, 'Stops after the maximum retries');
        Assert.isFalse(CaseSlaNotificationRetryBatch.hasWork(), 'Permanently failed rows are not retried again');
    }

    @IsTest
    static void retry_caseClosed_marksPermanentlyFailed() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        stub.failuresLeft = 1;
        Case record = createCase('Critical', userByAlias('slaagt').Id);
        runMonitor(IN_WARNING, new Set<Id>{ record.Id });
        update new Case(Id = record.Id, Status = 'Closed');

        CaseSlaEscalationService.retryFailed(CaseSlaTestData.history(record.Id));

        Case_SLA_Escalation__c row = CaseSlaTestData.history(record.Id)[0];
        Assert.areEqual(CaseSlaEscalationService.RESULT_PERMANENTLY_FAILED, row.Notification_Result__c, 'Closed Cases are not retried');
        Assert.areEqual(0, stub.sent.size(), 'Nothing sent for a closed Case');
    }

    @IsTest
    static void evaluate_managerInactive_usesFallbackGroup() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        Id standbyId = userByAlias('slastb').Id;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Group fallback = [SELECT Id FROM Group WHERE DeveloperName = :CaseSlaTestData.FALLBACK_GROUP WITH SYSTEM_MODE];
            insert as system new GroupMember(GroupId = fallback.Id, UserOrGroupId = standbyId);
        }
        // The owner's manager is inactive, so there is no director either.
        Case record = createCase('Critical', userByAlias('slaorp').Id);

        runMonitor(PAST_DIRECTOR, new Set<Id>{ record.Id });

        Case_SLA_Escalation__c row = CaseSlaTestData.history(record.Id)[0];
        Assert.areEqual(new Set<Id>{ standbyId }, stub.sent[0], 'The fallback group is notified');
        Assert.isTrue(row.Recipients__c.contains(standbyId), 'Recipients recorded in history');
    }

    @IsTest
    static void evaluate_noActiveRecipients_recordsNoRecipients() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaConfig.testSetting = CaseSlaTestData.setting(15, 200, 3, null);
        CaseSlaConfig.reset();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        Case record = createCase('Critical', userByAlias('slaorp').Id);

        runMonitor(PAST_DIRECTOR, new Set<Id>{ record.Id });

        Assert.areEqual(CaseSlaEscalationService.RESULT_NO_RECIPIENTS, CaseSlaTestData.history(record.Id)[0].Notification_Result__c,
            'No Recipients is recorded');
        Assert.areEqual(0, stub.sent.size(), 'Nothing sent');
    }

    @IsTest
    static void evaluate_queueOwner_notifiesActiveQueueMembers() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        Id agentId = userByAlias('slaagt').Id;
        Group queue = new Group(Name = 'SLA Test Queue', Type = 'Queue');
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert as system queue;
            insert as system new QueueSobject(QueueId = queue.Id, SobjectType = 'Case');
            insert as system new List<GroupMember>{
                new GroupMember(GroupId = queue.Id, UserOrGroupId = agentId),
                new GroupMember(GroupId = queue.Id, UserOrGroupId = userByAlias('slaold').Id)
            };
        }
        Case record = createCase('Critical', queue.Id);

        runMonitor(IN_WARNING, new Set<Id>{ record.Id });

        Assert.areEqual(new Set<Id>{ agentId }, stub.sent[0], 'Active queue members are notified; inactive ones are skipped');
    }

    @IsTest
    static void evaluate_noPolicy_logsAndChecksAgainLater() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.stubNotifier();
        Case record = createCase('Low', userByAlias('slaagt').Id);

        runMonitor(IN_WARNING, new Set<Id>{ record.Id });

        Assert.areEqual(IN_WARNING.addHours(CaseSlaEscalationService.INVALID_CONFIG_RECHECK_HOURS),
            CaseSlaTestData.reload(record.Id).SLA_Next_Evaluation__c, 'Checked again later, not on every run (AC-13)');
        Assert.areEqual(1, [SELECT COUNT() FROM ADP_Log__c WHERE Component__c = 'CaseSlaEscalationService' WITH SYSTEM_MODE],
            'The problem is recorded (AC-13)');
        Assert.areEqual(0, CaseSlaTestData.history(record.Id).size(), 'No escalation without a policy');
    }

    @IsTest
    static void reopen_afterEscalation_keepsHistoryAndResetsLevel() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.stubNotifier();
        Case record = createCase('Critical', userByAlias('slaagt').Id);
        runMonitor(IN_WARNING, new Set<Id>{ record.Id });

        update new Case(Id = record.Id, Status = 'Closed');
        CaseSlaTestData.setNow(BREACHED);
        update new Case(Id = record.Id, Status = 'Working');

        Assert.areEqual(1, CaseSlaTestData.history(record.Id).size(), 'Earlier escalation history is kept');
        Assert.areEqual(0, CaseSlaTestData.reload(record.Id).SLA_Escalation_Level__c, 'The new SLA starts at level 0 (AC-14)');
    }

    @IsTest
    static void monitorBatch_200DueCases_escalatesEachOnce() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.StubNotifier stub = CaseSlaTestData.stubNotifier();
        Id agentId = userByAlias('slaagt').Id;
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);
        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < 200; i++) {
            cases.add(CaseSlaTestData.newCase('Critical', agentId));
        }
        Case closed = CaseSlaTestData.newCase('Critical', agentId);
        closed.Status = 'Closed';
        insert as system cases;
        insert as system closed;
        CaseSlaTestData.setNow(IN_WARNING);

        Test.startTest();
        Database.executeBatch(new CaseSlaMonitorBatch(), 200);
        Test.stopTest();

        Assert.areEqual(200, [SELECT COUNT() FROM Case_SLA_Escalation__c WITH SYSTEM_MODE], 'Each open Case escalated once (AC-09)');
        Assert.areEqual(200, stub.sent.size(), 'One notification per Case');
        Assert.areEqual(0, CaseSlaTestData.history(closed.Id).size(), 'Closed Cases are not monitored (AC-06)');
    }

    @IsTest
    static void evaluate_customNotificationSender_sendsNotification() {
        CaseSlaTestData.useStandardPolicies();
        Case record = createCase('Critical', userByAlias('slaagt').Id);

        runMonitor(IN_WARNING, new Set<Id>{ record.Id });

        Assert.areEqual(CaseSlaEscalationService.RESULT_SENT, CaseSlaTestData.history(record.Id)[0].Notification_Result__c,
            'The Custom Notification is sent');
    }

    @IsTest
    static void customNotificationSender_unknownType_fails() {
        Case record = new Case(Subject = 'x', Priority = 'High');
        CaseSlaEscalationService.CustomNotificationSender sender = new CaseSlaEscalationService.CustomNotificationSender('Not_A_Type');
        try {
            sender.send(record, 1, new Set<Id>{ UserInfo.getUserId() });
            Assert.fail('An unknown notification type must fail');
        } catch (IllegalArgumentException expected) {
            Assert.isTrue(expected.getMessage().contains('Not_A_Type'), 'The error names the missing type');
        }
    }
}
