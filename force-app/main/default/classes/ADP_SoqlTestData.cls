/**
 * Small helper that builds sample query recipes for the SOQL Studio tests.
 *
 * Why it exists: every test needs the same building blocks (a text value, a filter, a
 * group). Keeping them here stops the test classes from repeating the same set-up code.
 */
@IsTest
public class ADP_SoqlTestData {

    /** A text value. */
    public static ADP_SoqlCriteria.FilterValue text(String value) {
        return value(ADP_SoqlCriteria.ValueKind.TEXT_VALUE, value);
    }

    /** A number value, given as text (for example '42'). */
    public static ADP_SoqlCriteria.FilterValue num(String value) {
        return value(ADP_SoqlCriteria.ValueKind.NUMBER_VALUE, value);
    }

    /** A value of any kind. */
    public static ADP_SoqlCriteria.FilterValue value(ADP_SoqlCriteria.ValueKind kind, String text) {
        ADP_SoqlCriteria.FilterValue result = new ADP_SoqlCriteria.FilterValue();
        result.kind = kind;
        result.text = text;
        return result;
    }

    /** A date word, such as TODAY or LAST_N_DAYS (with a number). */
    public static ADP_SoqlCriteria.FilterValue dateWord(String word, Integer amount) {
        ADP_SoqlCriteria.FilterValue result = value(ADP_SoqlCriteria.ValueKind.DATE_LITERAL, word);
        result.literalNumber = amount;
        return result;
    }

    /** A filter row on a field, with a comparison and values. */
    public static ADP_SoqlCriteria.FilterCondition condition(
        String fieldPath, ADP_SoqlCriteria.ComparisonOperator comparison, List<ADP_SoqlCriteria.FilterValue> values
    ) {
        ADP_SoqlCriteria.FilterCondition result = new ADP_SoqlCriteria.FilterCondition();
        result.fieldPath = fieldPath;
        result.comparison = comparison;
        result.values = values;
        return result;
    }

    /** A filter row with a single value. */
    public static ADP_SoqlCriteria.FilterCondition condition(
        String fieldPath, ADP_SoqlCriteria.ComparisonOperator comparison, ADP_SoqlCriteria.FilterValue value
    ) {
        return condition(fieldPath, comparison, new List<ADP_SoqlCriteria.FilterValue>{ value });
    }

    /** A group of filters joined by AND (ALL_OF) or OR (ANY_OF). */
    public static ADP_SoqlCriteria.FilterGroup filterGroup(
        ADP_SoqlCriteria.LogicalOperator combineWith, List<ADP_SoqlCriteria.FilterCondition> conditions
    ) {
        ADP_SoqlCriteria.FilterGroup result = new ADP_SoqlCriteria.FilterGroup();
        result.combineWith = combineWith;
        result.conditions = conditions;
        return result;
    }

    /** A selection of plain fields. */
    public static ADP_SoqlCriteria.Selection selectionOf(List<String> fieldPaths) {
        ADP_SoqlCriteria.Selection result = new ADP_SoqlCriteria.Selection();
        for (String path : fieldPaths) {
            ADP_SoqlCriteria.SelectItem item = new ADP_SoqlCriteria.SelectItem();
            item.fieldPath = path;
            result.fields.add(item);
        }
        return result;
    }

    /** A sort rule. */
    public static ADP_SoqlCriteria.OrderByItem sortRule(
        String fieldPath, ADP_SoqlCriteria.SortDirection direction, ADP_SoqlCriteria.NullPlacement nullHandling
    ) {
        ADP_SoqlCriteria.OrderByItem result = new ADP_SoqlCriteria.OrderByItem();
        result.fieldPath = fieldPath;
        result.direction = direction;
        result.nullHandling = nullHandling;
        return result;
    }

    /** A simple recipe: the given fields from the given object, nothing else. */
    public static ADP_SoqlCriteria recipe(String baseObject, List<String> fieldPaths) {
        ADP_SoqlCriteria result = new ADP_SoqlCriteria();
        result.baseObject = baseObject;
        result.selection = selectionOf(fieldPaths);
        return result;
    }

    /** Checks that an error message contains the expected words. */
    public static void assertMessageContains(Exception error, String expectedText) {
        Assert.isTrue(
            error.getMessage().contains(expectedText),
            'Expected the message to contain "' + expectedText + '" but it was: ' + error.getMessage()
        );
    }
}