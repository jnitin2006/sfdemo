/**
 * Builds the sort order (the ORDER BY part).
 *
 * Why it exists: it does one job only: turn sort rules into SOQL text.
 *
 * !Tested-By: ADP_SoqlOrderByBuilderTest
 */
public with sharing class ADP_SoqlOrderByBuilder {

    /**
     * Builds the sort text.
     * @param items The sort rules, in order. May be empty or null.
     * @return For example "Owner.Name DESC NULLS LAST, Name ASC"; empty when there are no rules.
     * @throws ADP_SoqlException when a field name is invalid.
     */
    public static String build(List<ADP_SoqlCriteria.OrderByItem> items) {
        List<String> parts = new List<String>();
        for (ADP_SoqlCriteria.OrderByItem item : items ?? new List<ADP_SoqlCriteria.OrderByItem>()) {
            String path = ADP_SoqlIdentifiers.requireFieldPath(item?.fieldPath, 'field to sort by');
            String part = path + (item.direction == ADP_SoqlCriteria.SortDirection.DESCENDING ? ' DESC' : ' ASC');
            if (item.nullHandling == ADP_SoqlCriteria.NullPlacement.NULLS_FIRST) {
                part += ' NULLS FIRST';
            } else if (item.nullHandling == ADP_SoqlCriteria.NullPlacement.NULLS_LAST) {
                part += ' NULLS LAST';
            }
            parts.add(part);
        }
        return String.join(parts, ', ');
    }
}