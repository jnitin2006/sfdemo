/**
 * Builds the finished SOQL text from a saved recipe (ADP_SoqlCriteria).
 *
 * Why it exists: this is the single place where the pieces (SELECT, child queries,
 * FROM, WHERE, ORDER BY) are put together. Each piece is built by its own small class;
 * this class only assembles them. The same assembly is used for the main query and for
 * every child query, so nothing is written twice.
 *
 * The result never contains LIMIT; any LIMIT used while checking a query is added
 * later by the checking code and is never saved.
 *
 * !Tested-By: ADP_SoqlGeneratorTest
 */
public with sharing class ADP_SoqlGenerator {

    /**
     * Builds the full query text.
     * @param criteria The saved recipe.
     * @return The SOQL text, for example "SELECT Name FROM Account WHERE Industry = 'Tech'".
     * @throws ADP_SoqlException when the recipe is incomplete or breaks a Salesforce rule.
     */
    public static String generate(ADP_SoqlCriteria criteria) {
        if (criteria == null) {
            throw new ADP_SoqlException('There is no query to build. Open SOQL Studio and build the query again.');
        }
        String baseObject = ADP_SoqlIdentifiers.requireName(criteria.baseObject, 'object');

        List<String> selectParts = ADP_SoqlSelectBuilder.buildItems(criteria.selection);
        selectParts.addAll(buildChildQueries(criteria.childQueries));
        if (selectParts.isEmpty()) {
            throw new ADP_SoqlException('Pick at least one field (or one child list) to show in the results.');
        }

        return assemble(selectParts, baseObject, criteria.filter, criteria.orderBy);
    }

    /**
     * Builds a query that only counts the records the recipe finds (no fields, no child lists, no sort).
     * @param criteria The saved recipe.
     * @return For example "SELECT COUNT() FROM Account WHERE Industry = 'Tech'".
     * @throws ADP_SoqlException when the recipe is incomplete or breaks a Salesforce rule.
     */
    public static String generateCount(ADP_SoqlCriteria criteria) {
        if (criteria == null) {
            throw new ADP_SoqlException('There is no query to build. Open SOQL Studio and build the query again.');
        }
        String baseObject = ADP_SoqlIdentifiers.requireName(criteria.baseObject, 'object');
        String filterText = ADP_SoqlWhereBuilder.build(criteria.filter);

        String query = 'SELECT COUNT() FROM ' + baseObject;
        if (String.isNotBlank(filterText)) {
            query += ' WHERE ' + filterText;
        }
        return query;
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    /** Builds each child query as "(SELECT ... FROM Relationship ...)". */
    private static List<String> buildChildQueries(List<ADP_SoqlCriteria.ChildQuery> childQueries) {
        List<String> results = new List<String>();
        if (childQueries == null) {
            return results;
        }
        if (childQueries.size() > ADP_SoqlConstants.MAX_CHILD_QUERIES) {
            throw new ADP_SoqlException(
                'A query can include at most ' + ADP_SoqlConstants.MAX_CHILD_QUERIES
                + ' child lists. Remove some child lists.'
            );
        }
        for (ADP_SoqlCriteria.ChildQuery child : childQueries) {
            String relationship = ADP_SoqlIdentifiers.requireName(child?.relationshipName, 'child list');
            List<String> childSelect = ADP_SoqlSelectBuilder.buildItems(child.selection);
            if (childSelect.isEmpty()) {
                throw new ADP_SoqlException('Pick at least one field for the child list ' + relationship + '.');
            }
            results.add('(' + assemble(childSelect, relationship, child.filter, child.orderBy) + ')');
        }
        return results;
    }

    /** Puts SELECT, FROM, WHERE and ORDER BY together. Used for the main query and child queries alike. */
    private static String assemble(
        List<String> selectParts, String fromName,
        ADP_SoqlCriteria.FilterGroup filter, List<ADP_SoqlCriteria.OrderByItem> orderBy
    ) {
        String filterText = ADP_SoqlWhereBuilder.build(filter);
        String orderByText = ADP_SoqlOrderByBuilder.build(orderBy);

        String query = 'SELECT ' + String.join(selectParts, ', ') + ' FROM ' + fromName;
        if (String.isNotBlank(filterText)) {
            query += ' WHERE ' + filterText;
        }
        if (String.isNotBlank(orderByText)) {
            query += ' ORDER BY ' + orderByText;
        }
        return query;
    }
}