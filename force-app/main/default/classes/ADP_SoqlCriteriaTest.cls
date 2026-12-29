/** Tests for ADP_SoqlCriteria: saving to JSON and loading back must lose nothing. */
@IsTest
private class ADP_SoqlCriteriaTest {

    @IsTest
    static void savingAndLoadingKeepsEverything() {
        ADP_SoqlCriteria original = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Name', 'Owner.Name' });
        original.filter = ADP_SoqlTestData.filterGroup(ADP_SoqlCriteria.LogicalOperator.ANY_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Type', ADP_SoqlCriteria.ComparisonOperator.IN_LIST, new List<ADP_SoqlCriteria.FilterValue>{
                ADP_SoqlTestData.text('Customer'), ADP_SoqlTestData.text('Partner')
            }),
            ADP_SoqlTestData.condition('CreatedDate', ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN, ADP_SoqlTestData.dateWord('LAST_N_DAYS', 7))
        });
        original.filter.isNegated = true;
        original.orderBy = new List<ADP_SoqlCriteria.OrderByItem>{
            ADP_SoqlTestData.sortRule('Name', ADP_SoqlCriteria.SortDirection.DESCENDING, ADP_SoqlCriteria.NullPlacement.NULLS_FIRST)
        };
        ADP_SoqlCriteria.ChildQuery child = new ADP_SoqlCriteria.ChildQuery();
        child.relationshipName = 'Contacts';
        child.selection = ADP_SoqlTestData.selectionOf(new List<String>{ 'LastName' });
        original.childQueries.add(child);

        ADP_SoqlCriteria loaded = ADP_SoqlCriteria.fromJson(original.toJson());

        // Same recipe in means same query out; this is exactly what the trigger's consistency check relies on.
        Assert.areEqual(ADP_SoqlGenerator.generate(original), ADP_SoqlGenerator.generate(loaded));
        Assert.areEqual('Account', loaded.baseObject);
        Assert.areEqual(ADP_SoqlCriteria.LogicalOperator.ANY_OF, loaded.filter.combineWith);
        Assert.isTrue(loaded.filter.isNegated);
    }

    @IsTest
    static void missingPartsInJsonGetSafeDefaults() {
        ADP_SoqlCriteria loaded = ADP_SoqlCriteria.fromJson('{"baseObject":"Account"}');
        Assert.areEqual('Account', loaded.baseObject);
        Assert.isNotNull(loaded.selection);
        Assert.isNotNull(loaded.filter);
        Assert.isTrue(loaded.childQueries.isEmpty());
        Assert.isTrue(loaded.orderBy.isEmpty());
    }

    @IsTest
    static void rejectsEmptyAndUnreadableJson() {
        for (String badJson : new List<String>{ null, '', '   ', 'not json', '{"baseObject":' }) {
            try {
                ADP_SoqlCriteria.fromJson(badJson);
                Assert.fail('Expected a rejection for: ' + badJson);
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'Open SOQL Studio');
            }
        }
    }

    @IsTest
    static void rejectsUnknownChoicesInJson() {
        String json = '{"baseObject":"Account","orderBy":[{"fieldPath":"Name","direction":"SIDEWAYS"}]}';
        try {
            ADP_SoqlCriteria.fromJson(json);
            Assert.fail('Expected a rejection for an unknown sort direction.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'could not be read');
        }
    }
}