/**
 * A problem with a CSV import that the person running it can understand and fix, such as a bad mapping,
 * a value that is not a valid date, or missing access. Its message is safe to show on screen as it is.
 */
public with sharing class CsvImportException extends Exception {
}
