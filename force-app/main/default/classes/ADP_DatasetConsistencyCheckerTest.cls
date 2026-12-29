/** Tests for ADP_DatasetConsistencyChecker: "does this dataset still add up?". */
@IsTest
private class ADP_DatasetConsistencyCheckerTest {

    @IsTest
    static void acceptsADatasetThatAddsUp() {
        Assert.isNull(ADP_DatasetConsistencyChecker.findProblem(ADP_DatasetTestData.consistentDataset()));
    }

    @IsTest
    static void objectNameIsComparedIgnoringLetterCase() {
        ADP_Dataset__c dataset = ADP_DatasetTestData.consistentDataset();
        dataset.Object_API_Name__c = 'account';
        Assert.isNull(ADP_DatasetConsistencyChecker.findProblem(dataset));
    }

    @IsTest
    static void reportsMissingOrUnreadableChoices() {
        ADP_Dataset__c missing = ADP_DatasetTestData.consistentDataset();
        missing.Criteria_JSON__c = null;
        assertProblem(missing, 'no saved query choices');

        ADP_Dataset__c unreadable = ADP_DatasetTestData.consistentDataset();
        unreadable.Criteria_JSON__c = 'not json';
        assertProblem(unreadable, 'could not be read');

        ADP_Dataset__c unbuildable = ADP_DatasetTestData.consistentDataset();
        unbuildable.Criteria_JSON__c = '{"baseObject":"Account"}';
        assertProblem(unbuildable, 'at least one field');
    }

    @IsTest
    static void reportsAQueryThatDoesNotMatchTheChoices() {
        ADP_Dataset__c dataset = ADP_DatasetTestData.consistentDataset();
        dataset.Generated_SOQL__c = 'SELECT Id FROM Account WHERE Name = \'sneaky\'';
        assertProblem(dataset, 'does not match the saved choices');

        dataset.Generated_SOQL__c = null;
        assertProblem(dataset, 'does not match the saved choices');
    }

    @IsTest
    static void reportsAnObjectThatDoesNotMatchTheChoices() {
        ADP_Dataset__c dataset = ADP_DatasetTestData.consistentDataset();
        dataset.Object_API_Name__c = 'Contact';
        assertProblem(dataset, 'object does not match');

        dataset.Object_API_Name__c = null;
        assertProblem(dataset, 'object does not match');
    }

    @IsTest
    static void reportsADatasetThatNeverPassedItsChecks() {
        ADP_Dataset__c dataset = ADP_DatasetTestData.consistentDataset();
        dataset.Last_Validated_On__c = null;
        assertProblem(dataset, 'has not passed its checks');
    }

    private static void assertProblem(ADP_Dataset__c dataset, String expectedText) {
        String problem = ADP_DatasetConsistencyChecker.findProblem(dataset);
        Assert.isNotNull(problem, 'Expected a problem containing: ' + expectedText);
        Assert.isTrue(problem.contains(expectedText), 'Unexpected problem: ' + problem);
    }
}