/**
 * Tests for CaseSlaHandler and CaseSlaCalculator: starting, recalculating and completing Case SLAs
 * when Cases are saved (CRM-TEST-003). Times are in America/Los_Angeles (GMT-8 in December).
 */
@IsTest
private class CaseSlaHandlerTest {

    // Monday 18 Dec 2028, Pacific time, written in GMT.
    private static final Datetime MON_1030 = Datetime.newInstanceGmt(2028, 12, 18, 18, 30, 0);
    private static final Datetime MON_1100 = Datetime.newInstanceGmt(2028, 12, 18, 19, 0, 0);
    private static final Datetime MON_1300 = Datetime.newInstanceGmt(2028, 12, 18, 21, 0, 0);
    private static final Datetime MON_1700 = Datetime.newInstanceGmt(2028, 12, 19, 1, 0, 0);

    @IsTest
    static void insert_criticalCase_dueInTwoBusinessHours() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);

        Test.startTest();
        Case record = CaseSlaTestData.newCase('Critical', null);
        insert as system record;
        Test.stopTest();

        Case saved = CaseSlaTestData.reload(record.Id);
        Assert.areEqual(CaseSlaTestData.MONDAY_9AM, saved.SLA_Start_Date__c, 'SLA starts when the Case is created');
        Assert.areEqual(MON_1100, saved.SLA_Due_Date__c, 'Critical: 2 business hours (AC-01)');
        Assert.areEqual(CaseSlaCalculator.STATUS_ON_TRACK, saved.SLA_Status__c, 'A new Case is On Track');
        Assert.areEqual(0, saved.SLA_Escalation_Level__c, 'A new Case is not escalated');
        Assert.areEqual(MON_1030, saved.SLA_Next_Evaluation__c, 'Next check is when the 30 minute warning window opens');
    }

    @IsTest
    static void insert_highCase_dueInFourBusinessHours() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);

        Case record = CaseSlaTestData.newCase('High', null);
        insert as system record;

        Assert.areEqual(MON_1300, CaseSlaTestData.reload(record.Id).SLA_Due_Date__c, 'High: 4 business hours (AC-02)');
    }

    @IsTest
    static void insert_beforeWeekendAndHoliday_skipsNonBusinessTime() {
        CaseSlaTestData.useStandardPolicies();
        // Friday 22 Dec 2028 16:00. One business hour is left on Friday; Saturday and Sunday are not
        // business days and Monday 25 Dec is the Christmas Day holiday.
        CaseSlaTestData.setNow(Datetime.newInstanceGmt(2028, 12, 23, 0, 0, 0));

        Case record = CaseSlaTestData.newCase('Critical', null);
        insert as system record;

        Datetime tuesday10am = Datetime.newInstanceGmt(2028, 12, 26, 18, 0, 0);
        Assert.areEqual(tuesday10am, CaseSlaTestData.reload(record.Id).SLA_Due_Date__c,
            'The weekend and the holiday are skipped (AC-11)');
    }

    @IsTest
    static void insert_alreadyClosed_isCompleted() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);
        Case record = CaseSlaTestData.newCase('High', null);
        record.Status = 'Closed';

        insert as system record;

        Case saved = CaseSlaTestData.reload(record.Id);
        Assert.areEqual(CaseSlaCalculator.STATUS_COMPLETED, saved.SLA_Status__c, 'A Case created closed is Completed');
        Assert.isNull(saved.SLA_Next_Evaluation__c, 'A closed Case is not monitored');
    }

    @IsTest
    static void insert_noPolicyForPriority_savesCaseAndLogsProblem() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);

        Case record = CaseSlaTestData.newCase('Low', null);
        insert as system record;

        Case saved = CaseSlaTestData.reload(record.Id);
        Assert.isNull(saved.SLA_Due_Date__c, 'No due date without a policy');
        Assert.isNull(saved.SLA_Status__c, 'No SLA status without a policy');
        Assert.areEqual(CaseSlaTestData.MONDAY_9AM, saved.SLA_Next_Evaluation__c, 'The monitor is asked to look at it');
        Assert.areEqual(1, [SELECT COUNT() FROM ADP_Log__c WHERE Component__c = 'CaseSlaHandler' WITH SYSTEM_MODE],
            'The configuration problem is logged (AC-13)');
    }

    @IsTest
    static void update_priorityChanged_recalculatesFromOriginalStart() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);
        Case record = CaseSlaTestData.newCase('Medium', null);
        insert as system record;
        Assert.areEqual(MON_1700, CaseSlaTestData.reload(record.Id).SLA_Due_Date__c, 'Medium: 8 business hours');

        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM.addHours(1));
        Test.startTest();
        update new Case(Id = record.Id, Priority = 'Critical');
        Test.stopTest();

        Case saved = CaseSlaTestData.reload(record.Id);
        Assert.areEqual(CaseSlaTestData.MONDAY_9AM, saved.SLA_Start_Date__c, 'The original SLA start is kept');
        Assert.areEqual(MON_1100, saved.SLA_Due_Date__c, 'Due date recalculated from the original start (AC-07)');
        Assert.areEqual(CaseSlaCalculator.STATUS_ON_TRACK, saved.SLA_Status__c, 'Still before the warning window');
        Assert.areEqual(MON_1030, saved.SLA_Next_Evaluation__c, 'Next check moves to the new warning window');
    }

    @IsTest
    static void update_priorityChangedIntoWarning_asksMonitorToEscalateNow() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);
        Case record = CaseSlaTestData.newCase('Medium', null);
        insert as system record;

        Datetime later = CaseSlaTestData.MONDAY_9AM.addMinutes(100);
        CaseSlaTestData.setNow(later);
        update new Case(Id = record.Id, Priority = 'Critical');

        Case saved = CaseSlaTestData.reload(record.Id);
        Assert.areEqual(CaseSlaCalculator.STATUS_WARNING, saved.SLA_Status__c, 'Now inside the Critical warning window');
        Assert.areEqual(0, saved.SLA_Escalation_Level__c, 'The handler leaves escalation to the monitor');
        Assert.areEqual(later, saved.SLA_Next_Evaluation__c, 'The monitor picks it up on its next run');
    }

    @IsTest
    static void update_unrelatedField_leavesSlaAlone() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);
        Case record = CaseSlaTestData.newCase('High', null);
        insert as system record;

        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM.addHours(2));
        update new Case(Id = record.Id, Subject = 'New subject', Status = 'Working');

        Case saved = CaseSlaTestData.reload(record.Id);
        Assert.areEqual(CaseSlaTestData.MONDAY_9AM, saved.SLA_Start_Date__c, 'Start is unchanged');
        Assert.areEqual(MON_1300, saved.SLA_Due_Date__c, 'Due date is unchanged');
    }

    @IsTest
    static void update_closedThenReopened_completesThenStartsNewSla() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);
        Case record = CaseSlaTestData.newCase('Critical', null);
        insert as system record;

        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM.addMinutes(30));
        update new Case(Id = record.Id, Status = 'Closed');
        Case closed = CaseSlaTestData.reload(record.Id);
        Assert.areEqual(CaseSlaCalculator.STATUS_COMPLETED, closed.SLA_Status__c, 'Closing completes the SLA (AC-06)');
        Assert.isNull(closed.SLA_Next_Evaluation__c, 'Closing stops monitoring (AC-06)');
        Assert.areEqual(MON_1100, closed.SLA_Due_Date__c, 'SLA data is kept when the Case closes');

        Datetime tuesday9am = Datetime.newInstanceGmt(2028, 12, 19, 17, 0, 0);
        CaseSlaTestData.setNow(tuesday9am);
        update new Case(Id = record.Id, Status = 'Working');

        Case reopened = CaseSlaTestData.reload(record.Id);
        Assert.areEqual(tuesday9am, reopened.SLA_Start_Date__c, 'Reopening starts a new SLA (AC-14)');
        Assert.areEqual(tuesday9am.addHours(2), reopened.SLA_Due_Date__c, 'New due date from the reopen time');
        Assert.areEqual(CaseSlaCalculator.STATUS_ON_TRACK, reopened.SLA_Status__c, 'The new SLA is On Track');
        Assert.areEqual(0, reopened.SLA_Escalation_Level__c, 'The new SLA starts at level 0');
    }

    @IsTest
    static void insertAndUpdate_200Cases_allCalculated() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);
        List<String> priorities = new List<String>{ 'Critical', 'High', 'Medium' };
        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < 200; i++) {
            cases.add(CaseSlaTestData.newCase(priorities[Math.mod(i, 3)], null));
        }

        Test.startTest();
        insert as system cases;
        List<Case> changes = new List<Case>();
        for (Case record : cases) {
            changes.add(new Case(Id = record.Id, Priority = 'Critical'));
        }
        update changes;
        Test.stopTest();

        Map<Id, Case> saved = CaseSlaTestData.reload(new Map<Id, Case>(cases).keySet());
        Assert.areEqual(200, saved.size(), 'All Cases saved (AC-09)');
        for (Case record : saved.values()) {
            Assert.areEqual(MON_1100, record.SLA_Due_Date__c, 'Every Case recalculated to Critical');
        }
    }

    @IsTest
    static void insert_supportUserWithShippedPolicies_calculatesSla() {
        User agent = CaseSlaTestData.user('slaagent', null, true);
        insert as system agent;
        CaseSlaTestData.grantSupportAccess(agent.Id);
        CaseSlaTestData.setNow(CaseSlaTestData.MONDAY_9AM);

        // Agents cannot set BusinessHoursId (hidden by field-level security), so the default 24x7 hours apply.
        Case record = new Case(Subject = 'Agent case', Priority = 'Critical', Status = 'New');
        System.runAs(agent) {
            insert record;
        }

        Assert.areEqual(MON_1100, CaseSlaTestData.reload(record.Id).SLA_Due_Date__c,
            'The shipped Critical policy applies for a support user');
    }
}
