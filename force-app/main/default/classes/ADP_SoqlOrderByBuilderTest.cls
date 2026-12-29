/** Tests for ADP_SoqlOrderByBuilder: the sort order. */
@IsTest
private class ADP_SoqlOrderByBuilderTest {

    @IsTest
    static void buildsDirectionsAndNullPlacement() {
        String result = ADP_SoqlOrderByBuilder.build(new List<ADP_SoqlCriteria.OrderByItem>{
            ADP_SoqlTestData.sortRule('Owner.Name', ADP_SoqlCriteria.SortDirection.DESCENDING, ADP_SoqlCriteria.NullPlacement.NULLS_LAST),
            ADP_SoqlTestData.sortRule('Name', ADP_SoqlCriteria.SortDirection.ASCENDING, ADP_SoqlCriteria.NullPlacement.NULLS_FIRST),
            ADP_SoqlTestData.sortRule('CreatedDate', ADP_SoqlCriteria.SortDirection.ASCENDING, ADP_SoqlCriteria.NullPlacement.DEFAULT_ORDER)
        });
        Assert.areEqual('Owner.Name DESC NULLS LAST, Name ASC NULLS FIRST, CreatedDate ASC', result);
    }

    @IsTest
    static void noRulesGivesEmptyText() {
        Assert.areEqual('', ADP_SoqlOrderByBuilder.build(null));
        Assert.areEqual('', ADP_SoqlOrderByBuilder.build(new List<ADP_SoqlCriteria.OrderByItem>()));
    }

    @IsTest
    static void rejectsBadFieldNames() {
        for (String badPath : new List<String>{ null, 'Name DESC; x', 'A.B.C.D.E.F.G' }) {
            try {
                ADP_SoqlOrderByBuilder.build(new List<ADP_SoqlCriteria.OrderByItem>{
                    ADP_SoqlTestData.sortRule(badPath, ADP_SoqlCriteria.SortDirection.ASCENDING, ADP_SoqlCriteria.NullPlacement.DEFAULT_ORDER)
                });
                Assert.fail('Expected a rejection for: ' + badPath);
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'field to sort by');
            }
        }
    }
}