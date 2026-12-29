/**
 * The plain-language wording for every choice SOQL Studio offers in a dropdown.
 *
 * Why it exists: the rules decide which choices are allowed; this class decides what each choice is
 * called on screen. Keeping the wording in one place means the screen never shows raw codes like
 * LESS_OR_EQUAL, and the wording can be improved without touching any rule.
 *
 * !Tested-By: ADP_SoqlChoiceLabelsTest
 */
public with sharing class ADP_SoqlChoiceLabels {

    private static final Map<ADP_SoqlCriteria.ComparisonOperator, String> COMPARISON_LABELS =
        new Map<ADP_SoqlCriteria.ComparisonOperator, String>{
            ADP_SoqlCriteria.ComparisonOperator.EQUALS => 'equals',
            ADP_SoqlCriteria.ComparisonOperator.NOT_EQUALS => 'does not equal',
            ADP_SoqlCriteria.ComparisonOperator.LESS_THAN => 'is less than',
            ADP_SoqlCriteria.ComparisonOperator.LESS_OR_EQUAL => 'is less than or equal to',
            ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN => 'is greater than',
            ADP_SoqlCriteria.ComparisonOperator.GREATER_OR_EQUAL => 'is greater than or equal to',
            ADP_SoqlCriteria.ComparisonOperator.LIKE_PATTERN => 'matches the pattern',
            ADP_SoqlCriteria.ComparisonOperator.NOT_LIKE_PATTERN => 'does not match the pattern',
            ADP_SoqlCriteria.ComparisonOperator.IN_LIST => 'is one of',
            ADP_SoqlCriteria.ComparisonOperator.NOT_IN_LIST => 'is not one of',
            ADP_SoqlCriteria.ComparisonOperator.INCLUDES_ANY => 'includes any of',
            ADP_SoqlCriteria.ComparisonOperator.EXCLUDES_ANY => 'excludes any of',
            ADP_SoqlCriteria.ComparisonOperator.IS_NULL => 'is null (never filled in)',
            ADP_SoqlCriteria.ComparisonOperator.IS_NOT_NULL => 'is not null',
            ADP_SoqlCriteria.ComparisonOperator.IS_BLANK => 'is blank (empty text)',
            ADP_SoqlCriteria.ComparisonOperator.IS_NOT_BLANK => 'is not blank',
            ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY => 'is found by another query',
            ADP_SoqlCriteria.ComparisonOperator.NOT_IN_SUBQUERY => 'is not found by another query'
        };

    private static final Map<ADP_SoqlCriteria.FilterFunction, String> FILTER_FUNCTION_LABELS =
        new Map<ADP_SoqlCriteria.FilterFunction, String>{
            ADP_SoqlCriteria.FilterFunction.NONE => 'Use the field as it is',
            ADP_SoqlCriteria.FilterFunction.TO_LABEL => 'Translated label',
            ADP_SoqlCriteria.FilterFunction.CONVERT_CURRENCY => 'Converted to my currency',
            ADP_SoqlCriteria.FilterFunction.CALENDAR_MONTH => 'Month of the year (1 to 12)',
            ADP_SoqlCriteria.FilterFunction.CALENDAR_QUARTER => 'Quarter of the year (1 to 4)',
            ADP_SoqlCriteria.FilterFunction.CALENDAR_YEAR => 'Year',
            ADP_SoqlCriteria.FilterFunction.DAY_IN_MONTH => 'Day of the month',
            ADP_SoqlCriteria.FilterFunction.DAY_IN_WEEK => 'Day of the week (1 is Sunday)',
            ADP_SoqlCriteria.FilterFunction.DAY_IN_YEAR => 'Day of the year',
            ADP_SoqlCriteria.FilterFunction.DAY_ONLY => 'Date part only',
            ADP_SoqlCriteria.FilterFunction.FISCAL_MONTH => 'Fiscal month',
            ADP_SoqlCriteria.FilterFunction.FISCAL_QUARTER => 'Fiscal quarter',
            ADP_SoqlCriteria.FilterFunction.FISCAL_YEAR => 'Fiscal year',
            ADP_SoqlCriteria.FilterFunction.HOUR_IN_DAY => 'Hour of the day',
            ADP_SoqlCriteria.FilterFunction.WEEK_IN_MONTH => 'Week of the month',
            ADP_SoqlCriteria.FilterFunction.WEEK_IN_YEAR => 'Week of the year',
            ADP_SoqlCriteria.FilterFunction.DISTANCE => 'Distance from a location'
        };

    private static final Map<ADP_SoqlCriteria.SelectFunction, String> SELECT_FUNCTION_LABELS =
        new Map<ADP_SoqlCriteria.SelectFunction, String>{
            ADP_SoqlCriteria.SelectFunction.NONE => 'Show as it is',
            ADP_SoqlCriteria.SelectFunction.TO_LABEL => 'Translated label',
            ADP_SoqlCriteria.SelectFunction.CONVERT_CURRENCY => 'Converted to my currency',
            ADP_SoqlCriteria.SelectFunction.FORMAT => 'Formatted for my language and region'
        };

    /** @return The wording for a comparison, such as "is greater than". */
    public static String forComparison(ADP_SoqlCriteria.ComparisonOperator comparison) {
        return COMPARISON_LABELS.containsKey(comparison) ? COMPARISON_LABELS.get(comparison) : humanize(comparison.name());
    }

    /** @return The wording for a filter's special handling, such as "Year". */
    public static String forFilterFunction(ADP_SoqlCriteria.FilterFunction fieldFunction) {
        return FILTER_FUNCTION_LABELS.containsKey(fieldFunction)
            ? FILTER_FUNCTION_LABELS.get(fieldFunction) : humanize(fieldFunction.name());
    }

    /** @return The wording for a SELECT field's special handling, such as "Translated label". */
    public static String forSelectFunction(ADP_SoqlCriteria.SelectFunction fieldFunction) {
        return SELECT_FUNCTION_LABELS.containsKey(fieldFunction)
            ? SELECT_FUNCTION_LABELS.get(fieldFunction) : humanize(fieldFunction.name());
    }

    /**
     * Turns a code like LAST_N_DAYS into plain words: "Last N days". A lone N stays a capital N because
     * it stands for "a number you choose".
     * @param code The code, written in capitals with underscores.
     * @return The plain wording.
     */
    public static String humanize(String code) {
        List<String> words = new List<String>();
        for (String piece : code.split('_')) {
            words.add(piece == 'N' ? 'N' : piece.toLowerCase());
        }
        String sentence = String.join(words, ' ');
        return sentence.substring(0, 1).toUpperCase() + sentence.substring(1);
    }
}