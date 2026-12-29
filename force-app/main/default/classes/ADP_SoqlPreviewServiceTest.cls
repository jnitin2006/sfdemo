/** Tests for ADP_SoqlPreviewService: the Preview tab's checks, count and example records. */
@IsTest
private class ADP_SoqlPreviewServiceTest {

    @IsTest
    static void showsTheQueryAndSomeExamples() {
        List<Account> accounts = new List<Account>();
        for (Integer index = 0; index < 8; index++) {
            accounts.add(new Account(Name = 'Preview account ' + index));
        }
        insert accounts;

        ADP_SoqlPreviewService.PreviewResult result = ADP_SoqlPreviewService.preview(accountRecipe());

        Assert.areEqual('SELECT Id, Name FROM Account', result.generatedSoql);
        Assert.areEqual(5, result.sampleRecords.size(), 'Only a handful of examples are shown.');
        Assert.isTrue(result.warnings.isEmpty());
    }

    @IsTest
    static void warnsWhenNothingMatches() {
        ADP_SoqlPreviewService.PreviewResult result = ADP_SoqlPreviewService.preview(accountRecipe());

        Assert.isTrue(result.sampleRecords.isEmpty());
        Assert.areEqual(1, result.warnings.size());
        Assert.isTrue(result.warnings[0].contains('finds no records'));
    }

    @IsTest
    static void countsMatchingRecordsOnRequest() {
        Assert.areEqual(0, ADP_SoqlPreviewService.count(accountRecipe()));

        insert new List<Account>{ new Account(Name = 'One'), new Account(Name = 'Two') };
        Assert.areEqual(2, ADP_SoqlPreviewService.count(accountRecipe()));
    }

    @IsTest
    static void countRefusesRecipesThatFailTheChecks() {
        try {
            ADP_SoqlPreviewService.count(ADP_SoqlTestData.recipe('Account', new List<String>{ 'No_Such_Field__c' }));
            Assert.fail('Expected a rejection for an unknown field.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'was not found');
        }
    }

    @IsTest
    static void refusesRecipesThatFailTheChecks() {
        ADP_SoqlCriteria badField = ADP_SoqlTestData.recipe('Account', new List<String>{ 'No_Such_Field__c' });
        try {
            ADP_SoqlPreviewService.preview(badField);
            Assert.fail('Expected a rejection for an unknown field.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'was not found');
        }
        try {
            ADP_SoqlPreviewService.preview(null);
            Assert.fail('Expected a rejection for no recipe.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'no query to check');
        }
    }

    private static ADP_SoqlCriteria accountRecipe() {
        return ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id', 'Name' });
    }
}