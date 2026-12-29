/**
 * The one error type used by SOQL Studio's query-building code.
 *
 * Why it exists: every message thrown with this type is written in plain words
 * and says what to fix, so SOQL Studio can show it to the person as-is.
 */
public class ADP_SoqlException extends Exception {
}