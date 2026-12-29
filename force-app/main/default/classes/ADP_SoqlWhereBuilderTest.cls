/** Tests for ADP_SoqlWhereBuilder: filters, nested groups and special comparisons. */
@IsTest
private class ADP_SoqlWhereBuilderTest {

    private static final ADP_SoqlCriteria.ComparisonOperator EQ = ADP_SoqlCriteria.ComparisonOperator.EQUALS;
    private static final ADP_SoqlCriteria.LogicalOperator ALL_OF = ADP_SoqlCriteria.LogicalOperator.ALL_OF;
    private static final ADP_SoqlCriteria.LogicalOperator ANY_OF = ADP_SoqlCriteria.LogicalOperator.ANY_OF;

    @IsTest
    static void noFiltersGivesEmptyText() {
        Assert.areEqual('', ADP_SoqlWhereBuilder.build(null));
        Assert.areEqual('', ADP_SoqlWhereBuilder.build(new ADP_SoqlCriteria.FilterGroup()));
        ADP_SoqlCriteria.FilterGroup withNulls = new ADP_SoqlCriteria.FilterGroup();
        withNulls.conditions = null;
        withNulls.groups = null;
        Assert.areEqual('', ADP_SoqlWhereBuilder.build(withNulls));
    }

    @IsTest
    static void buildsSimpleComparisons() {
        Map<ADP_SoqlCriteria.ComparisonOperator, String> symbols = new Map<ADP_SoqlCriteria.ComparisonOperator, String>{
            ADP_SoqlCriteria.ComparisonOperator.EQUALS => '=',
            ADP_SoqlCriteria.ComparisonOperator.NOT_EQUALS => '!=',
            ADP_SoqlCriteria.ComparisonOperator.LESS_THAN => '<',
            ADP_SoqlCriteria.ComparisonOperator.LESS_OR_EQUAL => '<=',
            ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN => '>',
            ADP_SoqlCriteria.ComparisonOperator.GREATER_OR_EQUAL => '>='
        };
        for (ADP_SoqlCriteria.ComparisonOperator comparison : symbols.keySet()) {
            Assert.areEqual(
                'AnnualRevenue ' + symbols.get(comparison) + ' 1000',
                build(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
                    ADP_SoqlTestData.condition('AnnualRevenue', comparison, ADP_SoqlTestData.num('1000'))
                })
            );
        }
    }

    @IsTest
    static void buildsPatternListNullAndBlankChecks() {
        Assert.areEqual('Name LIKE \'Ac%\'', buildOne('Name', ADP_SoqlCriteria.ComparisonOperator.LIKE_PATTERN, ADP_SoqlTestData.text('Ac%')));
        Assert.areEqual('(NOT Name LIKE \'Ac%\')', buildOne('Name', ADP_SoqlCriteria.ComparisonOperator.NOT_LIKE_PATTERN, ADP_SoqlTestData.text('Ac%')));
        Assert.areEqual('Email = null', buildOne('Email', ADP_SoqlCriteria.ComparisonOperator.IS_NULL, null));
        Assert.areEqual('Email != null', buildOne('Email', ADP_SoqlCriteria.ComparisonOperator.IS_NOT_NULL, null));
        Assert.areEqual('Email = \'\'', buildOne('Email', ADP_SoqlCriteria.ComparisonOperator.IS_BLANK, null));
        Assert.areEqual('Email != \'\'', buildOne('Email', ADP_SoqlCriteria.ComparisonOperator.IS_NOT_BLANK, null));

        List<ADP_SoqlCriteria.FilterValue> twoTexts = new List<ADP_SoqlCriteria.FilterValue>{
            ADP_SoqlTestData.text('a'), ADP_SoqlTestData.text('b;c')
        };
        Assert.areEqual('Type IN (\'a\', \'b;c\')', buildMany('Type', ADP_SoqlCriteria.ComparisonOperator.IN_LIST, twoTexts));
        Assert.areEqual('Type NOT IN (\'a\', \'b;c\')', buildMany('Type', ADP_SoqlCriteria.ComparisonOperator.NOT_IN_LIST, twoTexts));
        Assert.areEqual('Interests__c INCLUDES (\'a\', \'b;c\')', buildMany('Interests__c', ADP_SoqlCriteria.ComparisonOperator.INCLUDES_ANY, twoTexts));
        Assert.areEqual('Interests__c EXCLUDES (\'a\', \'b;c\')', buildMany('Interests__c', ADP_SoqlCriteria.ComparisonOperator.EXCLUDES_ANY, twoTexts));
    }

    @IsTest
    static void buildsDateWordsAndDateFunctions() {
        Assert.areEqual('CreatedDate = TODAY', buildOne('CreatedDate', EQ, ADP_SoqlTestData.dateWord('TODAY', null)));
        Assert.areEqual('CreatedDate > LAST_N_DAYS:30',
            buildOne('CreatedDate', ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN, ADP_SoqlTestData.dateWord('LAST_N_DAYS', 30)));

        ADP_SoqlCriteria.FilterCondition dateFunction = ADP_SoqlTestData.condition('CreatedDate', EQ, ADP_SoqlTestData.num('2026'));
        dateFunction.fieldFunction = ADP_SoqlCriteria.FilterFunction.CALENDAR_YEAR;
        Assert.areEqual('CALENDAR_YEAR(CreatedDate) = 2026', build(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{ dateFunction }));
    }

    @IsTest
    static void buildsLabelAndCurrencyFunctions() {
        ADP_SoqlCriteria.FilterCondition label = ADP_SoqlTestData.condition('Status', EQ, ADP_SoqlTestData.text('Open'));
        label.fieldFunction = ADP_SoqlCriteria.FilterFunction.TO_LABEL;
        Assert.areEqual('toLabel(Status) = \'Open\'', build(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{ label }));

        ADP_SoqlCriteria.FilterCondition currencyFilter = ADP_SoqlTestData.condition(
            'Amount', ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN, ADP_SoqlTestData.num('5'));
        currencyFilter.fieldFunction = ADP_SoqlCriteria.FilterFunction.CONVERT_CURRENCY;
        Assert.areEqual('convertCurrency(Amount) > 5', build(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{ currencyFilter }));
    }

    @IsTest
    static void buildsDistanceFilters() {
        ADP_SoqlCriteria.FilterCondition distance = distanceCondition();
        Assert.areEqual(
            'DISTANCE(Location__c, GEOLOCATION(37.77,-122.41), \'mi\') < 20',
            build(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{ distance })
        );
        distance.unitOfDistance = ADP_SoqlCriteria.DistanceUnit.KILOMETERS;
        Assert.areEqual(
            'DISTANCE(Location__c, GEOLOCATION(37.77,-122.41), \'km\') < 20',
            build(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{ distance })
        );
    }

    @IsTest
    static void rejectsBadDistanceFilters() {
        ADP_SoqlCriteria.FilterCondition noLocation = distanceCondition();
        noLocation.latitude = null;
        assertRejected(noLocation, 'latitude between -90 and 90');

        ADP_SoqlCriteria.FilterCondition outOfRange = distanceCondition();
        outOfRange.longitude = 200;
        assertRejected(outOfRange, 'latitude between -90 and 90');

        ADP_SoqlCriteria.FilterCondition wrongComparison = distanceCondition();
        wrongComparison.comparison = EQ;
        assertRejected(wrongComparison, 'less than or greater than');

        ADP_SoqlCriteria.FilterCondition wrongValue = distanceCondition();
        wrongValue.values = new List<ADP_SoqlCriteria.FilterValue>{ ADP_SoqlTestData.text('far') };
        assertRejected(wrongValue, 'less than or greater than');
    }

    @IsTest
    static void bracketsGroupsOnlyWhereTheyMatter() {
        ADP_SoqlCriteria.FilterGroup root = ADP_SoqlTestData.filterGroup(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Type', EQ, ADP_SoqlTestData.text('Customer'))
        });
        ADP_SoqlCriteria.FilterGroup either = ADP_SoqlTestData.filterGroup(ANY_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Industry', EQ, ADP_SoqlTestData.text('Tech')),
            ADP_SoqlTestData.condition('Industry', EQ, ADP_SoqlTestData.text('Finance'))
        });
        ADP_SoqlCriteria.FilterGroup notCold = ADP_SoqlTestData.filterGroup(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Rating', EQ, ADP_SoqlTestData.text('Cold'))
        });
        notCold.isNegated = true;
        ADP_SoqlCriteria.FilterGroup single = ADP_SoqlTestData.filterGroup(ANY_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Name', EQ, ADP_SoqlTestData.text('Acme'))
        });
        root.groups = new List<ADP_SoqlCriteria.FilterGroup>{ either, notCold, single, new ADP_SoqlCriteria.FilterGroup() };

        Assert.areEqual(
            'Type = \'Customer\' AND (Industry = \'Tech\' OR Industry = \'Finance\') AND NOT (Rating = \'Cold\') AND Name = \'Acme\'',
            ADP_SoqlWhereBuilder.build(root)
        );

        // A negated top-level group keeps its brackets so NOT applies to the whole group.
        root.isNegated = true;
        Assert.isTrue(ADP_SoqlWhereBuilder.build(root).startsWith('NOT (Type = \'Customer\' AND ('));

        // A top-level OR group needs no outer brackets.
        Assert.areEqual('Industry = \'Tech\' OR Industry = \'Finance\'', ADP_SoqlWhereBuilder.build(either));
    }

    @IsTest
    static void buildsSubqueryFilters() {
        ADP_SoqlCriteria.FilterCondition inSubquery = ADP_SoqlTestData.condition('Id', ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY, new List<ADP_SoqlCriteria.FilterValue>());
        inSubquery.subquery = subquery('AccountId', 'Contact');
        inSubquery.subquery.filter = ADP_SoqlTestData.filterGroup(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Email', ADP_SoqlCriteria.ComparisonOperator.IS_NOT_NULL, new List<ADP_SoqlCriteria.FilterValue>())
        });
        Assert.areEqual(
            'Id IN (SELECT AccountId FROM Contact WHERE Email != null)',
            build(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{ inSubquery })
        );

        ADP_SoqlCriteria.FilterCondition notInSubquery = ADP_SoqlTestData.condition('Id', ADP_SoqlCriteria.ComparisonOperator.NOT_IN_SUBQUERY, new List<ADP_SoqlCriteria.FilterValue>());
        notInSubquery.subquery = subquery('AccountId', 'Case');
        Assert.areEqual(
            'Id NOT IN (SELECT AccountId FROM Case)',
            build(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{ notInSubquery })
        );
    }

    @IsTest
    static void rejectsBadSubqueryFilters() {
        ADP_SoqlCriteria.FilterCondition missing = ADP_SoqlTestData.condition('Id', ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY, new List<ADP_SoqlCriteria.FilterValue>());
        assertRejected(missing, 'missing its query');

        ADP_SoqlCriteria.FilterCondition badField = ADP_SoqlTestData.condition('Id', ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY, new List<ADP_SoqlCriteria.FilterValue>());
        badField.subquery = subquery('Account Id', 'Contact');
        assertRejected(badField, 'field returned by the other query');

        ADP_SoqlCriteria.FilterCondition badObject = ADP_SoqlTestData.condition('Id', ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY, new List<ADP_SoqlCriteria.FilterValue>());
        badObject.subquery = subquery('AccountId', 'Contact; x');
        assertRejected(badObject, 'object of the other query');

        // One "found by another query" filter inside another is not allowed by Salesforce.
        ADP_SoqlCriteria.FilterCondition nestedFilter = ADP_SoqlTestData.condition('Id', ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY, new List<ADP_SoqlCriteria.FilterValue>());
        nestedFilter.subquery = subquery('AccountId', 'Case');
        ADP_SoqlCriteria.FilterCondition outerFilter = ADP_SoqlTestData.condition('Id', ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY, new List<ADP_SoqlCriteria.FilterValue>());
        outerFilter.subquery = subquery('AccountId', 'Contact');
        outerFilter.subquery.filter = ADP_SoqlTestData.filterGroup(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{ nestedFilter });
        assertRejected(outerFilter, 'cannot sit inside another one');
    }

    @IsTest
    static void rejectsUnfinishedAndWrongFilters() {
        assertRejected(null, 'unfinished');
        assertRejected(ADP_SoqlTestData.condition('Name', null, ADP_SoqlTestData.text('a')), 'unfinished');
        assertRejected(ADP_SoqlTestData.condition('Na me', EQ, ADP_SoqlTestData.text('a')), 'field to filter on');
        assertRejected(ADP_SoqlTestData.condition('Name', EQ, new List<ADP_SoqlCriteria.FilterValue>()), 'exactly one value');
        assertRejected(ADP_SoqlTestData.condition('Name', EQ, new List<ADP_SoqlCriteria.FilterValue>{
            ADP_SoqlTestData.text('a'), ADP_SoqlTestData.text('b')
        }), 'exactly one value');
        assertRejected(ADP_SoqlTestData.condition('Name', EQ, (List<ADP_SoqlCriteria.FilterValue>) null), 'exactly one value');
        assertRejected(ADP_SoqlTestData.condition('Name', ADP_SoqlCriteria.ComparisonOperator.LIKE_PATTERN, ADP_SoqlTestData.num('1')), 'only works with text');
        assertRejected(ADP_SoqlTestData.condition('Name', ADP_SoqlCriteria.ComparisonOperator.IN_LIST, new List<ADP_SoqlCriteria.FilterValue>()), 'at least one value');
    }

    @IsTest
    static void rejectsGroupsNestedTooDeeply() {
        ADP_SoqlCriteria.FilterGroup deepest = ADP_SoqlTestData.filterGroup(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition('Name', EQ, ADP_SoqlTestData.text('a'))
        });
        ADP_SoqlCriteria.FilterGroup current = deepest;
        for (Integer level = 0; level < ADP_SoqlConstants.MAX_FILTER_NESTING + 1; level++) {
            ADP_SoqlCriteria.FilterGroup parent = new ADP_SoqlCriteria.FilterGroup();
            parent.groups.add(current);
            current = parent;
        }
        try {
            ADP_SoqlWhereBuilder.build(current);
            Assert.fail('Expected a rejection for groups nested too deeply.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'nested more than');
        }
    }

    // ---------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------

    private static String build(ADP_SoqlCriteria.LogicalOperator combineWith, List<ADP_SoqlCriteria.FilterCondition> conditions) {
        return ADP_SoqlWhereBuilder.build(ADP_SoqlTestData.filterGroup(combineWith, conditions));
    }

    private static String buildOne(String fieldPath, ADP_SoqlCriteria.ComparisonOperator comparison, ADP_SoqlCriteria.FilterValue value) {
        List<ADP_SoqlCriteria.FilterValue> values = value == null
            ? new List<ADP_SoqlCriteria.FilterValue>()
            : new List<ADP_SoqlCriteria.FilterValue>{ value };
        return buildMany(fieldPath, comparison, values);
    }

    private static String buildMany(String fieldPath, ADP_SoqlCriteria.ComparisonOperator comparison, List<ADP_SoqlCriteria.FilterValue> values) {
        return build(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
            ADP_SoqlTestData.condition(fieldPath, comparison, values)
        });
    }

    private static ADP_SoqlCriteria.FilterCondition distanceCondition() {
        ADP_SoqlCriteria.FilterCondition result = ADP_SoqlTestData.condition(
            'Location__c', ADP_SoqlCriteria.ComparisonOperator.LESS_THAN, ADP_SoqlTestData.num('20'));
        result.fieldFunction = ADP_SoqlCriteria.FilterFunction.DISTANCE;
        result.latitude = 37.77;
        result.longitude = -122.41;
        return result;
    }

    private static ADP_SoqlCriteria.SubqueryFilter subquery(String selectField, String fromObject) {
        ADP_SoqlCriteria.SubqueryFilter result = new ADP_SoqlCriteria.SubqueryFilter();
        result.selectFieldName = selectField;
        result.fromObject = fromObject;
        return result;
    }

    private static void assertRejected(ADP_SoqlCriteria.FilterCondition condition, String expectedText) {
        try {
            build(ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{ condition });
            Assert.fail('Expected a rejection containing: ' + expectedText);
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, expectedText);
        }
    }
}