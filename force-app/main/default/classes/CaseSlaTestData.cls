/**
 * Shared test data for the Case SLA tests (CRM-TEST-003).
 */
@IsTest
public class CaseSlaTestData {

    public static final String SUPPORT_HOURS_NAME = 'Support Business Hours';
    public static final String FALLBACK_GROUP = 'SLA_Escalation_Fallback';

    /** Monday 18 Dec 2028 09:00 America/Los_Angeles, the start of a support business day. */
    private static Id cachedSupportHoursId;

    public static final Datetime MONDAY_9AM = Datetime.newInstanceGmt(2028, 12, 18, 17, 0, 0);

    /** Uses the shipped Critical, High and Medium values. Low is left out so tests can check a missing policy. */
    public static void useStandardPolicies() {
        CaseSlaConfig.testPolicies = new List<SLA_Policy__mdt>{
            policy('Critical', 120, 30, 120),
            policy('High', 240, 60, 120),
            policy('Medium', 480, 120, 120)
        };
        CaseSlaConfig.testSetting = setting(15, 200, 3, FALLBACK_GROUP);
        CaseSlaConfig.reset();
    }

    public static SLA_Policy__mdt policy(String priority, Integer resolution, Integer warning, Integer director) {
        return new SLA_Policy__mdt(
            DeveloperName = priority, MasterLabel = priority, Priority__c = priority, Active__c = true,
            Resolution_Minutes__c = resolution, Warning_Minutes__c = warning, Director_Escalation_Minutes__c = director
        );
    }

    public static SLA_Monitor_Setting__mdt setting(Integer frequency, Integer batchSize, Integer retries, String fallbackGroup) {
        return new SLA_Monitor_Setting__mdt(
            DeveloperName = 'Default', MasterLabel = 'Default', Frequency_Minutes__c = frequency, Batch_Size__c = batchSize,
            Max_Notification_Retries__c = retries, Fallback_Group__c = fallbackGroup, Notification_Type__c = 'Case_SLA_Escalation'
        );
    }

    /** The Mon-Fri 09:00-17:00 PT business hours with the Christmas Day holiday. */
    public static Id supportHoursId() {
        if (cachedSupportHoursId == null) {
            cachedSupportHoursId = [SELECT Id FROM BusinessHours WHERE Name = :SUPPORT_HOURS_NAME WITH SYSTEM_MODE LIMIT 1].Id;
        }
        return cachedSupportHoursId;
    }

    /** Sets the clock used by the SLA classes. */
    public static void setNow(Datetime value) {
        CaseSlaCalculator.nowOverride = value;
    }

    public static Case newCase(String priority, Id ownerId) {
        Case record = new Case(Subject = 'SLA test', Priority = priority, Status = 'New', BusinessHoursId = supportHoursId());
        if (ownerId != null) {
            record.OwnerId = ownerId;
        }
        return record;
    }

    /** Re-reads Cases with their SLA fields. */
    public static Map<Id, Case> reload(Set<Id> caseIds) {
        return new Map<Id, Case>([
            SELECT Id, Status, IsEscalated, Priority, SLA_Start_Date__c, SLA_Due_Date__c, SLA_Status__c,
                   SLA_Escalation_Level__c, SLA_Last_Escalation_Date__c, SLA_Next_Evaluation__c
            FROM Case WHERE Id IN :caseIds WITH SYSTEM_MODE
        ]);
    }

    public static Case reload(Id caseId) {
        return reload(new Set<Id>{ caseId }).get(caseId);
    }

    public static List<Case_SLA_Escalation__c> history(Id caseId) {
        return [
            SELECT Id, Case__c, Escalation_Level__c, SLA_Status__c, Notification_Result__c, Recipients__c, Retry_Count__c,
                   Failure_Reason__c, Unique_Key__c
            FROM Case_SLA_Escalation__c WHERE Case__c = :caseId WITH SYSTEM_MODE ORDER BY Escalation_Level__c
        ];
    }

    /** Creates an internal user without saving it. */
    public static User user(String alias, Id managerId, Boolean isActive) {
        Id profileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' WITH SYSTEM_MODE LIMIT 1].Id;
        String unique = alias + System.currentTimeMillis() + Crypto.getRandomInteger();
        return new User(
            Alias = alias, LastName = alias, Email = alias + '@example.com',
            Username = unique.replace('-', '') + '@caseslatest.example.com',
            ProfileId = profileId, ManagerId = managerId, IsActive = isActive,
            TimeZoneSidKey = 'America/Los_Angeles', LocaleSidKey = 'en_US', LanguageLocaleKey = 'en_US', EmailEncodingKey = 'UTF-8'
        );
    }

    /** Gives a user the permission sets a support agent needs to work Cases. */
    public static void grantSupportAccess(Id userId) {
        List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
        for (PermissionSet permissionSet : [
            SELECT Id FROM PermissionSet WHERE Name IN ('Trigger_Framework_Access', 'Case_SLA_Viewer') WITH SYSTEM_MODE
        ]) {
            assignments.add(new PermissionSetAssignment(AssigneeId = userId, PermissionSetId = permissionSet.Id));
        }
        insert as system assignments;
    }

    /** Records sent notifications, or fails while failuresLeft is above 0. */
    public class StubNotifier implements CaseSlaEscalationService.Notifier {
        public Integer failuresLeft = 0;
        public List<Set<Id>> sent = new List<Set<Id>>();
        public List<Integer> levels = new List<Integer>();

        public void send(Case record, Integer level, Set<Id> recipients) {
            if (failuresLeft > 0) {
                failuresLeft--;
                throw new CalloutException('Temporary notification failure');
            }
            sent.add(recipients);
            levels.add(level);
        }
    }

    public static StubNotifier stubNotifier() {
        StubNotifier stub = new StubNotifier();
        CaseSlaEscalationService.notifierOverride = stub;
        return stub;
    }
}
