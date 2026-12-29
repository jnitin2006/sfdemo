/**
 * The saved "recipe" for one dataset: everything the person picked in SOQL Studio.
 *
 * Why it exists: SOQL Studio never stores typed-in SOQL. It stores these structured
 * choices (as JSON in ADP_Dataset__c.Criteria_JSON__c), and the query is always
 * built from them by ADP_SoqlGenerator. That keeps queries safe and editable later.
 *
 * Shape in plain words:
 *   - baseObject      : the main object to search (FROM)
 *   - selection       : which fields to show (SELECT)
 *   - childQueries    : extra lists of related child records (SELECT subqueries)
 *   - filter          : the conditions, with AND / OR / NOT groups (WHERE)
 *   - orderBy         : how to sort (ORDER BY)
 *
 * This class only holds data. It makes no decisions.
 *
 * !Tested-By: ADP_SoqlCriteriaTest
 */
public with sharing class ADP_SoqlCriteria {

    // ---------------------------------------------------------------------------
    // Pick-lists of choices (each one is a dropdown or toggle in SOQL Studio)
    // ---------------------------------------------------------------------------

    /** Special handling for a field in the SELECT list. */
    public enum SelectFunction { NONE, TO_LABEL, CONVERT_CURRENCY, FORMAT }

    /** Special handling for a field on the left side of a filter. */
    public enum FilterFunction {
        NONE, TO_LABEL, CONVERT_CURRENCY,
        CALENDAR_MONTH, CALENDAR_QUARTER, CALENDAR_YEAR,
        DAY_IN_MONTH, DAY_IN_WEEK, DAY_IN_YEAR, DAY_ONLY,
        FISCAL_MONTH, FISCAL_QUARTER, FISCAL_YEAR,
        HOUR_IN_DAY, WEEK_IN_MONTH, WEEK_IN_YEAR,
        DISTANCE
    }

    /** How the filters inside a group are joined. ALL_OF means AND, ANY_OF means OR. */
    public enum LogicalOperator { ALL_OF, ANY_OF }

    /**
     * How a field is compared with the value(s).
     * NULL means "never filled in". BLANK means "filled in with empty text" (text-style fields only).
     * They are separate choices on purpose, so the person decides which one is meant.
     */
    public enum ComparisonOperator {
        EQUALS, NOT_EQUALS, LESS_THAN, LESS_OR_EQUAL, GREATER_THAN, GREATER_OR_EQUAL,
        LIKE_PATTERN, NOT_LIKE_PATTERN,
        IN_LIST, NOT_IN_LIST,
        INCLUDES_ANY, EXCLUDES_ANY,
        IS_NULL, IS_NOT_NULL,
        IS_BLANK, IS_NOT_BLANK,
        IN_SUBQUERY, NOT_IN_SUBQUERY
    }

    /** What kind of value was entered. */
    public enum ValueKind { TEXT_VALUE, NUMBER_VALUE, BOOLEAN_VALUE, DATE_VALUE, DATETIME_VALUE, DATE_LITERAL }

    /** Sort direction. */
    public enum SortDirection { ASCENDING, DESCENDING }

    /** Where empty values go when sorting. DEFAULT_ORDER lets Salesforce decide. */
    public enum NullPlacement { DEFAULT_ORDER, NULLS_FIRST, NULLS_LAST }

    /** Unit for distance filters on location fields. */
    public enum DistanceUnit { MILES, KILOMETERS }

    // ---------------------------------------------------------------------------
    // SELECT pieces
    // ---------------------------------------------------------------------------

    /** One field to show, such as Name or Owner.Name. */
    public class SelectItem {
        public String fieldPath;
        public SelectFunction fieldFunction = SelectFunction.NONE;
    }

    /** Everything chosen for the SELECT part of a query. */
    public class Selection {
        public List<SelectItem> fields = new List<SelectItem>();
    }

    /** One child list, such as the Contacts of each Account. */
    public class ChildQuery {
        /** The relationship name as Salesforce knows it, such as Contacts. */
        public String relationshipName;
        public Selection selection = new Selection();
        public FilterGroup filter = new FilterGroup();
        public List<OrderByItem> orderBy = new List<OrderByItem>();
    }

    // ---------------------------------------------------------------------------
    // WHERE pieces
    // ---------------------------------------------------------------------------

    /** A typed value. For date words, text holds the word and literalNumber holds the number. */
    public class FilterValue {
        public ValueKind kind;
        public String text;
        public Integer literalNumber;
    }

    /** "Match records found by another query" (SOQL IN / NOT IN with a subquery). */
    public class SubqueryFilter {
        public String selectFieldName;
        public String fromObject;
        public FilterGroup filter = new FilterGroup();
    }

    /** One filter row. */
    public class FilterCondition {
        public String fieldPath;
        public FilterFunction fieldFunction = FilterFunction.NONE;
        public ComparisonOperator comparison;
        public List<FilterValue> values = new List<FilterValue>();
        /** Only used with IN_SUBQUERY and NOT_IN_SUBQUERY. */
        public SubqueryFilter subquery;
        /** Only used with the DISTANCE function. */
        public Decimal latitude;
        public Decimal longitude;
        public DistanceUnit unitOfDistance = DistanceUnit.MILES;
    }

    /** A group of filters and smaller groups, joined by AND or OR, optionally flipped by NOT. */
    public class FilterGroup {
        public LogicalOperator combineWith = LogicalOperator.ALL_OF;
        public Boolean isNegated = false;
        public List<FilterCondition> conditions = new List<FilterCondition>();
        public List<FilterGroup> groups = new List<FilterGroup>();
    }

    // ---------------------------------------------------------------------------
    // ORDER BY piece
    // ---------------------------------------------------------------------------

    /** One sort rule. */
    public class OrderByItem {
        public String fieldPath;
        public SortDirection direction = SortDirection.ASCENDING;
        public NullPlacement nullHandling = NullPlacement.DEFAULT_ORDER;
    }

    // ---------------------------------------------------------------------------
    // The whole recipe
    // ---------------------------------------------------------------------------

    public String baseObject;
    public Selection selection = new Selection();
    public List<ChildQuery> childQueries = new List<ChildQuery>();
    public FilterGroup filter = new FilterGroup();
    public List<OrderByItem> orderBy = new List<OrderByItem>();

    // ---------------------------------------------------------------------------
    // Saving and loading
    // ---------------------------------------------------------------------------

    /**
     * Turns the saved JSON text back into a recipe.
     * @param criteriaJson The text stored in Criteria_JSON__c.
     * @return The recipe.
     * @throws ADP_SoqlException when the text is empty or cannot be understood.
     */
    public static ADP_SoqlCriteria fromJson(String criteriaJson) {
        if (String.isBlank(criteriaJson)) {
            throw new ADP_SoqlException('The dataset has no saved query choices. Open SOQL Studio and build the query again.');
        }
        try {
            return (ADP_SoqlCriteria) JSON.deserialize(criteriaJson, ADP_SoqlCriteria.class);
        } catch (Exception error) {
            throw new ADP_SoqlException('The saved query choices could not be read. Open SOQL Studio and save the dataset again.');
        }
    }

    /**
     * Turns this recipe into JSON text for saving.
     * @return The JSON text (empty values are left out to keep it small).
     */
    public String toJson() {
        return JSON.serialize(this, true);
    }
}