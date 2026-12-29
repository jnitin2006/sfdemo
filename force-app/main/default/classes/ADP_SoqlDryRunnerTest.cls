/** Tests for ADP_SoqlDryRunner: the one-record trial run of a query. */
@IsTest
private class ADP_SoqlDryRunnerTest {

    @IsTest
    static void reportsWhetherAnyRecordIsFound() {
        Assert.isFalse(ADP_SoqlDryRunner.hasRecords('SELECT Id FROM Account'), 'A fresh test org has no accounts.');

        insert new Account(Name = 'Dry run account');
        Assert.isTrue(ADP_SoqlDryRunner.hasRecords('SELECT Id FROM Account'));
        Assert.isTrue(ADP_SoqlDryRunner.hasRecords('SELECT Id, (SELECT Id FROM Contacts) FROM Account WHERE Name = \'Dry run account\''));
        Assert.isFalse(ADP_SoqlDryRunner.hasRecords('SELECT Id FROM Account WHERE Name = \'Nobody has this name\''));
    }

    @IsTest
    static void explainsWhenSalesforceRefusesTheQuery() {
        for (String badQuery : new List<String>{ 'SELECT No_Such_Field__c FROM Account', 'SELECT Id FROM No_Such_Object__c', 'not a query' }) {
            try {
                ADP_SoqlDryRunner.hasRecords(badQuery);
                Assert.fail('Expected a rejection for: ' + badQuery);
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'Salesforce could not run this query');
            }
        }
    }

    @IsTest
    static void returnsOnlyTheRequestedNumberOfSampleRecords() {
        insert new List<Account>{ new Account(Name = 'A one'), new Account(Name = 'A two'), new Account(Name = 'A three') };

        Assert.areEqual(2, ADP_SoqlDryRunner.sampleRecords('SELECT Id FROM Account', 2).size());
        Assert.areEqual(3, ADP_SoqlDryRunner.sampleRecords('SELECT Id FROM Account', 5).size());
        // Asking for zero or less still asks for one, so the query is always tried.
        Assert.areEqual(1, ADP_SoqlDryRunner.sampleRecords('SELECT Id FROM Account', 0).size());
    }

    @IsTest
    static void countsRecordsAndNeverStopsOnAFailedCount() {
        insert new List<Account>{ new Account(Name = 'Counted one'), new Account(Name = 'Counted two') };

        Assert.areEqual(2, ADP_SoqlDryRunner.countRecordsOrNull('SELECT COUNT() FROM Account'));
        Assert.areEqual(1, ADP_SoqlDryRunner.countRecordsOrNull('SELECT COUNT() FROM Account WHERE Name = \'Counted one\''));
        Assert.isNull(ADP_SoqlDryRunner.countRecordsOrNull('SELECT COUNT() FROM No_Such_Object__c'));
        Assert.isNull(ADP_SoqlDryRunner.countRecordsOrNull('not a query'));
    }
}