/** Tests for ADP_SoqlChoiceLabels: every choice has plain wording. */
@IsTest
private class ADP_SoqlChoiceLabelsTest {

    @IsTest
    static void everyChoiceHasPlainWording() {
        for (ADP_SoqlCriteria.ComparisonOperator comparison : ADP_SoqlCriteria.ComparisonOperator.values()) {
            assertPlain(ADP_SoqlChoiceLabels.forComparison(comparison), comparison.name());
        }
        for (ADP_SoqlCriteria.FilterFunction fieldFunction : ADP_SoqlCriteria.FilterFunction.values()) {
            assertPlain(ADP_SoqlChoiceLabels.forFilterFunction(fieldFunction), fieldFunction.name());
        }
        for (ADP_SoqlCriteria.SelectFunction fieldFunction : ADP_SoqlCriteria.SelectFunction.values()) {
            assertPlain(ADP_SoqlChoiceLabels.forSelectFunction(fieldFunction), fieldFunction.name());
        }
    }

    @IsTest
    static void usesTheAgreedWordingForKeyChoices() {
        Assert.areEqual('is greater than', ADP_SoqlChoiceLabels.forComparison(ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN));
        Assert.areEqual('is null (never filled in)', ADP_SoqlChoiceLabels.forComparison(ADP_SoqlCriteria.ComparisonOperator.IS_NULL));
        Assert.areEqual('is blank (empty text)', ADP_SoqlChoiceLabels.forComparison(ADP_SoqlCriteria.ComparisonOperator.IS_BLANK));
    }

    @IsTest
    static void turnsCodesIntoPlainWords() {
        Assert.areEqual('Last N days', ADP_SoqlChoiceLabels.humanize('LAST_N_DAYS'));
        Assert.areEqual('N days ago', ADP_SoqlChoiceLabels.humanize('N_DAYS_AGO'));
        Assert.areEqual('This fiscal quarter', ADP_SoqlChoiceLabels.humanize('THIS_FISCAL_QUARTER'));
        Assert.areEqual('Today', ADP_SoqlChoiceLabels.humanize('TODAY'));
    }

    private static void assertPlain(String label, String code) {
        Assert.isTrue(String.isNotBlank(label), 'No wording for ' + code);
        Assert.isFalse(label.contains('_'), 'The wording for ' + code + ' still looks like a code: ' + label);
    }
}