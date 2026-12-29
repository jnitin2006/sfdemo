/** Tests for ADP_SoqlGenerator: the full query is put together correctly. */
@IsTest
private class ADP_SoqlGeneratorTest {

    private static final ADP_SoqlCriteria.ComparisonOperator EQ = ADP_SoqlCriteria.ComparisonOperator.EQUALS;

    @IsTest
    static void buildsSimpleQueryWithoutFilterOrSort() {
        ADP_SoqlCriteria recipe = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id', 'Name' });
        Assert.areEqual('SELECT Id, Name FROM Account', ADP_SoqlGenerator.generate(recipe));
    }

    @IsTest
    static void buildsFilterAndSortWithParentFields() {
        ADP_SoqlCriteria recipe = ADP_SoqlTestData.recipe('Contact', new List<String>{ 'Name', 'Account.Owner.Name' });
        recipe.filter = ADP_SoqlTestData.filterGroup(ADP_SoqlCriteria.LogicalOperator.ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Account.Industry', EQ, ADP_SoqlTestData.text('Healthcare')),
            ADP_SoqlTestData.condition('CreatedDate', ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN, ADP_SoqlTestData.dateWord('LAST_N_DAYS', 30))
        });
        recipe.orderBy = new List<ADP_SoqlCriteria.OrderByItem>{
            ADP_SoqlTestData.sortRule('Account.Owner.Name', ADP_SoqlCriteria.SortDirection.DESCENDING, ADP_SoqlCriteria.NullPlacement.NULLS_LAST),
            ADP_SoqlTestData.sortRule('Name', ADP_SoqlCriteria.SortDirection.ASCENDING, ADP_SoqlCriteria.NullPlacement.DEFAULT_ORDER)
        };

        Assert.areEqual(
            'SELECT Name, Account.Owner.Name FROM Contact'
            + ' WHERE Account.Industry = \'Healthcare\' AND CreatedDate > LAST_N_DAYS:30'
            + ' ORDER BY Account.Owner.Name DESC NULLS LAST, Name ASC',
            ADP_SoqlGenerator.generate(recipe)
        );
    }

    @IsTest
    static void buildsChildQueryWithItsOwnFilterAndSort() {
        ADP_SoqlCriteria recipe = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Name' });
        recipe.childQueries.add(childQuery('Contacts', new List<String>{ 'LastName', 'Account.Name' }));
        recipe.childQueries[0].filter = ADP_SoqlTestData.filterGroup(ADP_SoqlCriteria.LogicalOperator.ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Email', ADP_SoqlCriteria.ComparisonOperator.IS_NOT_NULL, new List<ADP_SoqlCriteria.FilterValue>())
        });
        recipe.childQueries[0].orderBy = new List<ADP_SoqlCriteria.OrderByItem>{
            ADP_SoqlTestData.sortRule('LastName', ADP_SoqlCriteria.SortDirection.ASCENDING, ADP_SoqlCriteria.NullPlacement.DEFAULT_ORDER)
        };
        recipe.childQueries.add(childQuery('Opportunities', new List<String>{ 'Amount' }));

        Assert.areEqual(
            'SELECT Name,'
            + ' (SELECT LastName, Account.Name FROM Contacts WHERE Email != null ORDER BY LastName ASC),'
            + ' (SELECT Amount FROM Opportunities) FROM Account',
            ADP_SoqlGenerator.generate(recipe)
        );
    }

    @IsTest
    static void allowsSelectingOnlyChildLists() {
        ADP_SoqlCriteria recipe = new ADP_SoqlCriteria();
        recipe.baseObject = 'Account';
        recipe.childQueries.add(childQuery('Contacts', new List<String>{ 'Id' }));
        Assert.areEqual('SELECT (SELECT Id FROM Contacts) FROM Account', ADP_SoqlGenerator.generate(recipe));
    }

    @IsTest
    static void keepsTypedQuotesInsideTheValue() {
        ADP_SoqlCriteria recipe = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' });
        recipe.filter = ADP_SoqlTestData.filterGroup(ADP_SoqlCriteria.LogicalOperator.ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Name', EQ, ADP_SoqlTestData.text('x\' OR Name != \''))
        });
        Assert.areEqual(
            'SELECT Id FROM Account WHERE Name = \'x\\\' OR Name != \\\'\'',
            ADP_SoqlGenerator.generate(recipe)
        );
    }

    @IsTest
    static void rejectsIncompleteRecipes() {
        assertRejected(null, 'no query to build');

        ADP_SoqlCriteria noObject = ADP_SoqlTestData.recipe(null, new List<String>{ 'Id' });
        assertRejected(noObject, 'object is missing or not valid');

        ADP_SoqlCriteria badObject = ADP_SoqlTestData.recipe('Account; DELETE', new List<String>{ 'Id' });
        assertRejected(badObject, 'object is missing or not valid');

        ADP_SoqlCriteria nothingToShow = new ADP_SoqlCriteria();
        nothingToShow.baseObject = 'Account';
        assertRejected(nothingToShow, 'at least one field');
    }

    @IsTest
    static void rejectsBadChildQueries() {
        ADP_SoqlCriteria noName = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' });
        noName.childQueries.add(childQuery(null, new List<String>{ 'Id' }));
        assertRejected(noName, 'child list is missing or not valid');

        ADP_SoqlCriteria noFields = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' });
        noFields.childQueries.add(childQuery('Contacts', new List<String>()));
        assertRejected(noFields, 'at least one field for the child list Contacts');

        ADP_SoqlCriteria tooMany = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' });
        for (Integer index = 0; index <= ADP_SoqlConstants.MAX_CHILD_QUERIES; index++) {
            tooMany.childQueries.add(childQuery('Children' + index, new List<String>{ 'Id' }));
        }
        assertRejected(tooMany, 'at most 20 child lists');
    }

    @IsTest
    static void toleratesMissingOptionalParts() {
        ADP_SoqlCriteria recipe = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' });
        recipe.childQueries = null;
        recipe.filter = null;
        recipe.orderBy = null;
        Assert.areEqual('SELECT Id FROM Account', ADP_SoqlGenerator.generate(recipe));
    }

    @IsTest
    static void buildsACountQueryWithOnlyTheFilter() {
        ADP_SoqlCriteria recipe = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id', 'Name' });
        Assert.areEqual('SELECT COUNT() FROM Account', ADP_SoqlGenerator.generateCount(recipe));

        recipe.filter = ADP_SoqlTestData.filterGroup(ADP_SoqlCriteria.LogicalOperator.ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Industry', EQ, ADP_SoqlTestData.text('Healthcare'))
        });
        recipe.childQueries.add(childQuery('Contacts', new List<String>{ 'Id' }));
        recipe.orderBy = new List<ADP_SoqlCriteria.OrderByItem>{
            ADP_SoqlTestData.sortRule('Name', ADP_SoqlCriteria.SortDirection.ASCENDING, ADP_SoqlCriteria.NullPlacement.DEFAULT_ORDER)
        };
        Assert.areEqual('SELECT COUNT() FROM Account WHERE Industry = \'Healthcare\'', ADP_SoqlGenerator.generateCount(recipe));
    }

    @IsTest
    static void rejectsCountQueriesForIncompleteRecipes() {
        try {
            ADP_SoqlGenerator.generateCount(null);
            Assert.fail('Expected a rejection for no recipe.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'no query to build');
        }
        try {
            ADP_SoqlGenerator.generateCount(ADP_SoqlTestData.recipe('Bad Object', new List<String>{ 'Id' }));
            Assert.fail('Expected a rejection for a bad object name.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'object is missing or not valid');
        }
    }

    private static ADP_SoqlCriteria.ChildQuery childQuery(String relationshipName, List<String> fieldPaths) {
        ADP_SoqlCriteria.ChildQuery result = new ADP_SoqlCriteria.ChildQuery();
        result.relationshipName = relationshipName;
        result.selection = ADP_SoqlTestData.selectionOf(fieldPaths);
        return result;
    }

    private static void assertRejected(ADP_SoqlCriteria recipe, String expectedText) {
        try {
            ADP_SoqlGenerator.generate(recipe);
            Assert.fail('Expected a rejection containing: ' + expectedText);
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, expectedText);
        }
    }
}