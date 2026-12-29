/**
 * The rulebook that says which comparisons and values fit which kind of field.
 *
 * Why it exists: SOQL Studio must only offer (and the validator must only accept) choices
 * that Salesforce will actually allow. For example, "like" works on text but not on numbers,
 * and "is blank" only makes sense for text-style fields. These rules need no org data, only the
 * field's type, so they live in one pure class that is easy to test.
 *
 * !Tested-By: ADP_SoqlFieldRulesTest
 */
public with sharing class ADP_SoqlFieldRules {

    /** The "family" a field belongs to once any special handling (like toLabel) is applied. */
    public enum FilterDataType {
        TEXT, PICKLIST, MULTI_PICKLIST, NUMERIC, BOOLEAN_FLAG, DATE_ONLY, DATE_TIME, ID_LIKE, DISTANCE, UNSUPPORTED
    }

    // ---------------------------------------------------------------------------
    // Field type families
    // ---------------------------------------------------------------------------

    private static final Set<Schema.DisplayType> TEXT_TYPES = new Set<Schema.DisplayType>{
        Schema.DisplayType.STRING, Schema.DisplayType.TEXTAREA, Schema.DisplayType.EMAIL,
        Schema.DisplayType.PHONE, Schema.DisplayType.URL
    };

    private static final Set<Schema.DisplayType> PICKLIST_TYPES = new Set<Schema.DisplayType>{
        Schema.DisplayType.PICKLIST, Schema.DisplayType.COMBOBOX
    };

    private static final Set<Schema.DisplayType> NUMBER_TYPES = new Set<Schema.DisplayType>{
        Schema.DisplayType.DOUBLE, Schema.DisplayType.INTEGER, Schema.DisplayType.LONG,
        Schema.DisplayType.CURRENCY, Schema.DisplayType.PERCENT
    };

    private static final Set<Schema.DisplayType> ID_TYPES = new Set<Schema.DisplayType>{
        Schema.DisplayType.ID, Schema.DisplayType.REFERENCE
    };

    /** Field types that FORMAT() can be used on in the SELECT list. */
    private static final Set<Schema.DisplayType> FORMAT_TYPES = new Set<Schema.DisplayType>{
        Schema.DisplayType.DOUBLE, Schema.DisplayType.INTEGER, Schema.DisplayType.LONG,
        Schema.DisplayType.CURRENCY, Schema.DisplayType.PERCENT, Schema.DisplayType.DATE,
        Schema.DisplayType.DATETIME, Schema.DisplayType.TIME, Schema.DisplayType.PICKLIST
    };

    // ---------------------------------------------------------------------------
    // Comparison families
    // ---------------------------------------------------------------------------

    private static final Set<ADP_SoqlCriteria.ComparisonOperator> EQUALITY = new Set<ADP_SoqlCriteria.ComparisonOperator>{
        ADP_SoqlCriteria.ComparisonOperator.EQUALS,
        ADP_SoqlCriteria.ComparisonOperator.NOT_EQUALS
    };

    private static final Set<ADP_SoqlCriteria.ComparisonOperator> RELATIONAL = new Set<ADP_SoqlCriteria.ComparisonOperator>{
        ADP_SoqlCriteria.ComparisonOperator.LESS_THAN,
        ADP_SoqlCriteria.ComparisonOperator.LESS_OR_EQUAL,
        ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN,
        ADP_SoqlCriteria.ComparisonOperator.GREATER_OR_EQUAL
    };

    private static final Set<ADP_SoqlCriteria.ComparisonOperator> LISTS = new Set<ADP_SoqlCriteria.ComparisonOperator>{
        ADP_SoqlCriteria.ComparisonOperator.IN_LIST,
        ADP_SoqlCriteria.ComparisonOperator.NOT_IN_LIST
    };

    private static final Set<ADP_SoqlCriteria.ComparisonOperator> NULL_CHECKS = new Set<ADP_SoqlCriteria.ComparisonOperator>{
        ADP_SoqlCriteria.ComparisonOperator.IS_NULL,
        ADP_SoqlCriteria.ComparisonOperator.IS_NOT_NULL
    };

    private static final Set<ADP_SoqlCriteria.ComparisonOperator> BLANK_CHECKS = new Set<ADP_SoqlCriteria.ComparisonOperator>{
        ADP_SoqlCriteria.ComparisonOperator.IS_BLANK,
        ADP_SoqlCriteria.ComparisonOperator.IS_NOT_BLANK
    };

    private static final Set<ADP_SoqlCriteria.ComparisonOperator> PATTERNS = new Set<ADP_SoqlCriteria.ComparisonOperator>{
        ADP_SoqlCriteria.ComparisonOperator.LIKE_PATTERN,
        ADP_SoqlCriteria.ComparisonOperator.NOT_LIKE_PATTERN
    };

    private static final Set<ADP_SoqlCriteria.ComparisonOperator> MULTI_SELECT_CHECKS = new Set<ADP_SoqlCriteria.ComparisonOperator>{
        ADP_SoqlCriteria.ComparisonOperator.INCLUDES_ANY,
        ADP_SoqlCriteria.ComparisonOperator.EXCLUDES_ANY
    };

    private static final Set<ADP_SoqlCriteria.ComparisonOperator> SUBQUERY_CHECKS = new Set<ADP_SoqlCriteria.ComparisonOperator>{
        ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY,
        ADP_SoqlCriteria.ComparisonOperator.NOT_IN_SUBQUERY
    };

    /** Which comparisons each family of field allows. */
    private static final Map<FilterDataType, Set<ADP_SoqlCriteria.ComparisonOperator>> ALLOWED_COMPARISONS =
        buildAllowedComparisons();

    /** Which kinds of value each family of field accepts. */
    private static final Map<FilterDataType, Set<ADP_SoqlCriteria.ValueKind>> ALLOWED_VALUE_KINDS =
        new Map<FilterDataType, Set<ADP_SoqlCriteria.ValueKind>>{
            FilterDataType.TEXT => new Set<ADP_SoqlCriteria.ValueKind>{ ADP_SoqlCriteria.ValueKind.TEXT_VALUE },
            FilterDataType.PICKLIST => new Set<ADP_SoqlCriteria.ValueKind>{ ADP_SoqlCriteria.ValueKind.TEXT_VALUE },
            FilterDataType.MULTI_PICKLIST => new Set<ADP_SoqlCriteria.ValueKind>{ ADP_SoqlCriteria.ValueKind.TEXT_VALUE },
            FilterDataType.ID_LIKE => new Set<ADP_SoqlCriteria.ValueKind>{ ADP_SoqlCriteria.ValueKind.TEXT_VALUE },
            FilterDataType.NUMERIC => new Set<ADP_SoqlCriteria.ValueKind>{ ADP_SoqlCriteria.ValueKind.NUMBER_VALUE },
            FilterDataType.DISTANCE => new Set<ADP_SoqlCriteria.ValueKind>{ ADP_SoqlCriteria.ValueKind.NUMBER_VALUE },
            FilterDataType.BOOLEAN_FLAG => new Set<ADP_SoqlCriteria.ValueKind>{ ADP_SoqlCriteria.ValueKind.BOOLEAN_VALUE },
            FilterDataType.DATE_ONLY => new Set<ADP_SoqlCriteria.ValueKind>{
                ADP_SoqlCriteria.ValueKind.DATE_VALUE, ADP_SoqlCriteria.ValueKind.DATE_LITERAL
            },
            FilterDataType.DATE_TIME => new Set<ADP_SoqlCriteria.ValueKind>{
                ADP_SoqlCriteria.ValueKind.DATETIME_VALUE, ADP_SoqlCriteria.ValueKind.DATE_LITERAL
            }
        };

    // ---------------------------------------------------------------------------
    // Public rules
    // ---------------------------------------------------------------------------

    /**
     * Works out which family a field falls into for filtering, after any special handling.
     * @param fieldType The field's type from Salesforce.
     * @param fieldFunction The special handling chosen for the field (NONE for none).
     * @return The family, or UNSUPPORTED when the handling does not fit the field or the field cannot be filtered here.
     */
    public static FilterDataType classify(Schema.DisplayType fieldType, ADP_SoqlCriteria.FilterFunction fieldFunction) {
        ADP_SoqlCriteria.FilterFunction chosen = fieldFunction ?? ADP_SoqlCriteria.FilterFunction.NONE;
        FilterDataType result;
        switch on chosen {
            when NONE {
                result = classifyPlain(fieldType);
            }
            when TO_LABEL {
                result = isPicklistFamily(fieldType) ? classifyPlain(fieldType) : FilterDataType.UNSUPPORTED;
            }
            when CONVERT_CURRENCY {
                result = fieldType == Schema.DisplayType.CURRENCY ? FilterDataType.NUMERIC : FilterDataType.UNSUPPORTED;
            }
            when DISTANCE {
                result = fieldType == Schema.DisplayType.LOCATION ? FilterDataType.DISTANCE : FilterDataType.UNSUPPORTED;
            }
            when DAY_ONLY {
                result = fieldType == Schema.DisplayType.DATETIME ? FilterDataType.DATE_ONLY : FilterDataType.UNSUPPORTED;
            }
            when HOUR_IN_DAY {
                result = fieldType == Schema.DisplayType.DATETIME ? FilterDataType.NUMERIC : FilterDataType.UNSUPPORTED;
            }
            when else {
                // The remaining choices are date parts (month, quarter, year, week...) that work on dates and date-times.
                Boolean isDateField = fieldType == Schema.DisplayType.DATE || fieldType == Schema.DisplayType.DATETIME;
                result = isDateField ? FilterDataType.NUMERIC : FilterDataType.UNSUPPORTED;
            }
        }
        return result;
    }

    /**
     * Says whether a comparison is allowed for a family of field.
     * @param dataType The family from classify().
     * @param comparison The comparison chosen.
     * @return True when Salesforce allows it for that kind of field.
     */
    public static Boolean isComparisonAllowed(FilterDataType dataType, ADP_SoqlCriteria.ComparisonOperator comparison) {
        Set<ADP_SoqlCriteria.ComparisonOperator> allowed = ALLOWED_COMPARISONS.get(dataType);
        return allowed != null && allowed.contains(comparison);
    }

    /**
     * Says whether a kind of value fits a family of field.
     * @param dataType The family from classify().
     * @param valueKind The kind of value entered.
     * @return True when that kind of value fits.
     */
    public static Boolean isValueKindAllowed(FilterDataType dataType, ADP_SoqlCriteria.ValueKind valueKind) {
        Set<ADP_SoqlCriteria.ValueKind> allowed = ALLOWED_VALUE_KINDS.get(dataType);
        return allowed != null && allowed.contains(valueKind);
    }

    /**
     * Says whether the special handling chosen for a field in the SELECT list fits the field.
     * @param fieldType The field's type from Salesforce.
     * @param fieldFunction The special handling chosen (NONE for none).
     * @return True when it fits.
     */
    public static Boolean isSelectFunctionAllowed(Schema.DisplayType fieldType, ADP_SoqlCriteria.SelectFunction fieldFunction) {
        ADP_SoqlCriteria.SelectFunction chosen = fieldFunction ?? ADP_SoqlCriteria.SelectFunction.NONE;
        Boolean result;
        switch on chosen {
            when TO_LABEL {
                result = isPicklistFamily(fieldType);
            }
            when CONVERT_CURRENCY {
                result = fieldType == Schema.DisplayType.CURRENCY;
            }
            when FORMAT {
                result = FORMAT_TYPES.contains(fieldType);
            }
            when else {
                result = true;
            }
        }
        return result;
    }

    /**
     * Lists the comparisons a family of field allows, in a steady, sensible order.
     * @param dataType The family from classify().
     * @return The allowed comparisons (empty for UNSUPPORTED).
     */
    public static List<ADP_SoqlCriteria.ComparisonOperator> allowedComparisons(FilterDataType dataType) {
        List<ADP_SoqlCriteria.ComparisonOperator> result = new List<ADP_SoqlCriteria.ComparisonOperator>();
        for (ADP_SoqlCriteria.ComparisonOperator comparison : ADP_SoqlCriteria.ComparisonOperator.values()) {
            if (isComparisonAllowed(dataType, comparison)) {
                result.add(comparison);
            }
        }
        return result;
    }

    /**
     * Lists the kinds of value a family of field accepts.
     * @param dataType The family from classify().
     * @return The accepted kinds of value (empty for UNSUPPORTED).
     */
    public static List<ADP_SoqlCriteria.ValueKind> allowedValueKinds(FilterDataType dataType) {
        List<ADP_SoqlCriteria.ValueKind> result = new List<ADP_SoqlCriteria.ValueKind>();
        for (ADP_SoqlCriteria.ValueKind valueKind : ADP_SoqlCriteria.ValueKind.values()) {
            if (isValueKindAllowed(dataType, valueKind)) {
                result.add(valueKind);
            }
        }
        return result;
    }

    /**
     * Lists the special handling choices that fit a field type when filtering. NONE always comes first
     * (when the field can be filtered at all).
     * @param fieldType The field's type from Salesforce.
     * @return The choices that fit; empty when the field type cannot be filtered in any way.
     */
    public static List<ADP_SoqlCriteria.FilterFunction> allowedFilterFunctions(Schema.DisplayType fieldType) {
        List<ADP_SoqlCriteria.FilterFunction> result = new List<ADP_SoqlCriteria.FilterFunction>();
        for (ADP_SoqlCriteria.FilterFunction fieldFunction : ADP_SoqlCriteria.FilterFunction.values()) {
            if (classify(fieldType, fieldFunction) != FilterDataType.UNSUPPORTED) {
                result.add(fieldFunction);
            }
        }
        return result;
    }

    /**
     * Lists the special handling choices that fit a field type in the SELECT list. NONE always comes first.
     * @param fieldType The field's type from Salesforce.
     * @return The choices that fit.
     */
    public static List<ADP_SoqlCriteria.SelectFunction> allowedSelectFunctions(Schema.DisplayType fieldType) {
        List<ADP_SoqlCriteria.SelectFunction> result = new List<ADP_SoqlCriteria.SelectFunction>();
        for (ADP_SoqlCriteria.SelectFunction fieldFunction : ADP_SoqlCriteria.SelectFunction.values()) {
            if (isSelectFunctionAllowed(fieldType, fieldFunction)) {
                result.add(fieldFunction);
            }
        }
        return result;
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    private static FilterDataType classifyPlain(Schema.DisplayType fieldType) {
        FilterDataType result = FilterDataType.UNSUPPORTED;
        if (TEXT_TYPES.contains(fieldType)) {
            result = FilterDataType.TEXT;
        } else if (PICKLIST_TYPES.contains(fieldType)) {
            result = FilterDataType.PICKLIST;
        } else if (fieldType == Schema.DisplayType.MULTIPICKLIST) {
            result = FilterDataType.MULTI_PICKLIST;
        } else if (NUMBER_TYPES.contains(fieldType)) {
            result = FilterDataType.NUMERIC;
        } else if (fieldType == Schema.DisplayType.BOOLEAN) {
            result = FilterDataType.BOOLEAN_FLAG;
        } else if (fieldType == Schema.DisplayType.DATE) {
            result = FilterDataType.DATE_ONLY;
        } else if (fieldType == Schema.DisplayType.DATETIME) {
            result = FilterDataType.DATE_TIME;
        } else if (ID_TYPES.contains(fieldType)) {
            result = FilterDataType.ID_LIKE;
        }
        return result;
    }

    private static Boolean isPicklistFamily(Schema.DisplayType fieldType) {
        return PICKLIST_TYPES.contains(fieldType) || fieldType == Schema.DisplayType.MULTIPICKLIST;
    }

    private static Map<FilterDataType, Set<ADP_SoqlCriteria.ComparisonOperator>> buildAllowedComparisons() {
        Map<FilterDataType, Set<ADP_SoqlCriteria.ComparisonOperator>> result =
            new Map<FilterDataType, Set<ADP_SoqlCriteria.ComparisonOperator>>();
        result.put(FilterDataType.TEXT, combine(new List<Set<ADP_SoqlCriteria.ComparisonOperator>>{
            EQUALITY, RELATIONAL, LISTS, NULL_CHECKS, BLANK_CHECKS, PATTERNS
        }));
        result.put(FilterDataType.PICKLIST, combine(new List<Set<ADP_SoqlCriteria.ComparisonOperator>>{
            EQUALITY, LISTS, NULL_CHECKS, BLANK_CHECKS
        }));
        result.put(FilterDataType.MULTI_PICKLIST, combine(new List<Set<ADP_SoqlCriteria.ComparisonOperator>>{
            EQUALITY, NULL_CHECKS, MULTI_SELECT_CHECKS
        }));
        result.put(FilterDataType.NUMERIC, combine(new List<Set<ADP_SoqlCriteria.ComparisonOperator>>{
            EQUALITY, RELATIONAL, LISTS, NULL_CHECKS
        }));
        result.put(FilterDataType.BOOLEAN_FLAG, combine(new List<Set<ADP_SoqlCriteria.ComparisonOperator>>{ EQUALITY }));
        result.put(FilterDataType.DATE_ONLY, combine(new List<Set<ADP_SoqlCriteria.ComparisonOperator>>{
            EQUALITY, RELATIONAL, LISTS, NULL_CHECKS
        }));
        result.put(FilterDataType.DATE_TIME, combine(new List<Set<ADP_SoqlCriteria.ComparisonOperator>>{
            EQUALITY, RELATIONAL, LISTS, NULL_CHECKS
        }));
        result.put(FilterDataType.ID_LIKE, combine(new List<Set<ADP_SoqlCriteria.ComparisonOperator>>{
            EQUALITY, LISTS, NULL_CHECKS, SUBQUERY_CHECKS
        }));
        result.put(FilterDataType.DISTANCE, combine(new List<Set<ADP_SoqlCriteria.ComparisonOperator>>{ RELATIONAL }));
        return result;
    }

    private static Set<ADP_SoqlCriteria.ComparisonOperator> combine(List<Set<ADP_SoqlCriteria.ComparisonOperator>> families) {
        Set<ADP_SoqlCriteria.ComparisonOperator> result = new Set<ADP_SoqlCriteria.ComparisonOperator>();
        for (Set<ADP_SoqlCriteria.ComparisonOperator> family : families) {
            result.addAll(family);
        }
        return result;
    }
}