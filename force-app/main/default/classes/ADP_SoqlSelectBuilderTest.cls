/** Tests for ADP_SoqlSelectBuilder: the list of things to show. */
@IsTest
private class ADP_SoqlSelectBuilderTest {

    @IsTest
    static void buildsPlainAndParentFields() {
        List<String> items = ADP_SoqlSelectBuilder.buildItems(
            ADP_SoqlTestData.selectionOf(new List<String>{ 'Name', 'Owner.Name', 'Custom__r.Field__c' })
        );
        Assert.areEqual(new List<String>{ 'Name', 'Owner.Name', 'Custom__r.Field__c' }, items);
    }

    @IsTest
    static void emptyOrMissingSelectionGivesNoItems() {
        Assert.isTrue(ADP_SoqlSelectBuilder.buildItems(null).isEmpty());
        Assert.isTrue(ADP_SoqlSelectBuilder.buildItems(new ADP_SoqlCriteria.Selection()).isEmpty());
        ADP_SoqlCriteria.Selection withNulls = new ADP_SoqlCriteria.Selection();
        withNulls.fields = null;
        Assert.isTrue(ADP_SoqlSelectBuilder.buildItems(withNulls).isEmpty());
    }

    @IsTest
    static void appliesFieldFunctions() {
        ADP_SoqlCriteria.Selection selection = new ADP_SoqlCriteria.Selection();
        selection.fields.add(item('Status', ADP_SoqlCriteria.SelectFunction.TO_LABEL));
        selection.fields.add(item('Amount', ADP_SoqlCriteria.SelectFunction.CONVERT_CURRENCY));
        selection.fields.add(item('CloseDate', ADP_SoqlCriteria.SelectFunction.FORMAT));
        selection.fields.add(item('Status', ADP_SoqlCriteria.SelectFunction.NONE));

        Assert.areEqual(
            new List<String>{ 'toLabel(Status)', 'convertCurrency(Amount)', 'FORMAT(CloseDate)', 'Status' },
            ADP_SoqlSelectBuilder.buildItems(selection)
        );
    }

    @IsTest
    static void rejectsDuplicatesAndBadNames() {
        ADP_SoqlCriteria.Selection duplicate = ADP_SoqlTestData.selectionOf(new List<String>{ 'Name', 'name' });
        assertRejected(duplicate, 'chosen more than once');
        assertRejected(ADP_SoqlTestData.selectionOf(new List<String>{ 'Name; DROP' }), 'field to show is missing or not valid');
        assertRejected(ADP_SoqlTestData.selectionOf(new List<String>{ null }), 'field to show is missing or not valid');
    }

    private static ADP_SoqlCriteria.SelectItem item(String path, ADP_SoqlCriteria.SelectFunction fieldFunction) {
        ADP_SoqlCriteria.SelectItem result = new ADP_SoqlCriteria.SelectItem();
        result.fieldPath = path;
        result.fieldFunction = fieldFunction;
        return result;
    }

    private static void assertRejected(ADP_SoqlCriteria.Selection selection, String expectedText) {
        try {
            ADP_SoqlSelectBuilder.buildItems(selection);
            Assert.fail('Expected a rejection containing: ' + expectedText);
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, expectedText);
        }
    }
}