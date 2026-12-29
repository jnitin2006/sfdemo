/** Tests for ADP_SoqlFieldRules: which comparisons and values fit which kind of field. */
@IsTest
private class ADP_SoqlFieldRulesTest {

    private static final ADP_SoqlCriteria.FilterFunction NO_FUNCTION = ADP_SoqlCriteria.FilterFunction.NONE;

    @IsTest
    static void classifiesPlainFieldTypes() {
        assertType(ADP_SoqlFieldRules.FilterDataType.TEXT, Schema.DisplayType.STRING);
        assertType(ADP_SoqlFieldRules.FilterDataType.TEXT, Schema.DisplayType.EMAIL);
        assertType(ADP_SoqlFieldRules.FilterDataType.TEXT, Schema.DisplayType.TEXTAREA);
        assertType(ADP_SoqlFieldRules.FilterDataType.PICKLIST, Schema.DisplayType.PICKLIST);
        assertType(ADP_SoqlFieldRules.FilterDataType.PICKLIST, Schema.DisplayType.COMBOBOX);
        assertType(ADP_SoqlFieldRules.FilterDataType.MULTI_PICKLIST, Schema.DisplayType.MULTIPICKLIST);
        assertType(ADP_SoqlFieldRules.FilterDataType.NUMERIC, Schema.DisplayType.CURRENCY);
        assertType(ADP_SoqlFieldRules.FilterDataType.NUMERIC, Schema.DisplayType.INTEGER);
        assertType(ADP_SoqlFieldRules.FilterDataType.BOOLEAN_FLAG, Schema.DisplayType.BOOLEAN);
        assertType(ADP_SoqlFieldRules.FilterDataType.DATE_ONLY, Schema.DisplayType.DATE);
        assertType(ADP_SoqlFieldRules.FilterDataType.DATE_TIME, Schema.DisplayType.DATETIME);
        assertType(ADP_SoqlFieldRules.FilterDataType.ID_LIKE, Schema.DisplayType.REFERENCE);
        assertType(ADP_SoqlFieldRules.FilterDataType.ID_LIKE, Schema.DisplayType.ID);
        assertType(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED, Schema.DisplayType.ADDRESS);
        assertType(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED, Schema.DisplayType.TIME);
    }

    @IsTest
    static void classifiesFieldsWithSpecialHandling() {
        assertType(ADP_SoqlFieldRules.FilterDataType.PICKLIST, Schema.DisplayType.PICKLIST, ADP_SoqlCriteria.FilterFunction.TO_LABEL);
        assertType(ADP_SoqlFieldRules.FilterDataType.MULTI_PICKLIST, Schema.DisplayType.MULTIPICKLIST, ADP_SoqlCriteria.FilterFunction.TO_LABEL);
        assertType(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED, Schema.DisplayType.STRING, ADP_SoqlCriteria.FilterFunction.TO_LABEL);

        assertType(ADP_SoqlFieldRules.FilterDataType.NUMERIC, Schema.DisplayType.CURRENCY, ADP_SoqlCriteria.FilterFunction.CONVERT_CURRENCY);
        assertType(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED, Schema.DisplayType.DOUBLE, ADP_SoqlCriteria.FilterFunction.CONVERT_CURRENCY);

        assertType(ADP_SoqlFieldRules.FilterDataType.DISTANCE, Schema.DisplayType.LOCATION, ADP_SoqlCriteria.FilterFunction.DISTANCE);
        assertType(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED, Schema.DisplayType.STRING, ADP_SoqlCriteria.FilterFunction.DISTANCE);

        assertType(ADP_SoqlFieldRules.FilterDataType.DATE_ONLY, Schema.DisplayType.DATETIME, ADP_SoqlCriteria.FilterFunction.DAY_ONLY);
        assertType(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED, Schema.DisplayType.DATE, ADP_SoqlCriteria.FilterFunction.DAY_ONLY);
        assertType(ADP_SoqlFieldRules.FilterDataType.NUMERIC, Schema.DisplayType.DATETIME, ADP_SoqlCriteria.FilterFunction.HOUR_IN_DAY);
        assertType(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED, Schema.DisplayType.DATE, ADP_SoqlCriteria.FilterFunction.HOUR_IN_DAY);

        assertType(ADP_SoqlFieldRules.FilterDataType.NUMERIC, Schema.DisplayType.DATE, ADP_SoqlCriteria.FilterFunction.CALENDAR_YEAR);
        assertType(ADP_SoqlFieldRules.FilterDataType.NUMERIC, Schema.DisplayType.DATETIME, ADP_SoqlCriteria.FilterFunction.FISCAL_QUARTER);
        assertType(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED, Schema.DisplayType.STRING, ADP_SoqlCriteria.FilterFunction.CALENDAR_YEAR);

        // No special handling given at all behaves like NONE.
        Assert.areEqual(ADP_SoqlFieldRules.FilterDataType.TEXT, ADP_SoqlFieldRules.classify(Schema.DisplayType.STRING, null));
    }

    @IsTest
    static void allowsOnlySensibleComparisons() {
        ADP_SoqlFieldRules.FilterDataType text = ADP_SoqlFieldRules.FilterDataType.TEXT;
        Assert.isTrue(ADP_SoqlFieldRules.isComparisonAllowed(text, ADP_SoqlCriteria.ComparisonOperator.LIKE_PATTERN));
        Assert.isTrue(ADP_SoqlFieldRules.isComparisonAllowed(text, ADP_SoqlCriteria.ComparisonOperator.IS_BLANK));
        Assert.isFalse(ADP_SoqlFieldRules.isComparisonAllowed(text, ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY));

        ADP_SoqlFieldRules.FilterDataType numbers = ADP_SoqlFieldRules.FilterDataType.NUMERIC;
        Assert.isTrue(ADP_SoqlFieldRules.isComparisonAllowed(numbers, ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN));
        Assert.isTrue(ADP_SoqlFieldRules.isComparisonAllowed(numbers, ADP_SoqlCriteria.ComparisonOperator.IS_NULL));
        Assert.isFalse(ADP_SoqlFieldRules.isComparisonAllowed(numbers, ADP_SoqlCriteria.ComparisonOperator.LIKE_PATTERN));
        Assert.isFalse(ADP_SoqlFieldRules.isComparisonAllowed(numbers, ADP_SoqlCriteria.ComparisonOperator.IS_BLANK));

        ADP_SoqlFieldRules.FilterDataType picklist = ADP_SoqlFieldRules.FilterDataType.PICKLIST;
        Assert.isTrue(ADP_SoqlFieldRules.isComparisonAllowed(picklist, ADP_SoqlCriteria.ComparisonOperator.IN_LIST));
        Assert.isFalse(ADP_SoqlFieldRules.isComparisonAllowed(picklist, ADP_SoqlCriteria.ComparisonOperator.LIKE_PATTERN));

        ADP_SoqlFieldRules.FilterDataType multi = ADP_SoqlFieldRules.FilterDataType.MULTI_PICKLIST;
        Assert.isTrue(ADP_SoqlFieldRules.isComparisonAllowed(multi, ADP_SoqlCriteria.ComparisonOperator.INCLUDES_ANY));
        Assert.isFalse(ADP_SoqlFieldRules.isComparisonAllowed(multi, ADP_SoqlCriteria.ComparisonOperator.IN_LIST));

        ADP_SoqlFieldRules.FilterDataType flag = ADP_SoqlFieldRules.FilterDataType.BOOLEAN_FLAG;
        Assert.isTrue(ADP_SoqlFieldRules.isComparisonAllowed(flag, ADP_SoqlCriteria.ComparisonOperator.EQUALS));
        Assert.isFalse(ADP_SoqlFieldRules.isComparisonAllowed(flag, ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN));

        ADP_SoqlFieldRules.FilterDataType idLike = ADP_SoqlFieldRules.FilterDataType.ID_LIKE;
        Assert.isTrue(ADP_SoqlFieldRules.isComparisonAllowed(idLike, ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY));
        Assert.isFalse(ADP_SoqlFieldRules.isComparisonAllowed(idLike, ADP_SoqlCriteria.ComparisonOperator.LIKE_PATTERN));

        Assert.isTrue(ADP_SoqlFieldRules.isComparisonAllowed(ADP_SoqlFieldRules.FilterDataType.DISTANCE, ADP_SoqlCriteria.ComparisonOperator.LESS_THAN));
        Assert.isFalse(ADP_SoqlFieldRules.isComparisonAllowed(ADP_SoqlFieldRules.FilterDataType.DISTANCE, ADP_SoqlCriteria.ComparisonOperator.EQUALS));
        Assert.isFalse(ADP_SoqlFieldRules.isComparisonAllowed(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED, ADP_SoqlCriteria.ComparisonOperator.EQUALS));
    }

    @IsTest
    static void allowsOnlyMatchingValueKinds() {
        Assert.isTrue(ADP_SoqlFieldRules.isValueKindAllowed(ADP_SoqlFieldRules.FilterDataType.TEXT, ADP_SoqlCriteria.ValueKind.TEXT_VALUE));
        Assert.isFalse(ADP_SoqlFieldRules.isValueKindAllowed(ADP_SoqlFieldRules.FilterDataType.TEXT, ADP_SoqlCriteria.ValueKind.NUMBER_VALUE));
        Assert.isTrue(ADP_SoqlFieldRules.isValueKindAllowed(ADP_SoqlFieldRules.FilterDataType.NUMERIC, ADP_SoqlCriteria.ValueKind.NUMBER_VALUE));
        Assert.isTrue(ADP_SoqlFieldRules.isValueKindAllowed(ADP_SoqlFieldRules.FilterDataType.BOOLEAN_FLAG, ADP_SoqlCriteria.ValueKind.BOOLEAN_VALUE));
        Assert.isTrue(ADP_SoqlFieldRules.isValueKindAllowed(ADP_SoqlFieldRules.FilterDataType.DATE_ONLY, ADP_SoqlCriteria.ValueKind.DATE_VALUE));
        Assert.isTrue(ADP_SoqlFieldRules.isValueKindAllowed(ADP_SoqlFieldRules.FilterDataType.DATE_ONLY, ADP_SoqlCriteria.ValueKind.DATE_LITERAL));
        Assert.isFalse(ADP_SoqlFieldRules.isValueKindAllowed(ADP_SoqlFieldRules.FilterDataType.DATE_ONLY, ADP_SoqlCriteria.ValueKind.DATETIME_VALUE));
        Assert.isTrue(ADP_SoqlFieldRules.isValueKindAllowed(ADP_SoqlFieldRules.FilterDataType.DATE_TIME, ADP_SoqlCriteria.ValueKind.DATETIME_VALUE));
        Assert.isFalse(ADP_SoqlFieldRules.isValueKindAllowed(ADP_SoqlFieldRules.FilterDataType.DATE_TIME, ADP_SoqlCriteria.ValueKind.DATE_VALUE));
        Assert.isFalse(ADP_SoqlFieldRules.isValueKindAllowed(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED, ADP_SoqlCriteria.ValueKind.TEXT_VALUE));
    }

    @IsTest
    static void checksSelectFunctions() {
        Assert.isTrue(ADP_SoqlFieldRules.isSelectFunctionAllowed(Schema.DisplayType.STRING, ADP_SoqlCriteria.SelectFunction.NONE));
        Assert.isTrue(ADP_SoqlFieldRules.isSelectFunctionAllowed(Schema.DisplayType.STRING, null));
        Assert.isTrue(ADP_SoqlFieldRules.isSelectFunctionAllowed(Schema.DisplayType.PICKLIST, ADP_SoqlCriteria.SelectFunction.TO_LABEL));
        Assert.isFalse(ADP_SoqlFieldRules.isSelectFunctionAllowed(Schema.DisplayType.STRING, ADP_SoqlCriteria.SelectFunction.TO_LABEL));
        Assert.isTrue(ADP_SoqlFieldRules.isSelectFunctionAllowed(Schema.DisplayType.CURRENCY, ADP_SoqlCriteria.SelectFunction.CONVERT_CURRENCY));
        Assert.isFalse(ADP_SoqlFieldRules.isSelectFunctionAllowed(Schema.DisplayType.INTEGER, ADP_SoqlCriteria.SelectFunction.CONVERT_CURRENCY));
        Assert.isTrue(ADP_SoqlFieldRules.isSelectFunctionAllowed(Schema.DisplayType.DATE, ADP_SoqlCriteria.SelectFunction.FORMAT));
        Assert.isFalse(ADP_SoqlFieldRules.isSelectFunctionAllowed(Schema.DisplayType.BOOLEAN, ADP_SoqlCriteria.SelectFunction.FORMAT));
    }

    @IsTest
    static void listsTheChoicesThatFitAFieldFamily() {
        List<ADP_SoqlCriteria.ComparisonOperator> forText = ADP_SoqlFieldRules.allowedComparisons(ADP_SoqlFieldRules.FilterDataType.TEXT);
        Assert.isTrue(forText.contains(ADP_SoqlCriteria.ComparisonOperator.LIKE_PATTERN));
        Assert.isTrue(forText.contains(ADP_SoqlCriteria.ComparisonOperator.IS_BLANK));
        Assert.isFalse(forText.contains(ADP_SoqlCriteria.ComparisonOperator.IN_SUBQUERY));
        Assert.areEqual(ADP_SoqlCriteria.ComparisonOperator.EQUALS, forText[0], 'The order follows the order the choices are declared in.');
        Assert.isTrue(ADP_SoqlFieldRules.allowedComparisons(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED).isEmpty());

        Assert.areEqual(
            new List<ADP_SoqlCriteria.ValueKind>{ ADP_SoqlCriteria.ValueKind.DATE_VALUE, ADP_SoqlCriteria.ValueKind.DATE_LITERAL },
            ADP_SoqlFieldRules.allowedValueKinds(ADP_SoqlFieldRules.FilterDataType.DATE_ONLY)
        );
        Assert.isTrue(ADP_SoqlFieldRules.allowedValueKinds(ADP_SoqlFieldRules.FilterDataType.UNSUPPORTED).isEmpty());
    }

    @IsTest
    static void listsTheSpecialHandlingThatFitsAFieldType() {
        List<ADP_SoqlCriteria.FilterFunction> forPicklist = ADP_SoqlFieldRules.allowedFilterFunctions(Schema.DisplayType.PICKLIST);
        Assert.areEqual(ADP_SoqlCriteria.FilterFunction.NONE, forPicklist[0]);
        Assert.isTrue(forPicklist.contains(ADP_SoqlCriteria.FilterFunction.TO_LABEL));
        Assert.isFalse(forPicklist.contains(ADP_SoqlCriteria.FilterFunction.CALENDAR_YEAR));

        List<ADP_SoqlCriteria.FilterFunction> forDateTime = ADP_SoqlFieldRules.allowedFilterFunctions(Schema.DisplayType.DATETIME);
        Assert.isTrue(forDateTime.contains(ADP_SoqlCriteria.FilterFunction.HOUR_IN_DAY));
        Assert.isTrue(forDateTime.contains(ADP_SoqlCriteria.FilterFunction.DAY_ONLY));

        Assert.isTrue(ADP_SoqlFieldRules.allowedFilterFunctions(Schema.DisplayType.LOCATION).contains(ADP_SoqlCriteria.FilterFunction.DISTANCE));
        Assert.isTrue(ADP_SoqlFieldRules.allowedFilterFunctions(Schema.DisplayType.ADDRESS).isEmpty());

        List<ADP_SoqlCriteria.SelectFunction> forCurrency = ADP_SoqlFieldRules.allowedSelectFunctions(Schema.DisplayType.CURRENCY);
        Assert.areEqual(ADP_SoqlCriteria.SelectFunction.NONE, forCurrency[0]);
        Assert.isTrue(forCurrency.contains(ADP_SoqlCriteria.SelectFunction.CONVERT_CURRENCY));
        Assert.isTrue(forCurrency.contains(ADP_SoqlCriteria.SelectFunction.FORMAT));
        Assert.isFalse(forCurrency.contains(ADP_SoqlCriteria.SelectFunction.TO_LABEL));
    }

    private static void assertType(ADP_SoqlFieldRules.FilterDataType expected, Schema.DisplayType fieldType) {
        assertType(expected, fieldType, NO_FUNCTION);
    }

    private static void assertType(
        ADP_SoqlFieldRules.FilterDataType expected, Schema.DisplayType fieldType, ADP_SoqlCriteria.FilterFunction fieldFunction
    ) {
        Assert.areEqual(expected, ADP_SoqlFieldRules.classify(fieldType, fieldFunction),
            'Unexpected family for ' + fieldType + ' with ' + fieldFunction);
    }
}