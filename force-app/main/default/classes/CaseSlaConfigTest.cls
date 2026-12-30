/**
 * Tests for CaseSlaConfig: invalid SLA policies and monitor settings are handled safely (CRM-TEST-003, AC-13).
 */
@IsTest
private class CaseSlaConfigTest {

    @IsTest
    static void policyFor_validPolicy_isReturned() {
        CaseSlaTestData.useStandardPolicies();

        CaseSlaConfig.Policy policy = CaseSlaConfig.policyFor('High');

        Assert.areEqual(240, policy.resolutionMinutes, 'Resolution minutes');
        Assert.areEqual(60, policy.warningMinutes, 'Warning minutes');
        Assert.areEqual(120, policy.directorMinutes, 'Director minutes');
        Assert.isNull(CaseSlaConfig.problemFor('High'), 'A valid policy has no problem');
    }

    @IsTest
    static void policyFor_invalidPolicies_areIgnoredWithReason() {
        SLA_Policy__mdt inactive = CaseSlaTestData.policy('Medium', 480, 120, 120);
        inactive.Active__c = false;
        CaseSlaConfig.testPolicies = new List<SLA_Policy__mdt>{
            CaseSlaTestData.policy('Critical', 0, 0, 120),
            CaseSlaTestData.policy('High', 240, 240, 120),
            CaseSlaTestData.policy('Low', 1440, 240, 0),
            CaseSlaTestData.policy('Urgent', 60, 10, 60),
            CaseSlaTestData.policy('Urgent', 90, 10, 60),
            CaseSlaTestData.policy('Urgent', 120, 10, 60),
            inactive
        };
        CaseSlaConfig.reset();

        Assert.isNull(CaseSlaConfig.policyFor('Critical'), 'Resolution of 0 is rejected');
        Assert.isTrue(CaseSlaConfig.problemFor('Critical').contains('Resolution Minutes'), 'Reason given');
        Assert.isNull(CaseSlaConfig.policyFor('High'), 'Warning not less than resolution is rejected');
        Assert.isTrue(CaseSlaConfig.problemFor('High').contains('Warning Minutes'), 'Reason given');
        Assert.isNull(CaseSlaConfig.policyFor('Low'), 'Director of 0 is rejected');
        Assert.isTrue(CaseSlaConfig.problemFor('Low').contains('Director'), 'Reason given');
        Assert.isNull(CaseSlaConfig.policyFor('Urgent'), 'Duplicate priorities are rejected');
        Assert.isTrue(CaseSlaConfig.problemFor('Urgent').contains('More than one'), 'Reason given');
        Assert.isNull(CaseSlaConfig.policyFor('Medium'), 'Inactive policies are ignored');
        Assert.isTrue(CaseSlaConfig.problemFor('Medium').contains('no active SLA policy'), 'Reason given');
        Assert.isTrue(CaseSlaConfig.problemFor(null).contains('no Priority'), 'Blank priority is explained');
    }

    @IsTest
    static void settings_invalidValues_fallBackToDefaults() {
        SLA_Monitor_Setting__mdt invalid = CaseSlaTestData.setting(7, 500, -1, ' ');
        invalid.Notification_Type__c = null;
        CaseSlaConfig.testSetting = invalid;
        CaseSlaConfig.reset();

        CaseSlaConfig.Settings settings = CaseSlaConfig.settings();

        Assert.areEqual(15, settings.frequencyMinutes, 'Frequency must divide 60');
        Assert.areEqual(50, settings.batchSize, 'Batch size must be 1-200');
        Assert.areEqual(3, settings.maxRetries, 'Retries must be 0-10');
        Assert.areEqual('Case_SLA_Escalation', settings.notificationType, 'Notification type default');
        Assert.isNull(settings.fallbackGroup, 'A blank fallback group means none');
        Assert.areEqual(4, settings.problems.size(), 'Every problem is reported');
    }

    @IsTest
    static void shippedConfiguration_isValid() {
        CaseSlaConfig.reset();

        for (String priority : new List<String>{ 'Critical', 'High', 'Medium', 'Low' }) {
            Assert.isNotNull(CaseSlaConfig.policyFor(priority), 'Shipped policy for ' + priority + ' is valid');
        }
        CaseSlaConfig.Settings settings = CaseSlaConfig.settings();
        Assert.areEqual(0, settings.problems.size(), 'Shipped monitor setting is valid');
        Assert.areEqual(15, settings.frequencyMinutes, 'Runs every 15 minutes');
        Assert.areEqual(120, CaseSlaConfig.policyFor('Critical').resolutionMinutes, 'Critical is 2 hours');
    }
}
