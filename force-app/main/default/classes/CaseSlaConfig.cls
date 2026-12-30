/**
 * Reads and checks the Case SLA configuration (CRM-TEST-003).
 *
 *  - SLA_Policy__mdt: one active record per Case Priority with resolution, warning and director
 *    escalation times in business minutes.
 *  - SLA_Monitor_Setting__mdt (record Default): monitor frequency, batch size, retries, fallback group
 *    and notification type.
 *
 * Invalid configuration never throws. A bad or duplicate policy is ignored and the reason is returned by
 * problemFor(), so callers can record it and leave the Case untracked. Bad monitor settings fall back to
 * safe built-in defaults and are listed in Settings.problems.
 *
 * !Tested-By: CaseSlaConfigTest
 */
public inherited sharing class CaseSlaConfig {

    public static final String DEFAULT_SETTING_NAME = 'Default';

    @TestVisible private static List<SLA_Policy__mdt> testPolicies;
    @TestVisible private static SLA_Monitor_Setting__mdt testSetting;

    private static Map<String, Policy> policiesByPriority;
    private static Map<String, String> problemsByPriority;
    private static Settings cachedSettings;

    /** A valid SLA policy for one Case Priority. All times are business minutes. */
    public class Policy {
        public final String priority;
        public final Integer resolutionMinutes;
        public final Integer warningMinutes;
        public final Integer directorMinutes;

        Policy(String priority, Integer resolutionMinutes, Integer warningMinutes, Integer directorMinutes) {
            this.priority = priority;
            this.resolutionMinutes = resolutionMinutes;
            this.warningMinutes = warningMinutes;
            this.directorMinutes = directorMinutes;
        }
    }

    /** Monitor settings, already checked. Starts with the built-in defaults. */
    public class Settings {
        public Integer frequencyMinutes = 15;
        public Integer batchSize = 50;
        public Integer maxRetries = 3;
        public String fallbackGroup;
        public String notificationType = 'Case_SLA_Escalation';
        public List<String> problems = new List<String>();
    }

    /** Returns the valid active policy for a Case Priority, or null when there is none. */
    public static Policy policyFor(String priority) {
        loadPolicies();
        return String.isBlank(priority) ? null : policiesByPriority.get(priority);
    }

    /** Explains why a Case Priority has no usable policy, or returns null when it has one. */
    public static String problemFor(String priority) {
        loadPolicies();
        if (String.isBlank(priority)) {
            return 'The Case has no Priority, so no SLA policy applies.';
        }
        if (problemsByPriority.containsKey(priority)) {
            return problemsByPriority.get(priority);
        }
        if (!policiesByPriority.containsKey(priority)) {
            return 'There is no active SLA policy for Case Priority "' + priority + '".';
        }
        return null;
    }

    /** Returns the checked monitor settings. */
    public static Settings settings() {
        if (cachedSettings != null) {
            return cachedSettings;
        }
        Settings result = new Settings();
        SLA_Monitor_Setting__mdt record = testSetting != null ? testSetting : SLA_Monitor_Setting__mdt.getInstance(DEFAULT_SETTING_NAME);
        if (record == null) {
            result.problems.add('SLA Monitor Setting "' + DEFAULT_SETTING_NAME + '" is missing, so built-in defaults are used.');
            cachedSettings = result;
            return result;
        }

        Integer frequency = toInteger(record.Frequency_Minutes__c);
        if (frequency != null && frequency >= 5 && frequency <= 60 && Math.mod(60, frequency) == 0) {
            result.frequencyMinutes = frequency;
        } else {
            result.problems.add('Frequency Minutes must be at least 5 and divide 60 (for example 15). Using ' + result.frequencyMinutes + '.');
        }

        Integer batchSize = toInteger(record.Batch_Size__c);
        if (batchSize != null && batchSize >= 1 && batchSize <= 200) {
            result.batchSize = batchSize;
        } else {
            result.problems.add('Batch Size must be between 1 and 200. Using ' + result.batchSize + '.');
        }

        Integer retries = toInteger(record.Max_Notification_Retries__c);
        if (retries != null && retries >= 0 && retries <= 10) {
            result.maxRetries = retries;
        } else {
            result.problems.add('Max Notification Retries must be between 0 and 10. Using ' + result.maxRetries + '.');
        }

        if (String.isNotBlank(record.Notification_Type__c)) {
            result.notificationType = record.Notification_Type__c.trim();
        } else {
            result.problems.add('Notification Type is blank. Using ' + result.notificationType + '.');
        }
        result.fallbackGroup = String.isBlank(record.Fallback_Group__c) ? null : record.Fallback_Group__c.trim();

        cachedSettings = result;
        return result;
    }

    @TestVisible
    private static void reset() {
        policiesByPriority = null;
        problemsByPriority = null;
        cachedSettings = null;
    }

    private static void loadPolicies() {
        if (policiesByPriority != null) {
            return;
        }
        policiesByPriority = new Map<String, Policy>();
        problemsByPriority = new Map<String, String>();
        Set<String> duplicated = new Set<String>();

        List<SLA_Policy__mdt> records = testPolicies != null ? testPolicies : SLA_Policy__mdt.getAll().values();
        for (SLA_Policy__mdt record : records) {
            if (record.Active__c != true || String.isBlank(record.Priority__c)) {
                continue;
            }
            String priority = record.Priority__c.trim();
            if (duplicated.contains(priority) || policiesByPriority.containsKey(priority)) {
                duplicated.add(priority);
                policiesByPriority.remove(priority);
                problemsByPriority.put(priority, 'More than one active SLA policy exists for Case Priority "' + priority + '".');
                continue;
            }
            String problem = validate(record);
            if (problem != null) {
                problemsByPriority.put(priority, 'SLA policy "' + record.DeveloperName + '" is invalid: ' + problem);
                continue;
            }
            policiesByPriority.put(priority, new Policy(
                priority,
                toInteger(record.Resolution_Minutes__c),
                toInteger(record.Warning_Minutes__c),
                toInteger(record.Director_Escalation_Minutes__c)
            ));
        }
    }

    private static String validate(SLA_Policy__mdt record) {
        Integer resolution = toInteger(record.Resolution_Minutes__c);
        Integer warning = toInteger(record.Warning_Minutes__c);
        Integer director = toInteger(record.Director_Escalation_Minutes__c);
        if (resolution == null || resolution <= 0) {
            return 'Resolution Minutes must be greater than 0.';
        }
        if (warning == null || warning < 0 || warning >= resolution) {
            return 'Warning Minutes must be 0 or more and less than Resolution Minutes.';
        }
        if (director == null || director <= 0) {
            return 'Director Escalation Minutes must be greater than 0.';
        }
        return null;
    }

    private static Integer toInteger(Decimal value) {
        return value == null ? null : value.intValue();
    }
}
