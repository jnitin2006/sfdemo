/**
 * Turns a value picked or typed in SOQL Studio into the exact text Salesforce expects.
 *
 * Why it exists: every value goes through here, so quoting, escaping and type checks
 * live in one place. Text is always quoted and escaped (so a typed quote mark can never
 * break out of the query), numbers and dates are checked before they are used.
 *
 * !Tested-By: ADP_SoqlValueFormatterTest
 */
public with sharing class ADP_SoqlValueFormatter {

    private static final String MSG_MISSING_VALUE =
        'A filter is missing its value. Enter a value or remove the filter.';

    /**
     * Formats one value.
     * @param value The value to format.
     * @return The text to place in the query (for example 'Acme', 42, true, LAST_N_DAYS:30).
     * @throws ADP_SoqlException when the value is missing or does not fit its type.
     */
    public static String format(ADP_SoqlCriteria.FilterValue value) {
        if (value == null || value.kind == null) {
            throw new ADP_SoqlException(MSG_MISSING_VALUE);
        }
        String result;
        switch on value.kind {
            when TEXT_VALUE {
                result = quote(value.text);
            }
            when NUMBER_VALUE {
                result = formatNumber(value.text);
            }
            when BOOLEAN_VALUE {
                result = formatBoolean(value.text);
            }
            when DATE_VALUE {
                result = formatDate(value.text);
            }
            when DATETIME_VALUE {
                result = formatDateTime(value.text);
            }
            when DATE_LITERAL {
                result = formatDateLiteral(value);
            }
            when else {
                throw new ADP_SoqlException(MSG_MISSING_VALUE);
            }
        }
        return result;
    }

    /**
     * Formats a value that must be plain text (used by LIKE).
     * @param value The value to format.
     * @return The quoted and escaped text.
     * @throws ADP_SoqlException when the value is not text.
     */
    public static String formatText(ADP_SoqlCriteria.FilterValue value) {
        requireTextKind(value);
        return format(value);
    }

    /**
     * Formats a list of values as (a, b, c) for IN and NOT IN.
     * @param values One or more values.
     * @return The bracketed list.
     * @throws ADP_SoqlException when the list is empty or any value is invalid.
     */
    public static String formatList(List<ADP_SoqlCriteria.FilterValue> values) {
        return formatList(values, false);
    }

    /**
     * Formats a list of text values as (a, b, c) for INCLUDES and EXCLUDES.
     * @param values One or more text values.
     * @return The bracketed list.
     * @throws ADP_SoqlException when the list is empty or any value is not text.
     */
    public static String formatTextList(List<ADP_SoqlCriteria.FilterValue> values) {
        return formatList(values, true);
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    private static String formatList(List<ADP_SoqlCriteria.FilterValue> values, Boolean textOnly) {
        if (values == null || values.isEmpty()) {
            throw new ADP_SoqlException('Add at least one value to the list, or remove the filter.');
        }
        List<String> parts = new List<String>();
        for (ADP_SoqlCriteria.FilterValue value : values) {
            parts.add(textOnly ? formatText(value) : format(value));
        }
        return '(' + String.join(parts, ', ') + ')';
    }

    private static void requireTextKind(ADP_SoqlCriteria.FilterValue value) {
        if (value == null || value.kind != ADP_SoqlCriteria.ValueKind.TEXT_VALUE) {
            throw new ADP_SoqlException('This filter only works with text values. Change the value to text.');
        }
    }

    /** Wraps text in quotes and escapes anything that could end the quote early. */
    private static String quote(String raw) {
        if (raw == null) {
            throw new ADP_SoqlException(MSG_MISSING_VALUE);
        }
        String safe = raw.replace('\\', '\\\\')
            .replace('\'', '\\\'')
            .replace('\n', '\\n')
            .replace('\r', '\\r');
        return '\'' + safe + '\'';
    }

    private static String formatNumber(String raw) {
        if (String.isBlank(raw)) {
            throw new ADP_SoqlException(MSG_MISSING_VALUE);
        }
        try {
            return Decimal.valueOf(raw.trim()).toPlainString();
        } catch (TypeException error) {
            throw new ADP_SoqlException('"' + raw + '" is not a number. Enter digits only, for example 42 or 3.5.');
        }
    }

    private static String formatBoolean(String raw) {
        String lowered = raw == null ? '' : raw.trim().toLowerCase();
        if (lowered != 'true' && lowered != 'false') {
            throw new ADP_SoqlException('A yes/no value must be true or false. Use the toggle in SOQL Studio.');
        }
        return lowered;
    }

    private static String formatDate(String raw) {
        if (String.isBlank(raw) || !Pattern.matches(ADP_SoqlConstants.DATE_PATTERN, raw)) {
            throw new ADP_SoqlException('"' + raw + '" is not a valid date. Use the date picker.');
        }
        try {
            Date.valueOf(raw);
        } catch (TypeException error) {
            throw new ADP_SoqlException('"' + raw + '" is not a real calendar date. Use the date picker.');
        }
        return raw;
    }

    private static String formatDateTime(String raw) {
        if (String.isBlank(raw) || !Pattern.matches(ADP_SoqlConstants.DATETIME_PATTERN, raw)) {
            throw new ADP_SoqlException('"' + raw + '" is not a valid date and time. Use the date and time picker.');
        }
        return raw;
    }

    private static String formatDateLiteral(ADP_SoqlCriteria.FilterValue value) {
        String word = value.text == null ? '' : value.text.trim().toUpperCase();
        if (ADP_SoqlConstants.DATE_LITERALS.contains(word)) {
            return word;
        }
        if (ADP_SoqlConstants.NUMBERED_DATE_LITERALS.contains(word)) {
            if (value.literalNumber == null || value.literalNumber < 1) {
                throw new ADP_SoqlException('The date choice ' + word + ' needs a number of 1 or more.');
            }
            return word + ':' + value.literalNumber;
        }
        throw new ADP_SoqlException('That date choice is not one Salesforce knows. Pick one from the list.');
    }
}