/**
 * Runs the Case SLA monitor on a schedule (CRM-TEST-003).
 *
 * An administrator starts it once from Anonymous Apex:
 *     CaseSlaMonitorScheduler.scheduleJobs();
 * This creates one hourly job per slot, using Frequency Minutes from SLA_Monitor_Setting__mdt
 * (15 gives jobs at :00, :15, :30 and :45). Run it again after changing the frequency.
 * Stop it with CaseSlaMonitorScheduler.unscheduleJobs().
 *
 * A run is skipped when the previous monitor batch is still working, so runs never overlap.
 *
 * !Tested-By: CaseSlaMonitorSchedulerTest
 */
public with sharing class CaseSlaMonitorScheduler implements Schedulable {

    public static final String JOB_NAME_PREFIX = 'Case SLA Monitor';
    private static final Set<String> ACTIVE_JOB_STATUSES = new Set<String>{ 'Holding', 'Queued', 'Preparing', 'Processing' };

    public void execute(SchedulableContext context) {
        if (isMonitorRunning()) {
            return;
        }
        Database.executeBatch(new CaseSlaMonitorBatch(), CaseSlaConfig.settings().batchSize);
    }

    /** Replaces any existing monitor jobs with jobs at the configured frequency. Returns the new job IDs. */
    public static List<Id> scheduleJobs() {
        unscheduleJobs();
        Integer frequency = CaseSlaConfig.settings().frequencyMinutes;
        List<Id> jobIds = new List<Id>();
        for (Integer minute = 0; minute < 60; minute += frequency) {
            String slot = String.valueOf(minute).leftPad(2, '0');
            jobIds.add(System.schedule(JOB_NAME_PREFIX + ' :' + slot, '0 ' + minute + ' * * * ?', new CaseSlaMonitorScheduler()));
        }
        return jobIds;
    }

    /** Stops all Case SLA monitor jobs. Returns how many were stopped. */
    public static Integer unscheduleJobs() {
        String pattern = JOB_NAME_PREFIX + ' :%';
        List<CronTrigger> jobs = [SELECT Id FROM CronTrigger WHERE CronJobDetail.Name LIKE :pattern WITH SYSTEM_MODE];
        for (CronTrigger job : jobs) {
            System.abortJob(job.Id);
        }
        return jobs.size();
    }

    @TestVisible
    private static Boolean isMonitorRunning() {
        return ![
            SELECT Id FROM AsyncApexJob
            WHERE JobType = 'BatchApex' AND ApexClass.Name = 'CaseSlaMonitorBatch' AND Status IN :ACTIVE_JOB_STATUSES
            WITH SYSTEM_MODE LIMIT 1
        ].isEmpty();
    }
}
