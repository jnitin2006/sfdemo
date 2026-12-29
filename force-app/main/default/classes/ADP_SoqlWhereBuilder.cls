/**
 * Builds the filter part of a query (the WHERE part), including nested AND / OR / NOT groups.
 *
 * Why it exists: it does one job only: turn a group of filters into SOQL text. Values are
 * always formatted by ADP_SoqlValueFormatter and names are always checked by
 * ADP_SoqlIdentifiers, so this class never writes anything unchecked into the query.
 *
 * Brackets are added only where they change the meaning, so the result stays easy to read.
 *
 * !Tested-By: ADP_SoqlWhereBuilderTest
 */
public with sharing class ADP_SoqlWhereBuilder {

    /** Comparisons that are written as a simple symbol between the field and one value. */
    private static final Map<ADP_SoqlCriteria.ComparisonOperator, String> SIMPLE_SYMBOLS =
        new Map<ADP_SoqlCriteria.ComparisonOperator, String>{
            ADP_SoqlCriteria.ComparisonOperator.EQUALS => '=',
            ADP_SoqlCriteria.ComparisonOperator.NOT_EQUALS => '!=',
            ADP_SoqlCriteria.ComparisonOperator.LESS_THAN => '<',
            ADP_SoqlCriteria.ComparisonOperator.LESS_OR_EQUAL => '<=',
            ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN => '>',
            ADP_SoqlCriteria.ComparisonOperator.GREATER_OR_EQUAL => '>='
        };

    /** Comparisons that make sense for a distance (a number being compared with a number). */
    private static final Set<ADP_SoqlCriteria.ComparisonOperator> DISTANCE_COMPARISONS =
        new Set<ADP_SoqlCriteria.ComparisonOperator>{
            ADP_SoqlCriteria.ComparisonOperator.LESS_THAN,
            ADP_SoqlCriteria.ComparisonOperator.LESS_OR_EQUAL,
            ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN,
            ADP_SoqlCriteria.ComparisonOperator.GREATER_OR_EQUAL
        };

    /**
     * Builds the filter text (without the word WHERE).
     * @param filter The top-level filter group. May be empty or null.
     * @return The filter text; empty when there are no filters.
     * @throws ADP_SoqlException when a filter is unfinished, invalid, or groups are nested too deeply.
     */
    public static String build(ADP_SoqlCriteria.FilterGroup filter) {
        return buildGroup(filter, true, false, 0);
    }

    // ---------------------------------------------------------------------------
    // Groups
    // ---------------------------------------------------------------------------

    /**
     * Builds one group, calling itself for smaller groups inside it.
     * @param isTopLevel True for the outermost group (it never needs brackets on its own).
     * @param insideSubquery True when this group belongs to an "IN (another query)" filter.
     * @param depth How many groups deep we are, to stop runaway nesting.
     */
    private static String buildGroup(
        ADP_SoqlCriteria.FilterGroup filterGroup, Boolean isTopLevel, Boolean insideSubquery, Integer depth
    ) {
        if (filterGroup == null) {
            return '';
        }
        if (depth > ADP_SoqlConstants.MAX_FILTER_NESTING) {
            throw new ADP_SoqlException(
                'Filter groups are nested more than ' + ADP_SoqlConstants.MAX_FILTER_NESTING
                + ' levels deep. Simplify the filters.'
            );
        }

        List<String> parts = new List<String>();
        for (ADP_SoqlCriteria.FilterCondition condition : filterGroup.conditions ?? new List<ADP_SoqlCriteria.FilterCondition>()) {
            parts.add(buildCondition(condition, insideSubquery));
        }
        for (ADP_SoqlCriteria.FilterGroup innerGroup : filterGroup.groups ?? new List<ADP_SoqlCriteria.FilterGroup>()) {
            String innerText = buildGroup(innerGroup, false, insideSubquery, depth + 1);
            if (String.isNotBlank(innerText)) {
                parts.add(innerText);
            }
        }
        if (parts.isEmpty()) {
            return '';
        }

        String joiner = filterGroup.combineWith == ADP_SoqlCriteria.LogicalOperator.ANY_OF ? ' OR ' : ' AND ';
        String joined = String.join(parts, joiner);

        if (filterGroup.isNegated == true) {
            return 'NOT (' + joined + ')';
        }
        return (parts.size() > 1 && !isTopLevel) ? '(' + joined + ')' : joined;
    }

    // ---------------------------------------------------------------------------
    // Single filters
    // ---------------------------------------------------------------------------

    private static String buildCondition(ADP_SoqlCriteria.FilterCondition condition, Boolean insideSubquery) {
        if (condition == null || condition.comparison == null) {
            throw new ADP_SoqlException(ADP_SoqlConstants.UNFINISHED_FILTER_MESSAGE);
        }
        ADP_SoqlCriteria.ComparisonOperator comparison = condition.comparison;
        String leftSide = buildLeftSide(condition);

        if (condition.fieldFunction == ADP_SoqlCriteria.FilterFunction.DISTANCE) {
            requireDistanceRules(condition);
        }

        if (SIMPLE_SYMBOLS.containsKey(comparison)) {
            return leftSide + ' ' + SIMPLE_SYMBOLS.get(comparison) + ' ' + ADP_SoqlValueFormatter.format(singleValue(condition));
        }

        String result;
        switch on comparison {
            when LIKE_PATTERN {
                result = leftSide + ' LIKE ' + ADP_SoqlValueFormatter.formatText(singleValue(condition));
            }
            when NOT_LIKE_PATTERN {
                result = '(NOT ' + leftSide + ' LIKE ' + ADP_SoqlValueFormatter.formatText(singleValue(condition)) + ')';
            }
            when IN_LIST {
                result = leftSide + ' IN ' + ADP_SoqlValueFormatter.formatList(condition.values);
            }
            when NOT_IN_LIST {
                result = leftSide + ' NOT IN ' + ADP_SoqlValueFormatter.formatList(condition.values);
            }
            when INCLUDES_ANY {
                result = leftSide + ' INCLUDES ' + ADP_SoqlValueFormatter.formatTextList(condition.values);
            }
            when EXCLUDES_ANY {
                result = leftSide + ' EXCLUDES ' + ADP_SoqlValueFormatter.formatTextList(condition.values);
            }
            when IS_NULL {
                result = leftSide + ' = null';
            }
            when IS_NOT_NULL {
                result = leftSide + ' != null';
            }
            when IS_BLANK {
                result = leftSide + ' = \'\'';
            }
            when IS_NOT_BLANK {
                result = leftSide + ' != \'\'';
            }
            when IN_SUBQUERY {
                result = leftSide + ' IN ' + buildSubquery(condition, insideSubquery);
            }
            when NOT_IN_SUBQUERY {
                result = leftSide + ' NOT IN ' + buildSubquery(condition, insideSubquery);
            }
            when else {
                throw new ADP_SoqlException('A filter uses a comparison that is not supported. Pick another one.');
            }
        }
        return result;
    }

    /** Builds the field side of a filter, with its special handling (toLabel, date part, distance) if any. */
    private static String buildLeftSide(ADP_SoqlCriteria.FilterCondition condition) {
        String path = ADP_SoqlIdentifiers.requireFieldPath(condition.fieldPath, 'field to filter on');
        ADP_SoqlCriteria.FilterFunction fieldFunction = condition.fieldFunction ?? ADP_SoqlCriteria.FilterFunction.NONE;

        String result;
        switch on fieldFunction {
            when NONE {
                result = path;
            }
            when TO_LABEL {
                result = 'toLabel(' + path + ')';
            }
            when CONVERT_CURRENCY {
                result = 'convertCurrency(' + path + ')';
            }
            when DISTANCE {
                result = buildDistance(path, condition);
            }
            when else {
                // The remaining choices are date parts whose names match Salesforce exactly, e.g. CALENDAR_YEAR(CreatedDate).
                result = fieldFunction.name() + '(' + path + ')';
            }
        }
        return result;
    }

    private static String buildDistance(String path, ADP_SoqlCriteria.FilterCondition condition) {
        if (condition.latitude == null || condition.longitude == null
            || condition.latitude < -90 || condition.latitude > 90
            || condition.longitude < -180 || condition.longitude > 180) {
            throw new ADP_SoqlException(
                'The location needs a latitude between -90 and 90 and a longitude between -180 and 180.'
            );
        }
        String unit = condition.unitOfDistance == ADP_SoqlCriteria.DistanceUnit.KILOMETERS ? 'km' : 'mi';
        return 'DISTANCE(' + path + ', GEOLOCATION(' + condition.latitude.toPlainString() + ','
            + condition.longitude.toPlainString() + '), \'' + unit + '\')';
    }

    /** A distance filter must compare with one number using <, <=, > or >=. */
    private static void requireDistanceRules(ADP_SoqlCriteria.FilterCondition condition) {
        ADP_SoqlCriteria.FilterValue value = singleValue(condition);
        if (!DISTANCE_COMPARISONS.contains(condition.comparison)
            || value.kind != ADP_SoqlCriteria.ValueKind.NUMBER_VALUE) {
            throw new ADP_SoqlException(
                'A distance filter must compare with a number using less than or greater than.'
            );
        }
    }

    /** Returns the one value of a filter that needs exactly one. */
    private static ADP_SoqlCriteria.FilterValue singleValue(ADP_SoqlCriteria.FilterCondition condition) {
        List<ADP_SoqlCriteria.FilterValue> values = condition.values ?? new List<ADP_SoqlCriteria.FilterValue>();
        if (values.size() != 1) {
            throw new ADP_SoqlException('This filter needs exactly one value. Fix the value or remove the filter.');
        }
        return values[0];
    }

    /** Builds "(SELECT field FROM Object WHERE ...)" for the "found by another query" filters. */
    private static String buildSubquery(ADP_SoqlCriteria.FilterCondition condition, Boolean insideSubquery) {
        if (insideSubquery) {
            throw new ADP_SoqlException(
                'A "found by another query" filter cannot sit inside another one. Salesforce does not allow this.'
            );
        }
        ADP_SoqlCriteria.SubqueryFilter subquery = condition.subquery;
        if (subquery == null) {
            throw new ADP_SoqlException('A "found by another query" filter is missing its query. Complete it or remove it.');
        }
        String selectField = ADP_SoqlIdentifiers.requireName(subquery.selectFieldName, 'field returned by the other query');
        String fromObject = ADP_SoqlIdentifiers.requireName(subquery.fromObject, 'object of the other query');
        String innerFilter = buildGroup(subquery.filter, true, true, 0);

        return '(SELECT ' + selectField + ' FROM ' + fromObject
            + (String.isBlank(innerFilter) ? '' : ' WHERE ' + innerFilter) + ')';
    }
}