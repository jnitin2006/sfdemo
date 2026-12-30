/**
 * Tests for CaseSlaMonitorScheduler (CRM-TEST-003, FR-04 configurable frequency).
 */
@IsTest
private class CaseSlaMonitorSchedulerTest {

    private static Integer monitorJobCount() {
        String pattern = CaseSlaMonitorScheduler.JOB_NAME_PREFIX + ' :%';
        return [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name LIKE :pattern WITH SYSTEM_MODE];
    }

    @IsTest
    static void scheduleJobs_every15Minutes_createsFourJobsOnce() {
        CaseSlaTestData.useStandardPolicies();

        Test.startTest();
        CaseSlaMonitorScheduler.scheduleJobs();
        List<Id> jobIds = CaseSlaMonitorScheduler.scheduleJobs();
        Test.stopTest();

        Assert.areEqual(4, jobIds.size(), 'One job per 15-minute slot');
        Assert.areEqual(4, monitorJobCount(), 'Scheduling again replaces the jobs instead of adding more');
    }

    @IsTest
    static void scheduleJobs_every30Minutes_createsTwoJobs() {
        CaseSlaConfig.testSetting = CaseSlaTestData.setting(30, 50, 3, null);
        CaseSlaConfig.reset();

        Test.startTest();
        List<Id> jobIds = CaseSlaMonitorScheduler.scheduleJobs();
        Test.stopTest();

        Assert.areEqual(2, jobIds.size(), 'Frequency comes from configuration');
    }

    @IsTest
    static void unscheduleJobs_removesMonitorJobs() {
        CaseSlaTestData.useStandardPolicies();
        CaseSlaMonitorScheduler.scheduleJobs();

        Test.startTest();
        Integer stopped = CaseSlaMonitorScheduler.unscheduleJobs();
        Test.stopTest();

        Assert.areEqual(4, stopped, 'All monitor jobs stopped');
        Assert.areEqual(0, monitorJobCount(), 'No monitor jobs left');
    }

    @IsTest
    static void execute_startsMonitorBatch() {
        CaseSlaTestData.useStandardPolicies();

        Test.startTest();
        new CaseSlaMonitorScheduler().execute(null);
        Test.stopTest();

        Assert.areEqual(1, [
            SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name = 'CaseSlaMonitorBatch' AND JobType = 'BatchApex' WITH SYSTEM_MODE
        ], 'The monitor batch ran');
        Assert.isFalse(CaseSlaMonitorScheduler.isMonitorRunning(), 'The batch has finished');
    }
}
