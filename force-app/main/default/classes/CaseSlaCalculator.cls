/**
 * Business-hours SLA maths for Cases (CRM-TEST-003).
 *
 * All times run on the Case's business hours (or the org default), so nights, weekends and holidays of
 * those business hours are skipped by the platform's BusinessHours methods.
 *
 *   due date      = start + resolution
 *   warning start = start + (resolution - warning)
 *   director time = due date + director escalation
 *
 * !Tested-By: CaseSlaHandlerTest, CaseSlaEscalationServiceTest
 */
public inherited sharing class CaseSlaCalculator {

    public static final String STATUS_ON_TRACK = 'On Track';
    public static final String STATUS_WARNING = 'Warning';
    public static final String STATUS_BREACHED = 'Breached';
    public static final String STATUS_COMPLETED = 'Completed';

    public static final Integer LEVEL_NONE = 0;
    public static final Integer LEVEL_WARNING = 1;
    public static final Integer LEVEL_BREACHED = 2;
    public static final Integer LEVEL_DIRECTOR = 3;

    private static final Long MILLISECONDS_PER_MINUTE = 60000L;

    @TestVisible private static Datetime nowOverride;
    private static Id defaultBusinessHoursId;
    private static Set<String> closedStatuses;

    /** Where a Case stands against its SLA at a moment in time. */
    public class Evaluation {
        public String status;
        public Integer level;
        public Datetime dueDate;
        /** The next moment the result can change, or null when nothing more can happen. */
        public Datetime nextEvaluation;
    }

    /** The current time. Tests can move the clock. */
    public static Datetime now() {
        return nowOverride != null ? nowOverride : System.now();
    }

    /** The Case's business hours, or the org default business hours. */
    public static Id businessHoursFor(Case record) {
        if (record.BusinessHoursId != null) {
            return record.BusinessHoursId;
        }
        if (defaultBusinessHoursId == null) {
            // Reads configuration only, not user data.
            defaultBusinessHoursId = [SELECT Id FROM BusinessHours WHERE IsDefault = TRUE WITH SYSTEM_MODE LIMIT 1].Id;
        }
        return defaultBusinessHoursId;
    }

    /** True when the Case Status is one of the org's closed statuses. */
    public static Boolean isClosedStatus(String status) {
        if (closedStatuses == null) {
            closedStatuses = new Set<String>();
            for (CaseStatus closed : [SELECT ApiName FROM CaseStatus WHERE IsClosed = TRUE WITH SYSTEM_MODE]) {
                closedStatuses.add(closed.ApiName);
            }
        }
        return status != null && closedStatuses.contains(status);
    }

    /** Adds business minutes to a time. */
    public static Datetime addBusinessMinutes(Id businessHoursId, Datetime start, Integer minutes) {
        return BusinessHours.add(businessHoursId, start, minutes * MILLISECONDS_PER_MINUTE);
    }

    /** Works out the SLA status, escalation level and due date of a Case at a given time. */
    public static Evaluation evaluate(Datetime slaStart, Id businessHoursId, CaseSlaConfig.Policy policy, Datetime atTime) {
        Evaluation result = new Evaluation();
        result.dueDate = addBusinessMinutes(businessHoursId, slaStart, policy.resolutionMinutes);
        Datetime warningStart = addBusinessMinutes(businessHoursId, slaStart, policy.resolutionMinutes - policy.warningMinutes);
        Datetime directorTime = addBusinessMinutes(businessHoursId, result.dueDate, policy.directorMinutes);

        if (atTime > directorTime) {
            result.status = STATUS_BREACHED;
            result.level = LEVEL_DIRECTOR;
            result.nextEvaluation = null;
        } else if (atTime > result.dueDate) {
            result.status = STATUS_BREACHED;
            result.level = LEVEL_BREACHED;
            result.nextEvaluation = directorTime;
        } else if (atTime >= warningStart) {
            result.status = STATUS_WARNING;
            result.level = LEVEL_WARNING;
            result.nextEvaluation = result.dueDate;
        } else {
            result.status = STATUS_ON_TRACK;
            result.level = LEVEL_NONE;
            result.nextEvaluation = warningStart;
        }
        return result;
    }
}
