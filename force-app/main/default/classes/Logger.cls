/**
 * The framework's logbook: collects messages while code runs and saves them as ADP_Log__c records.
 *
 * Why it exists: when something goes wrong (or something important happens, like a dataset being switched on),
 * admins need a lasting record they can open later. Debug logs expire; ADP_Log__c records do not.
 *
 * How to use it:
 *   Logger log = Logger.forComponent('MyClass');
 *   log.info('Something happened.', someRecordId);
 *   Logger.flushMessages();   // saves everything collected so far
 *
 * Messages are only collected until flushMessages() is called, so a failure in the middle of a transaction
 * cannot lose them as long as the caller flushes after catching the failure. Saving a log never throws: a
 * problem with the logbook must never break the work it is describing.
 * It runs without sharing so that every user's messages can be saved, whoever they are.
 *
 * !Tested-By: LoggerTest
 */
public without sharing class Logger {

    /** How serious a message is. These are the exact picklist values of ADP_Log__c.Level__c. */
    private static final String SEVERITY_ERROR = 'Error';
    private static final String SEVERITY_WARNING = 'Warning';
    private static final String SEVERITY_INFO = 'Info';

    private static final String MODE_SCREEN_OR_API = 'Screen or API';
    private static final String MODE_TRIGGER = 'Trigger';
    private static final String MODE_QUEUEABLE = 'Queueable';
    private static final String MODE_BATCH = 'Batch';
    private static final String MODE_SCHEDULED = 'Scheduled';
    private static final String MODE_FUTURE = 'Future';

    private static final Integer MAX_COMPONENT_LENGTH = 255;
    private static final Integer MAX_TEXT_LENGTH = 32768;

    private static List<LogMessage> pendingLogs = new List<LogMessage>();
    private final String componentName;

    /** Private so that the only way in is forComponent(), which keeps the component name always filled in. */
    private Logger(String componentName) {
        this.componentName = componentName;
    }

    /**
     * Gets a logger that stamps every message with the name of the class or screen using it.
     * @param componentName The class or screen name, for example ADP_DatasetService.
     * @return A logger for that component.
     */
    public static Logger forComponent(String componentName) {
        return new Logger(componentName);
    }

    /**
     * Records a failure.
     * @param failure The failure to record (its message and stack trace are kept).
     */
    public void error(Exception failure) {
        error(failure, null);
    }

    /**
     * Records a failure that is about a particular record.
     * @param failure The failure to record.
     * @param relatedRecordId The record it is about, such as a dataset. May be null.
     */
    public void error(Exception failure, Id relatedRecordId) {
        add(SEVERITY_ERROR, failure.getMessage(), failure.getStackTraceString(), relatedRecordId);
        System.debug(LoggingLevel.ERROR, 'Exception in ' + componentName + ': ' + failure.getMessage());
    }

    /**
     * Records a problem described in words, without an exception.
     * @param message What went wrong, in plain words.
     * @param relatedRecordId The record it is about. May be null.
     */
    public void error(String message, Id relatedRecordId) {
        add(SEVERITY_ERROR, message, null, relatedRecordId);
    }

    /**
     * Records something that looks wrong but did not stop the work.
     * @param message What looks wrong, in plain words.
     * @param relatedRecordId The record it is about. May be null.
     */
    public void warn(String message, Id relatedRecordId) {
        add(SEVERITY_WARNING, message, null, relatedRecordId);
    }

    /**
     * Records a note about something important that happened.
     * @param message What happened, in plain words.
     * @param relatedRecordId The record it is about. May be null.
     */
    public void info(String message, Id relatedRecordId) {
        add(SEVERITY_INFO, message, null, relatedRecordId);
    }

    /**
     * Saves every message collected so far as ADP_Log__c records, then empties the list.
     * Never throws: if the logbook itself cannot be saved, the problem goes to the debug log instead.
     */
    public static void flushMessages() {
        if (pendingLogs.isEmpty()) {
            return;
        }
        List<ADP_Log__c> records = drainMessages();
        try {
            List<Database.SaveResult> results = Database.insert(records, false);
            for (Database.SaveResult saved : results) {
                if (!saved.isSuccess()) {
                    System.debug(LoggingLevel.ERROR, 'A log entry could not be saved: ' + saved.getErrors()[0].getMessage());
                }
            }
        } catch (Exception problem) {
            System.debug(LoggingLevel.ERROR, 'Log entries could not be saved: ' + problem.getMessage());
        }
    }

    /** Saves entries atomically in system mode for trusted automation whose output is the log itself. */
    public static void flushMessagesOrThrow() {
        if (!pendingLogs.isEmpty()) {
            insert as system drainMessages();
        }
    }

    /**
     * How many messages are waiting to be saved. Mainly useful for tests.
     * @return The number of waiting messages.
     */
    public static Integer pendingCount() {
        return pendingLogs.size();
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    private static List<ADP_Log__c> drainMessages() {
        List<ADP_Log__c> records = new List<ADP_Log__c>();
        for (LogMessage pending : pendingLogs) {
            records.add(pending.toRecord());
        }
        pendingLogs.clear();
        return records;
    }

    private void add(String severity, String message, String stackTrace, Id relatedRecordId) {
        pendingLogs.add(new LogMessage(componentName, severity, message, stackTrace, relatedRecordId));
    }

    /** Works out how the code is running right now, using the exact picklist values of Running_Mode__c. */
    private static String currentRunningMode() {
        if (System.isBatch()) {
            return MODE_BATCH;
        }
        if (System.isFuture()) {
            return MODE_FUTURE;
        }
        if (System.isQueueable()) {
            return MODE_QUEUEABLE;
        }
        if (System.isScheduled()) {
            return MODE_SCHEDULED;
        }
        return Trigger.isExecuting ? MODE_TRIGGER : MODE_SCREEN_OR_API;
    }

    /** Cuts text to the size the log field can hold, so a very long message never makes saving fail. */
    private static String shorten(String text, Integer maxLength) {
        return text == null ? null : text.abbreviate(maxLength);
    }

    /** One message waiting to be saved. The running mode and time are captured when the message is written. */
    private class LogMessage {
        private final String component;
        private final String severity;
        private final String message;
        private final String stackTrace;
        private final Id relatedRecordId;
        private final String runningMode;
        private final Datetime loggedOn;

        LogMessage(String component, String severity, String message, String stackTrace, Id relatedRecordId) {
            this.component = component;
            this.severity = severity;
            this.message = message;
            this.stackTrace = stackTrace;
            this.relatedRecordId = relatedRecordId;
            this.runningMode = currentRunningMode();
            this.loggedOn = System.now();
        }

        ADP_Log__c toRecord() {
            return new ADP_Log__c(
                Component__c = shorten(component, MAX_COMPONENT_LENGTH),
                Level__c = severity,
                Message__c = shorten(message, MAX_TEXT_LENGTH),
                Stack_Trace__c = shorten(stackTrace, MAX_TEXT_LENGTH),
                Related_Record_Id__c = relatedRecordId == null ? null : String.valueOf(relatedRecordId),
                Running_Mode__c = runningMode,
                Logged_On__c = loggedOn
            );
        }
    }
}