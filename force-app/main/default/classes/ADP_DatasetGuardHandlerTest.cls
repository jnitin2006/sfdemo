/**
 * Tests for ADP_DatasetGuardHandler: the lock on dataset query details.
 *
 * These tests need the Trigger_Setting__mdt record "ADP_Dataset_Guard" and the ADP_DatasetTrigger
 * to be deployed together with the classes. The "allowed" path (a save made by SOQL Studio's service)
 * is covered in ADP_DatasetServiceTest.
 */
@IsTest
private class ADP_DatasetGuardHandlerTest {

    private static final String LOCKED_MESSAGE = 'can only be changed in SOQL Studio';

    @IsTest
    static void plainFieldsCanBeEditedFreely() {
        ADP_Dataset__c dataset = new ADP_Dataset__c(Name = 'Plain dataset');
        insert dataset;

        dataset.Name = 'Renamed dataset';
        dataset.Description__c = 'A note';
        update dataset;

        Assert.areEqual('Renamed dataset', [SELECT Name FROM ADP_Dataset__c WHERE Id = :dataset.Id].Name);
    }

    @IsTest
    static void queryDetailsCannotBeSetOutsideSoqlStudio() {
        ADP_Dataset__c dataset = ADP_DatasetTestData.consistentDataset();

        Database.SaveResult result = Database.insert(dataset, false);

        assertRefused(result, LOCKED_MESSAGE);
        Assert.areEqual(0, [SELECT COUNT() FROM ADP_Dataset__c]);
    }

    @IsTest
    static void queryDetailsCannotBeChangedOutsideSoqlStudio() {
        ADP_Dataset__c dataset = new ADP_Dataset__c(Name = 'Existing dataset');
        insert dataset;

        dataset.Criteria_JSON__c = '{"baseObject":"Account"}';
        assertRefused(Database.update(dataset, false), LOCKED_MESSAGE);

        dataset.Criteria_JSON__c = null;
        dataset.Last_Preview_Count__c = 99;
        assertRefused(Database.update(dataset, false), LOCKED_MESSAGE);
    }

    @IsTest
    static void havingTheDesignerPermissionIsNotEnoughOnItsOwn() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            // The permission alone does not open the lock: the save must also come from SOQL Studio's service.
            assertRefused(Database.insert(ADP_DatasetTestData.consistentDataset(), false), LOCKED_MESSAGE);
        }
    }

    @IsTest
    static void aDatasetCannotBeSwitchedOnBeforeItPassesItsChecks() {
        ADP_Dataset__c dataset = new ADP_Dataset__c(Name = 'Not validated dataset');
        insert dataset;

        dataset.Is_Active__c = true;
        assertRefused(Database.update(dataset, false), LOCKED_MESSAGE);
    }

    @IsTest
    static void manyDatasetsAreCheckedInOneSave() {
        List<ADP_Dataset__c> datasets = new List<ADP_Dataset__c>();
        for (Integer index = 0; index < 50; index++) {
            datasets.add(ADP_DatasetTestData.consistentDataset());
        }

        for (Database.SaveResult result : Database.insert(datasets, false)) {
            assertRefused(result, LOCKED_MESSAGE);
        }
    }

    @IsTest
    static void anActiveDatasetIsFrozenAndCannotBeDeleted() {
        User designer = ADP_DatasetTestData.createUser(true);
        Id datasetId;
        System.runAs(designer) {
            ADP_DatasetService.SaveRequest request = ADP_DatasetTestData.accountRequest('Frozen dataset');
            request.isActive = true;
            datasetId = ADP_DatasetService.save(request).datasetId;
        }
        ADP_Dataset__c dataset = [SELECT Id, Name, Description__c, Is_Active__c FROM ADP_Dataset__c WHERE Id = :datasetId];

        dataset.Name = 'Renamed while on';
        assertRefused(Database.update(dataset, false), 'switched on');

        dataset.Name = 'Frozen dataset';
        dataset.Description__c = 'Edited while on';
        assertRefused(Database.update(dataset, false), 'switched on');

        assertDeleteRefused(Database.delete(dataset, false), 'cannot be deleted');
        Assert.areEqual(1, [SELECT COUNT() FROM ADP_Dataset__c]);
    }

    @IsTest
    static void switchingOffByHandIsRefusedButTheServiceMayDoIt() {
        User designer = ADP_DatasetTestData.createUser(true);
        Id datasetId;
        System.runAs(designer) {
            ADP_DatasetService.SaveRequest request = ADP_DatasetTestData.accountRequest('Switch off rules');
            request.isActive = true;
            datasetId = ADP_DatasetService.save(request).datasetId;
        }
        ADP_Dataset__c dataset = [SELECT Id, Is_Active__c FROM ADP_Dataset__c WHERE Id = :datasetId];

        dataset.Is_Active__c = false;
        assertRefused(Database.update(dataset, false), LOCKED_MESSAGE);

        System.runAs(designer) {
            ADP_DatasetService.switchOff(datasetId);
        }
        Assert.isFalse([SELECT Is_Active__c FROM ADP_Dataset__c WHERE Id = :datasetId].Is_Active__c);
    }

    @IsTest
    static void aSwitchedOffDatasetCanBeDeleted() {
        ADP_Dataset__c dataset = new ADP_Dataset__c(Name = 'Delete me');
        insert dataset;

        delete dataset;

        Assert.areEqual(0, [SELECT COUNT() FROM ADP_Dataset__c]);
    }

    private static void assertDeleteRefused(Database.DeleteResult result, String expectedText) {
        Assert.isFalse(result.isSuccess(), 'The delete should have been refused.');
        Assert.isTrue(
            result.getErrors()[0].getMessage().contains(expectedText),
            'Unexpected message: ' + result.getErrors()[0].getMessage()
        );
    }

    private static void assertRefused(Database.SaveResult result, String expectedText) {
        Assert.isFalse(result.isSuccess(), 'The save should have been refused.');
        Assert.isTrue(
            result.getErrors()[0].getMessage().contains(expectedText),
            'Unexpected message: ' + result.getErrors()[0].getMessage()
        );
    }
}