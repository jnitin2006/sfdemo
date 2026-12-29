/**
 * Checks a whole saved recipe against the org's real objects and fields.
 *
 * Why it exists: before a dataset is saved, we must be sure the query makes sense for this org
 * and for the person saving it. This class checks the object, the fields to show, the child lists
 * and the sort order; the filters are checked by ADP_SoqlFilterValidator. The same checks are used
 * for the main query and for every child query, so nothing is written twice.
 *
 * It throws on the first problem, with a message in plain words saying what to fix.
 *
 * !Tested-By: ADP_SoqlValidatorTest
 */
public with sharing class ADP_SoqlValidator {

    /**
     * Checks the recipe.
     * @param criteria The recipe to check.
     * @throws ADP_SoqlException describing the first problem found.
     */
    public static void validate(ADP_SoqlCriteria criteria) {
        if (criteria == null) {
            throw new ADP_SoqlException('There is no query to check. Open SOQL Studio and build the query first.');
        }
        Schema.DescribeSObjectResult baseObject = ADP_SchemaService.getObject(criteria.baseObject);
        validateQueryParts(baseObject, criteria.selection, criteria.filter, criteria.orderBy);

        for (ADP_SoqlCriteria.ChildQuery child : criteria.childQueries ?? new List<ADP_SoqlCriteria.ChildQuery>()) {
            ADP_SoqlIdentifiers.requireName(child?.relationshipName, 'child list');
            Schema.DescribeSObjectResult childObject = ADP_SchemaService.getChildObject(baseObject, child.relationshipName);
            validateQueryParts(childObject, child.selection, child.filter, child.orderBy);
        }
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    /** Checks the fields to show, the filters and the sort order for one object (main or child). */
    private static void validateQueryParts(
        Schema.DescribeSObjectResult startObject, ADP_SoqlCriteria.Selection selection,
        ADP_SoqlCriteria.FilterGroup filterGroup, List<ADP_SoqlCriteria.OrderByItem> orderBy
    ) {
        validateSelection(startObject, selection);
        ADP_SoqlFilterValidator.validate(startObject, filterGroup);
        validateOrderBy(startObject, orderBy);
    }

    private static void validateSelection(Schema.DescribeSObjectResult startObject, ADP_SoqlCriteria.Selection selection) {
        if (selection == null) {
            return;
        }
        for (ADP_SoqlCriteria.SelectItem item : selection.fields ?? new List<ADP_SoqlCriteria.SelectItem>()) {
            ADP_SoqlIdentifiers.requireFieldPath(item?.fieldPath, 'field to show');
            ADP_SchemaService.FieldInfo info = ADP_SchemaService.resolveField(startObject, item.fieldPath);
            if (!ADP_SoqlFieldRules.isSelectFunctionAllowed(info.field.getType(), item.fieldFunction)) {
                throw new ADP_SoqlException(
                    'The special handling chosen for ' + item.fieldPath + ' does not fit that field. Remove it or pick another field.'
                );
            }
        }
    }

    private static void validateOrderBy(Schema.DescribeSObjectResult startObject, List<ADP_SoqlCriteria.OrderByItem> orderBy) {
        for (ADP_SoqlCriteria.OrderByItem item : orderBy ?? new List<ADP_SoqlCriteria.OrderByItem>()) {
            ADP_SoqlIdentifiers.requireFieldPath(item?.fieldPath, 'field to sort by');
            ADP_SchemaService.FieldInfo info = ADP_SchemaService.resolveField(startObject, item.fieldPath);
            if (!info.field.isSortable()) {
                throw new ADP_SoqlException(
                    'The field ' + item.fieldPath + ' cannot be used to sort (Salesforce does not allow it). Pick another field.'
                );
            }
        }
    }
}