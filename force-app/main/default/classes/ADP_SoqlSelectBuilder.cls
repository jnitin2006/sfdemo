/**
 * Builds the list of things to show (the SELECT part), without the child queries.
 *
 * Why it exists: it does one job only: turn the chosen fields
 * into SOQL pieces. Child queries are put together by ADP_SoqlGenerator, because
 * they also need filters and sorting.
 *
 * !Tested-By: ADP_SoqlSelectBuilderTest
 */
public with sharing class ADP_SoqlSelectBuilder {

    /**
     * Builds the pieces of a SELECT list.
     * @param selection The chosen fields. May be empty or null.
     * @return One text piece per field (for example Name, toLabel(Status)); empty when nothing was chosen.
     * @throws ADP_SoqlException when a name is invalid or a field is chosen twice.
     */
    public static List<String> buildItems(ADP_SoqlCriteria.Selection selection) {
        List<String> items = new List<String>();
        if (selection == null) {
            return items;
        }

        Set<String> alreadyChosen = new Set<String>();
        for (ADP_SoqlCriteria.SelectItem item : selection.fields ?? new List<ADP_SoqlCriteria.SelectItem>()) {
            String path = ADP_SoqlIdentifiers.requireFieldPath(item?.fieldPath, 'field to show');
            ADP_SoqlCriteria.SelectFunction fieldFunction = item.fieldFunction ?? ADP_SoqlCriteria.SelectFunction.NONE;

            String key = (fieldFunction.name() + ':' + path).toLowerCase();
            if (!alreadyChosen.add(key)) {
                throw new ADP_SoqlException('The field ' + path + ' is chosen more than once. Remove the extra one.');
            }
            items.add(applyFunction(path, fieldFunction));
        }
        return items;
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    private static String applyFunction(String path, ADP_SoqlCriteria.SelectFunction fieldFunction) {
        String result;
        switch on fieldFunction {
            when TO_LABEL {
                result = 'toLabel(' + path + ')';
            }
            when CONVERT_CURRENCY {
                result = 'convertCurrency(' + path + ')';
            }
            when FORMAT {
                result = 'FORMAT(' + path + ')';
            }
            when else {
                result = path;
            }
        }
        return result;
    }
}