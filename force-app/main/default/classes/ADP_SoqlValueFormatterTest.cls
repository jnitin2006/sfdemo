/** Tests for ADP_SoqlValueFormatter: values are quoted, escaped and type-checked. */
@IsTest
private class ADP_SoqlValueFormatterTest {

    @IsTest
    static void formatsEachKindOfValue() {
        Assert.areEqual('\'Acme\'', ADP_SoqlValueFormatter.format(ADP_SoqlTestData.text('Acme')));
        Assert.areEqual('42', ADP_SoqlValueFormatter.format(ADP_SoqlTestData.num(' 42 ')));
        Assert.areEqual('3.5', ADP_SoqlValueFormatter.format(ADP_SoqlTestData.num('3.5')));
        Assert.areEqual('true', ADP_SoqlValueFormatter.format(
            ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.BOOLEAN_VALUE, 'TRUE')));
        Assert.areEqual('2026-11-16', ADP_SoqlValueFormatter.format(
            ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.DATE_VALUE, '2026-11-16')));
        Assert.areEqual('2026-11-16T10:30:00Z', ADP_SoqlValueFormatter.format(
            ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.DATETIME_VALUE, '2026-11-16T10:30:00Z')));
        Assert.areEqual('TODAY', ADP_SoqlValueFormatter.format(ADP_SoqlTestData.dateWord('today', null)));
        Assert.areEqual('LAST_N_DAYS:30', ADP_SoqlValueFormatter.format(ADP_SoqlTestData.dateWord('LAST_N_DAYS', 30)));
    }

    @IsTest
    static void escapesQuotesBackslashesAndLineBreaks() {
        Assert.areEqual('\'O\\\'Brien\'', ADP_SoqlValueFormatter.format(ADP_SoqlTestData.text('O\'Brien')));
        Assert.areEqual('\'a\\\\b\'', ADP_SoqlValueFormatter.format(ADP_SoqlTestData.text('a\\b')));
        Assert.areEqual('\'a\\nb\\rc\'', ADP_SoqlValueFormatter.format(ADP_SoqlTestData.text('a\nb\rc')));
        // A typed attempt to break out of the quote stays inside it.
        Assert.areEqual('\'x\\\' OR Name != \\\'\'', ADP_SoqlValueFormatter.format(ADP_SoqlTestData.text('x\' OR Name != \'')));
    }

    @IsTest
    static void formatsLists() {
        List<ADP_SoqlCriteria.FilterValue> values = new List<ADP_SoqlCriteria.FilterValue>{
            ADP_SoqlTestData.text('a'), ADP_SoqlTestData.text('b;c')
        };
        Assert.areEqual('(\'a\', \'b;c\')', ADP_SoqlValueFormatter.formatList(values));
        Assert.areEqual('(\'a\', \'b;c\')', ADP_SoqlValueFormatter.formatTextList(values));
        Assert.areEqual('\'a\'', ADP_SoqlValueFormatter.formatText(ADP_SoqlTestData.text('a')));
    }

    @IsTest
    static void rejectsMissingAndWrongValues() {
        assertRejected(null, 'missing its value');
        assertRejected(new ADP_SoqlCriteria.FilterValue(), 'missing its value');
        assertRejected(ADP_SoqlTestData.text(null), 'missing its value');
        assertRejected(ADP_SoqlTestData.num(null), 'missing its value');
        assertRejected(ADP_SoqlTestData.num('12abc'), 'is not a number');
        assertRejected(ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.BOOLEAN_VALUE, 'maybe'), 'true or false');
        assertRejected(ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.BOOLEAN_VALUE, null), 'true or false');
        assertRejected(ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.DATE_VALUE, '16/11/2026'), 'not a valid date');
        assertRejected(ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.DATE_VALUE, '2026-02-31'), 'not a real calendar date');
        assertRejected(ADP_SoqlTestData.value(ADP_SoqlCriteria.ValueKind.DATETIME_VALUE, '2026-11-16'), 'not a valid date and time');
        assertRejected(ADP_SoqlTestData.dateWord('NEXT_DECADE', null), 'not one Salesforce knows');
        assertRejected(ADP_SoqlTestData.dateWord('LAST_N_DAYS', null), 'needs a number');
        assertRejected(ADP_SoqlTestData.dateWord('LAST_N_DAYS', 0), 'needs a number');
        assertRejected(ADP_SoqlTestData.dateWord(null, null), 'not one Salesforce knows');
    }

    @IsTest
    static void rejectsBadLists() {
        try {
            ADP_SoqlValueFormatter.formatList(new List<ADP_SoqlCriteria.FilterValue>());
            Assert.fail('Expected a rejection for an empty list.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'at least one value');
        }
        try {
            ADP_SoqlValueFormatter.formatTextList(new List<ADP_SoqlCriteria.FilterValue>{ ADP_SoqlTestData.num('1') });
            Assert.fail('Expected a rejection for a number in a text-only list.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'only works with text');
        }
        try {
            ADP_SoqlValueFormatter.formatText(null);
            Assert.fail('Expected a rejection for no value.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'only works with text');
        }
    }

    private static void assertRejected(ADP_SoqlCriteria.FilterValue value, String expectedText) {
        try {
            ADP_SoqlValueFormatter.format(value);
            Assert.fail('Expected a rejection containing: ' + expectedText);
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, expectedText);
        }
    }
}