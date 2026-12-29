/** Tests for ADP_SoqlValidator: a whole recipe is checked against the org. */
@IsTest
private class ADP_SoqlValidatorTest {

    @IsTest
    static void acceptsAFullRecipe() {
        ADP_SoqlCriteria recipe = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id', 'Name', 'Owner.Name' });
        recipe.selection.fields.add(selectItem('Industry', ADP_SoqlCriteria.SelectFunction.TO_LABEL));
        recipe.filter = ADP_SoqlTestData.filterGroup(ADP_SoqlCriteria.LogicalOperator.ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Industry', ADP_SoqlCriteria.ComparisonOperator.EQUALS, ADP_SoqlTestData.text('Technology'))
        });
        recipe.orderBy = new List<ADP_SoqlCriteria.OrderByItem>{
            ADP_SoqlTestData.sortRule('Name', ADP_SoqlCriteria.SortDirection.ASCENDING, ADP_SoqlCriteria.NullPlacement.DEFAULT_ORDER)
        };
        recipe.childQueries.add(childQuery('Contacts', new List<String>{ 'LastName', 'Account.Name' }));
        recipe.childQueries[0].filter = ADP_SoqlTestData.filterGroup(ADP_SoqlCriteria.LogicalOperator.ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Email', ADP_SoqlCriteria.ComparisonOperator.IS_BLANK, new List<ADP_SoqlCriteria.FilterValue>())
        });
        recipe.childQueries[0].orderBy = new List<ADP_SoqlCriteria.OrderByItem>{
            ADP_SoqlTestData.sortRule('LastName', ADP_SoqlCriteria.SortDirection.DESCENDING, ADP_SoqlCriteria.NullPlacement.NULLS_LAST)
        };

        ADP_SoqlValidator.validate(recipe);
        // The recipe must also build into a query without trouble.
        Assert.isTrue(ADP_SoqlGenerator.generate(recipe).startsWith('SELECT Id, Name, Owner.Name, toLabel(Industry), (SELECT'));
    }

    @IsTest
    static void toleratesMissingOptionalParts() {
        ADP_SoqlCriteria recipe = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' });
        recipe.childQueries = null;
        recipe.filter = null;
        recipe.orderBy = null;
        ADP_SoqlValidator.validate(recipe);
        recipe.selection = null;
        ADP_SoqlValidator.validate(recipe);
    }

    @IsTest
    static void rejectsMissingRecipeAndBadObjects() {
        assertRejected(null, 'no query to check');
        assertRejected(ADP_SoqlTestData.recipe(null, new List<String>{ 'Id' }), 'Pick an object first');
        assertRejected(ADP_SoqlTestData.recipe('No_Such_Object__c', new List<String>{ 'Id' }), 'not found in this org');
    }

    @IsTest
    static void rejectsBadFieldsAndSpecialHandling() {
        assertRejected(ADP_SoqlTestData.recipe('Account', new List<String>{ 'No_Such_Field__c' }), 'was not found');

        ADP_SoqlCriteria wrongHandling = ADP_SoqlTestData.recipe('Account', new List<String>());
        wrongHandling.selection.fields.add(selectItem('Name', ADP_SoqlCriteria.SelectFunction.TO_LABEL));
        assertRejected(wrongHandling, 'special handling');
    }

    @IsTest
    static void rejectsFieldsThatCannotBeUsedToSort() {
        ADP_SoqlCriteria recipe = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' });
        recipe.orderBy = new List<ADP_SoqlCriteria.OrderByItem>{
            ADP_SoqlTestData.sortRule('Description', ADP_SoqlCriteria.SortDirection.ASCENDING, ADP_SoqlCriteria.NullPlacement.DEFAULT_ORDER)
        };
        assertRejected(recipe, 'cannot be used to sort');

        recipe.orderBy = new List<ADP_SoqlCriteria.OrderByItem>{
            ADP_SoqlTestData.sortRule('No_Such_Field__c', ADP_SoqlCriteria.SortDirection.ASCENDING, ADP_SoqlCriteria.NullPlacement.DEFAULT_ORDER)
        };
        assertRejected(recipe, 'was not found');
    }

    @IsTest
    static void rejectsBadChildQueries() {
        ADP_SoqlCriteria unknownList = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' });
        unknownList.childQueries.add(childQuery('NoSuchChildren', new List<String>{ 'Id' }));
        assertRejected(unknownList, 'child list NoSuchChildren does not exist');

        ADP_SoqlCriteria noName = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' });
        noName.childQueries.add(childQuery(null, new List<String>{ 'Id' }));
        assertRejected(noName, 'child list is missing or not valid');

        // Child fields are checked against the CHILD object, not the parent.
        ADP_SoqlCriteria wrongObject = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' });
        wrongObject.childQueries.add(childQuery('Contacts', new List<String>{ 'AnnualRevenue' }));
        assertRejected(wrongObject, 'was not found on Contact');
    }

    // ---------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------

    private static ADP_SoqlCriteria.SelectItem selectItem(String path, ADP_SoqlCriteria.SelectFunction fieldFunction) {
        ADP_SoqlCriteria.SelectItem result = new ADP_SoqlCriteria.SelectItem();
        result.fieldPath = path;
        result.fieldFunction = fieldFunction;
        return result;
    }

    private static ADP_SoqlCriteria.ChildQuery childQuery(String relationshipName, List<String> fieldPaths) {
        ADP_SoqlCriteria.ChildQuery result = new ADP_SoqlCriteria.ChildQuery();
        result.relationshipName = relationshipName;
        result.selection = ADP_SoqlTestData.selectionOf(fieldPaths);
        return result;
    }

    private static void assertRejected(ADP_SoqlCriteria recipe, String expectedText) {
        try {
            ADP_SoqlValidator.validate(recipe);
            Assert.fail('Expected a rejection containing: ' + expectedText);
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, expectedText);
        }
    }
}