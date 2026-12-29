/** Tests for ADP_DatasetSelector: reading datasets from the database. */
@IsTest
private class ADP_DatasetSelectorTest {

    @IsTest
    static void findsADatasetById() {
        ADP_Dataset__c dataset = new ADP_Dataset__c(Name = 'Selector test', Description__c = 'Found by Id');
        insert dataset;

        ADP_Dataset__c found = ADP_DatasetSelector.selectById(dataset.Id);
        Assert.isNotNull(found);
        Assert.areEqual('Selector test', found.Name);
        Assert.areEqual('Found by Id', found.Description__c);
        Assert.isFalse(found.Is_Active__c);
    }

    @IsTest
    static void returnsNothingForAnUnknownId() {
        Id unknownId = ADP_DatasetTestData.unknownDatasetId();
        Assert.isNull(ADP_DatasetSelector.selectById(unknownId));
    }

    @IsTest
    static void listsAndFindsSeveralDatasets() {
        ADP_Dataset__c first = new ADP_Dataset__c(Name = 'B dataset');
        ADP_Dataset__c second = new ADP_Dataset__c(Name = 'A dataset');
        insert new List<ADP_Dataset__c>{ first, second };

        List<ADP_Dataset__c> listed = ADP_DatasetSelector.selectAllForList();
        Assert.areEqual(2, listed.size());
        Assert.areEqual('A dataset', listed[0].Name, 'The list is ordered by name.');

        List<ADP_Dataset__c> byIds = ADP_DatasetSelector.selectByIds(new Set<Id>{ first.Id });
        Assert.areEqual(1, byIds.size());
        Assert.areEqual('B dataset', byIds[0].Name);

        List<ADP_Dataset__c> byNames = ADP_DatasetSelector.selectByNames(new Set<String>{ 'A dataset', 'No such dataset' });
        Assert.areEqual(1, byNames.size());
        Assert.areEqual(second.Id, byNames[0].Id);
    }
}