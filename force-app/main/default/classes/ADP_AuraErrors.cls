/**
 * Turns any problem into an error a Lightning screen can show.
 *
 * Why it exists: every controller needs the same rule: our own messages are already written in plain words,
 * so they pass through unchanged; anything unexpected is saved to the logbook and replaced by a general
 * message, so no technical detail leaks to the screen. Keeping the rule here means it is written once.
 *
 * !Tested-By: ADP_AuraErrorsTest
 */
public with sharing class ADP_AuraErrors {

    private static final String UNEXPECTED_MESSAGE =
        'Something went wrong. Try again, and ask an admin to check the ADP logs if it keeps happening.';

    /**
     * Builds the error to throw from a controller method.
     * @param error The problem that was caught.
     * @param componentName The controller's name, used to label the logbook entry.
     * @return An error carrying a message the screen can show as it is.
     */
    public static AuraHandledException wrap(Exception error, String componentName) {
        String message = UNEXPECTED_MESSAGE;
        if (error instanceof ADP_SoqlException) {
            message = error.getMessage();
        } else {
            Logger.forComponent(componentName).error(error);
            Logger.flushMessages();
        }
        AuraHandledException wrapped = new AuraHandledException(message);
        wrapped.setMessage(message);
        return wrapped;
    }
}