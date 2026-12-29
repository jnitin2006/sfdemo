/**
 * Checks the filters (WHERE part) of a saved recipe against the org's real objects and fields.
 *
 * Why it exists: the generator only checks that names are plain and values are well formed.
 * This class checks that the filters make sense in this org: the field exists and is visible,
 * it can be filtered, the comparison fits its type, and the values fit too.
 * It does one job only: it walks the filters and complains about the first problem.
 *
 * !Tested-By: ADP_SoqlFilterValidatorTest
 */
public with sharing class ADP_SoqlFilterValidator {

    /** Comparisons that do not use typed values (they use none, or use a subquery). */
    private static final Set<ADP_SoqlCriteria.ComparisonOperator> COMPARISONS_WITHOUT_VALUES =
        new Set<ADP_SoqlCriteria.ComparisonOperator>{
            ADP_SoqlCriteria.ComparisonOperator.IS_NULL,
            ADP_SoqlCriteria.ComparisonOperator.IS_NOT_NULL,
            ADP_SoqlCriteria.ComparisonOperator.IS_BLANK,
            ADP_SoqlCriteria.ComparisonOperator.IS_NOT_BLANK,
            ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY,
            ADP_SoqlCriteria.ComparisonOperator.NOT_IN_SUBQUERY
        };

    /**
     * Checks a group of filters, including the groups inside it.
     * @param startObject The object the filter field names start from.
     * @param filterGroup The group to check. May be empty or null.
     * @throws ADP_SoqlException describing the first problem found.
     */
    public static void validate(Schema.DescribeSObjectResult startObject, ADP_SoqlCriteria.FilterGroup filterGroup) {
        if (filterGroup == null) {
            return;
        }
        for (ADP_SoqlCriteria.FilterCondition condition : filterGroup.conditions ?? new List<ADP_SoqlCriteria.FilterCondition>()) {
            validateCondition(startObject, condition);
        }
        for (ADP_SoqlCriteria.FilterGroup nestedGroup : filterGroup.groups ?? new List<ADP_SoqlCriteria.FilterGroup>()) {
            validate(startObject, nestedGroup);
        }
    }

    // ---------------------------------------------------------------------------
    // Single filters
    // ---------------------------------------------------------------------------

    private static void validateCondition(Schema.DescribeSObjectResult startObject, ADP_SoqlCriteria.FilterCondition condition) {
        if (condition == null || condition.comparison == null) {
            throw new ADP_SoqlException(ADP_SoqlConstants.UNFINISHED_FILTER_MESSAGE);
        }
        ADP_SoqlIdentifiers.requireFieldPath(condition.fieldPath, 'field to filter on');
        ADP_SchemaService.FieldInfo info = ADP_SchemaService.resolveField(startObject, condition.fieldPath);

        if (!info.field.isFilterable()) {
            throw new ADP_SoqlException(
                'The field ' + condition.fieldPath + ' cannot be used to filter records (Salesforce does not allow it). Pick another field.'
            );
        }

        ADP_SoqlFieldRules.FilterDataType dataType = ADP_SoqlFieldRules.classify(info.field.getType(), condition.fieldFunction);
        if (dataType == ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED) {
            throw new ADP_SoqlException(
                'The field ' + condition.fieldPath + ' cannot be filtered this way. Pick another field, or remove the special handling you chose for it.'
            );
        }
        if (!ADP_SoqlFieldRules.isComparisonAllowed(dataType, condition.comparison)) {
            throw new ADP_SoqlException(
                'The comparison "' + describeComparison(condition.comparison) + '" cannot be used with the field '
                + condition.fieldPath + '. Pick another comparison.'
            );
        }

        if (!COMPARISONS_WITHOUT_VALUES.contains(condition.comparison)) {
            validateValues(condition, dataType);
        } else if (condition.comparison == ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY
            || condition.comparison == ADP_SoqlCriteria.ComparisonOperator.NOT_IN_SUBQUERY) {
            validateSubquery(condition);
        }
    }

    private static void validateValues(ADP_SoqlCriteria.FilterCondition condition, ADP_SoqlFieldRules.FilterDataType dataType) {
        for (ADP_SoqlCriteria.FilterValue value : condition.values ?? new List<ADP_SoqlCriteria.FilterValue>()) {
            if (value == null || value.kind == null || !ADP_SoqlFieldRules.isValueKindAllowed(dataType, value.kind)) {
                throw new ADP_SoqlException(
                    'The value entered for ' + condition.fieldPath
                    + ' does not fit that field. Use the matching input in SOQL Studio (for example the date picker for dates).'
                );
            }
        }
    }

    /** Checks an "IN (another query)" filter: the other object exists and returns Ids or links. */
    private static void validateSubquery(ADP_SoqlCriteria.FilterCondition condition) {
        ADP_SoqlCriteria.SubqueryFilter subquery = condition.subquery;
        if (subquery == null) {
            throw new ADP_SoqlException('A "found by another query" filter is missing its query. Complete it or remove it.');
        }
        Schema.DescribeSObjectResult subqueryObject = ADP_SchemaService.getObject(subquery.fromObject);
        ADP_SchemaService.FieldInfo returned = ADP_SchemaService.resolveField(subqueryObject, subquery.selectFieldName);

        ADP_SoqlFieldRules.FilterDataType returnedType =
            ADP_SoqlFieldRules.classify(returned.field.getType(), ADP_SoqlCriteria.FilterFunction.NONE);
        if (returnedType != ADP_SoqlFieldRules.FilterDataType.ID_LIKE) {
            throw new ADP_SoqlException(
                'The field returned by the other query (' + subquery.selectFieldName
                + ') must be an Id or a link to another record. Pick a different field.'
            );
        }
        validate(subqueryObject, subquery.filter);
    }

    /** Turns EQUALS_OR_SO into plain lower-case words, such as "less or equal". */
    private static String describeComparison(ADP_SoqlCriteria.ComparisonOperator comparison) {
        return comparison.name().replace('_', ' ').toLowerCase();
    }
}