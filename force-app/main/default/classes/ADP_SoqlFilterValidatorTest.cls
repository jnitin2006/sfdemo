/** Tests for ADP_SoqlFilterValidator: filters are checked against the org's real fields. */
@IsTest
private class ADP_SoqlFilterValidatorTest {

    private static final ADP_SoqlCriteria.ComparisonOperator EQ = ADP_SoqlCriteria.ComparisonOperator.EQUALS;
    private static final ADP_SoqlCriteria.LogicalOperator ALL_OF = ADP_SoqlCriteria.LogicalOperator.ALL_OF;

    @IsTest
    static void acceptsSensibleFilters() {
        List<ADP_SoqlCriteria.FilterCondition> good = new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Name', ADP_SoqlCriteria.ComparisonOperator.LIKE_PATTERN, ADP_SoqlTestData.text('Ac%')),
            ADP_SoqlTestData.condition('Name', ADP_SoqlCriteria.ComparisonOperator.IS_BLANK, new List<ADP_SoqlCriteria.FilterValue>()),
            ADP_SoqlTestData.condition('Industry', EQ, ADP_SoqlTestData.text('Technology')),
            ADP_SoqlTestData.condition('AnnualRevenue', ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN, ADP_SoqlTestData.num('1000')),
            ADP_SoqlTestData.condition('NumberOfEmployees', ADP_SoqlCriteria.ComparisonOperator.IN_LIST, new List<ADP_SoqlCriteria.FilterValue>{
                ADP_SoqlTestData.num('1'), ADP_SoqlTestData.num('2')
            }),
            ADP_SoqlTestData.condition('NumberOfEmployees', ADP_SoqlCriteria.ComparisonOperator.IS_NULL, new List<ADP_SoqlCriteria.FilterValue>()),
            ADP_SoqlTestData.condition('CreatedDate', ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN, ADP_SoqlTestData.dateWord('LAST_N_DAYS', 30)),
            ADP_SoqlTestData.condition('CreatedDate', ADP_SoqlCriteria.ComparisonOperator.LESS_THAN,
                ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.DATETIME_VALUE, '2026-11-16T10:30:00Z')),
            ADP_SoqlTestData.condition('IsDeleted', EQ, ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.BOOLEAN_VALUE, 'false')),
            ADP_SoqlTestData.condition('OwnerId', ADP_SoqlCriteria.ComparisonOperator.IS_NOT_NULL, new List<ADP_SoqlCriteria.FilterValue>()),
            ADP_SoqlTestData.condition('Owner.Name', EQ, ADP_SoqlTestData.text('Admin'))
        };
        for (ADP_SoqlCriteria.FilterCondition condition : good) {
            validate(condition);
        }

        ADP_SoqlCriteria.FilterCondition dateFunction = ADP_SoqlTestData.condition('CreatedDate', EQ, ADP_SoqlTestData.num('2026'));
        dateFunction.fieldFunction = ADP_SoqlCriteria.FilterFunction.CALENDAR_YEAR;
        validate(dateFunction);

        ADP_SoqlCriteria.FilterCondition label = ADP_SoqlTestData.condition('Industry', EQ, ADP_SoqlTestData.text('Technology'));
        label.fieldFunction = ADP_SoqlCriteria.FilterFunction.TO_LABEL;
        validate(label);

        ADP_SoqlCriteria.FilterCondition currencyFilter = ADP_SoqlTestData.condition(
            'AnnualRevenue', ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN, ADP_SoqlTestData.num('5'));
        currencyFilter.fieldFunction = ADP_SoqlCriteria.FilterFunction.CONVERT_CURRENCY;
        validate(currencyFilter);
    }

    @IsTest
    static void emptyOrMissingGroupsAreFine() {
        Schema.DescribeSObjectResult account = ADP_SchemaService.getObject('Account');
        ADP_SoqlFilterValidator.validate(account, null);
        ADP_SoqlFilterValidator.validate(account, new ADP_SoqlCriteria.FilterGroup());
        ADP_SoqlCriteria.FilterGroup withNulls = new ADP_SoqlCriteria.FilterGroup();
        withNulls.conditions = null;
        withNulls.groups = null;
        ADP_SoqlFilterValidator.validate(account, withNulls);
    }

    @IsTest
    static void rejectsFieldProblems() {
        assertRejected(ADP_SoqlTestData.condition('Description', EQ, ADP_SoqlTestData.text('a')), 'cannot be used to filter');
        assertRejected(ADP_SoqlTestData.condition('No_Such_Field__c', EQ, ADP_SoqlTestData.text('a')), 'was not found');
        assertRejected(ADP_SoqlTestData.condition('Bad Name', EQ, ADP_SoqlTestData.text('a')), 'field to filter on');
    }

    @IsTest
    static void rejectsSpecialHandlingThatDoesNotFit() {
        ADP_SoqlCriteria.FilterCondition label = ADP_SoqlTestData.condition('Name', EQ, ADP_SoqlTestData.text('a'));
        label.fieldFunction = ADP_SoqlCriteria.FilterFunction.TO_LABEL;
        assertRejected(label, 'cannot be filtered this way');

        ADP_SoqlCriteria.FilterCondition dateFunction = ADP_SoqlTestData.condition('Name', EQ, ADP_SoqlTestData.num('1'));
        dateFunction.fieldFunction = ADP_SoqlCriteria.FilterFunction.CALENDAR_YEAR;
        assertRejected(dateFunction, 'cannot be filtered this way');
    }

    @IsTest
    static void rejectsComparisonsThatDoNotFit() {
        assertRejected(
            ADP_SoqlTestData.condition('NumberOfEmployees', ADP_SoqlCriteria.ComparisonOperator.LIKE_PATTERN, ADP_SoqlTestData.text('1')),
            'cannot be used with the field');
        assertRejected(
            ADP_SoqlTestData.condition('NumberOfEmployees', ADP_SoqlCriteria.ComparisonOperator.IS_BLANK, new List<ADP_SoqlCriteria.FilterValue>()),
            'is blank');
        assertRejected(
            ADP_SoqlTestData.condition('IsDeleted', ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN,
                ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.BOOLEAN_VALUE, 'true')),
            'cannot be used with the field');
        assertRejected(
            ADP_SoqlTestData.condition('Name', ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY, new List<ADP_SoqlCriteria.FilterValue>()),
            'cannot be used with the field');
    }

    @IsTest
    static void rejectsValuesThatDoNotFit() {
        assertRejected(ADP_SoqlTestData.condition('NumberOfEmployees', EQ, ADP_SoqlTestData.text('many')), 'does not fit that field');
        assertRejected(ADP_SoqlTestData.condition('Name', EQ, ADP_SoqlTestData.num('5')), 'does not fit that field');
        // A date-time field wants a date-time or a date word, not a plain date.
        assertRejected(ADP_SoqlTestData.condition('CreatedDate', EQ,
            ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.DATE_VALUE, '2026-11-16')), 'does not fit that field');
        assertRejected(ADP_SoqlTestData.condition('Name', EQ, new List<ADP_SoqlCriteria.FilterValue>{ null }), 'does not fit that field');
    }

    @IsTest
    static void rejectsUnfinishedFilters() {
        assertRejected(null, 'unfinished');
        assertRejected(ADP_SoqlTestData.condition('Name', null, ADP_SoqlTestData.text('a')), 'unfinished');
    }

    @IsTest
    static void checksFiltersInsideNestedGroups() {
        ADP_SoqlCriteria.FilterGroup nested = ADP_SoqlTestData.filterGroup(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('No_Such_Field__c', EQ, ADP_SoqlTestData.text('a'))
        });
        ADP_SoqlCriteria.FilterGroup root = new ADP_SoqlCriteria.FilterGroup();
        root.groups.add(nested);
        try {
            ADP_SoqlFilterValidator.validate(ADP_SchemaService.getObject('Account'), root);
            Assert.fail('Expected a rejection for a bad filter inside a nested group.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'was not found');
        }
    }

    @IsTest
    static void acceptsAndChecksSubqueryFilters() {
        ADP_SoqlCriteria.FilterCondition good = subqueryCondition('Contact', 'AccountId');
        good.subquery.filter = ADP_SoqlTestData.filterGroup(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Email', ADP_SoqlCriteria.ComparisonOperator.IS_BLANK, new List<ADP_SoqlCriteria.FilterValue>())
        });
        validate(good);

        assertRejected(subqueryCondition('Contact', 'LastName'), 'must be an Id or a link');

        ADP_SoqlCriteria.FilterCondition badInnerFilter = subqueryCondition('Contact', 'AccountId');
        badInnerFilter.subquery.filter = ADP_SoqlTestData.filterGroup(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('No_Such_Field__c', EQ, ADP_SoqlTestData.text('a'))
        });
        assertRejected(badInnerFilter, 'was not found');

        ADP_SoqlCriteria.FilterCondition missing = ADP_SoqlTestData.condition(
            'Id', ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY, new List<ADP_SoqlCriteria.FilterValue>());
        assertRejected(missing, 'missing its query');

        assertRejected(subqueryCondition('No_Such_Object__c', 'AccountId'), 'not found in this org');
    }

    // ---------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------

    private static ADP_SoqlCriteria.FilterCondition subqueryCondition(String fromObject, String selectField) {
        ADP_SoqlCriteria.FilterCondition result = ADP_SoqlTestData.condition(
            'Id', ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY, new List<ADP_SoqlCriteria.FilterValue>());
        result.subquery = new ADP_SoqlCriteria.SubqueryFilter();
        result.subquery.fromObject = fromObject;
        result.subquery.selectFieldName = selectField;
        return result;
    }

    private static void validate(ADP_SoqlCriteria.FilterCondition condition) {
        ADP_SoqlFilterValidator.validate(
            ADP_SchemaService.getObject('Account'),
            ADP_SoqlTestData.filterGroup(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{ condition })
        );
    }

    private static void assertRejected(ADP_SoqlCriteria.FilterCondition condition, String expectedText) {
        try {
            validate(condition);
            Assert.fail('Expected a rejection containing: ' + expectedText);
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, expectedText);
        }
    }
}