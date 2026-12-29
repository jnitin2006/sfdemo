/**
 * Tests for ADP_SoqlStudioController: the doorway between the screen and the Apex code.
 *
 * The save tests need the ADP SOQL Designer permission set, the dataset trigger and the guard's
 * Trigger_Setting__mdt record to be deployed together with the classes.
 */
@IsTest
private class ADP_SoqlStudioControllerTest {

    /** What a test wants to save; keeps each test short. */
    private class TestRequest {
        Id datasetId;
        String name;
        String description;
        Boolean isActive = false;
        String criteriaJson;
    }

    private static ADP_SoqlStudioDto.SaveResult save(TestRequest request) {
        return ADP_SoqlStudioController.saveDataset(
            request.datasetId, request.name, request.description, request.isActive, request.criteriaJson
        );
    }

    @IsTest
    static void passesDropdownListsThrough() {
        Assert.isFalse(ADP_SoqlStudioController.getObjectChoices().isEmpty());
        Assert.isFalse(ADP_SoqlStudioController.getFieldOptions('Account').isEmpty());
        Assert.isFalse(ADP_SoqlStudioController.getChildListOptions('Account').isEmpty());
        Assert.areEqual('PICKLIST', ADP_SoqlStudioController.getFieldChoices('Account', 'Industry').fieldType);
        Assert.areEqual('TEXT', ADP_SoqlStudioController.getFilterChoices('Account', 'Name', null).dataType);
        Assert.isFalse(ADP_SoqlStudioController.getDateLiteralChoices().isEmpty());
    }

    @IsTest
    static void turnsOurOwnProblemsIntoReadableMessages() {
        try {
            ADP_SoqlStudioController.getFieldOptions('No_Such_Object__c');
            Assert.fail('Expected an error for an unknown object.');
        } catch (AuraHandledException error) {
            Assert.isTrue(error.getMessage().contains('not found in this org'), 'Unexpected message: ' + error.getMessage());
        }
    }

    @IsTest
    static void previewsAQueryWithoutSavingAnything() {
        insert new Account(Name = 'Controller account');
        String criteriaJson = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id', 'Name' }).toJson();

        ADP_SoqlStudioDto.PreviewResult result = ADP_SoqlStudioController.previewQuery(criteriaJson);

        Assert.areEqual('SELECT Id, Name FROM Account', result.generatedSoql);
        Assert.isTrue(result.sampleJson.contains('Controller account'));
        Assert.areEqual(0, [SELECT COUNT() FROM ADP_Dataset__c]);
    }

    @IsTest
    static void writesTheQueryLiveAndReportsUnfinishedOnesAsText() {
        String complete = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id', 'Name' }).toJson();
        ADP_SoqlStudioDto.LiveQuery finished = ADP_SoqlStudioController.liveQuery(complete);
        Assert.areEqual('SELECT Id, Name FROM Account', finished.soql);
        Assert.isNull(finished.problem);

        ADP_SoqlStudioDto.LiveQuery unfinished = ADP_SoqlStudioController.liveQuery(ADP_SoqlTestData.recipe('Account', new List<String>()).toJson());
        Assert.isNull(unfinished.soql);
        Assert.isTrue(String.isNotBlank(unfinished.problem));

        ADP_SoqlStudioDto.LiveQuery unreadable = ADP_SoqlStudioController.liveQuery('not json');
        Assert.isNull(unreadable.soql);
        Assert.isTrue(String.isNotBlank(unreadable.problem));
    }

    @IsTest
    static void countsOnRequest() {
        insert new List<Account>{ new Account(Name = 'One'), new Account(Name = 'Two') };
        String criteriaJson = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' }).toJson();
        Assert.areEqual(2, ADP_SoqlStudioController.countQuery(criteriaJson));

        for (String badJson : new List<String>{ null, 'not json' }) {
            try {
                ADP_SoqlStudioController.countQuery(badJson);
                Assert.fail('Expected an error for: ' + badJson);
            } catch (AuraHandledException error) {
                Assert.isTrue(String.isNotBlank(error.getMessage()));
            }
        }
    }

    @IsTest
    static void countsASavedDataset() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            TestRequest request = new TestRequest();
            request.name = 'Count me';
            request.criteriaJson = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' }).toJson();
            Id datasetId = save(request).datasetId;
            insert new Account(Name = 'One');

            Assert.areEqual(1, ADP_SoqlStudioController.countDataset(datasetId));
            Assert.areEqual(1, ADP_SoqlStudioController.loadDataset(datasetId).lastPreviewCount);

            Id unknownId = ADP_DatasetTestData.unknownDatasetId();
            try {
                ADP_SoqlStudioController.countDataset(unknownId);
                Assert.fail('Expected an error for an unknown dataset.');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('could not be found'));
            }
        }
    }

    @IsTest
    static void previewRefusesUnreadableOrInvalidChoices() {
        for (String badJson : new List<String>{ null, 'not json', ADP_SoqlTestData.recipe('Account', new List<String>{ 'No_Such_Field__c' }).toJson() }) {
            try {
                ADP_SoqlStudioController.previewQuery(badJson);
                Assert.fail('Expected an error for: ' + badJson);
            } catch (AuraHandledException error) {
                Assert.isTrue(String.isNotBlank(error.getMessage()));
            }
        }
    }

    @IsTest
    static void saySoWhenNoQueryChoicesWereSent() {
        User designer = ADP_DatasetTestData.createUser(true);
        System.runAs(designer) {
            TestRequest request = new TestRequest();
            request.name = 'No choices';
            try {
                save(request);
                Assert.fail('Expected an error');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('no saved query choices'));
            }
        }
    }

    @IsTest
    static void savesAndReloadsADataset() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            TestRequest request = new TestRequest();
            request.name = 'Controller dataset';
            request.description = 'Saved by a test.';
            request.isActive = true;
            request.criteriaJson = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id', 'Name' }).toJson();

            ADP_SoqlStudioDto.SaveResult saved = save(request);
            Assert.isNotNull(saved.datasetId);
            Assert.areEqual('SELECT Id, Name FROM Account', saved.generatedSoql);

            ADP_SoqlStudioDto.DatasetDetails loaded = ADP_SoqlStudioController.loadDataset(saved.datasetId);
            Assert.areEqual('Controller dataset', loaded.name);
            Assert.areEqual('Saved by a test.', loaded.description);
            Assert.isTrue(loaded.isActive);
            Assert.isNotNull(loaded.lastValidatedOn);
            Assert.isTrue(String.isNotBlank(loaded.criteriaJson));
            // What is loaded must be usable as it is: it builds into the same query that was saved.
            Assert.areEqual(saved.generatedSoql, ADP_SoqlGenerator.generate(ADP_SoqlCriteria.fromJson(loaded.criteriaJson)));
        }
    }

    @IsTest
    static void saveRefusesPeopleWithoutThePermission() {
        User plainUser = ADP_DatasetTestData.createUser(false);

        System.runAs(plainUser) {
            TestRequest request = new TestRequest();
            request.name = 'Not allowed';
            request.criteriaJson = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' }).toJson();
            try {
                save(request);
                Assert.fail('Expected an error for a person without the permission.');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('ADP SOQL Designer permission'));
            }
            Assert.areEqual(0, [SELECT COUNT() FROM ADP_Dataset__c]);
        }
    }

    @IsTest
    static void switchesADatasetOnAndOffAndRefusesUnknownOnes() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            TestRequest request = new TestRequest();
            request.name = 'Switchable';
            request.criteriaJson = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' }).toJson();
            Id datasetId = save(request).datasetId;

            ADP_SoqlStudioDto.SaveResult switchedOn = ADP_SoqlStudioController.activateDataset(datasetId);
            Assert.areEqual(datasetId, switchedOn.datasetId);
            Assert.isTrue(ADP_SoqlStudioController.loadDataset(datasetId).isActive);

            ADP_SoqlStudioController.deactivateDataset(datasetId);
            Assert.isFalse(ADP_SoqlStudioController.loadDataset(datasetId).isActive);

            Id unknownId = ADP_DatasetTestData.unknownDatasetId();
            try {
                ADP_SoqlStudioController.activateDataset(unknownId);
                Assert.fail('Expected an error for an unknown dataset.');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('could not be found'));
            }
            try {
                ADP_SoqlStudioController.deactivateDataset(unknownId);
                Assert.fail('Expected an error for an unknown dataset.');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('could not be found'));
            }
        }
    }

    @IsTest
    static void loadingAnUnknownDatasetGivesAReadableMessage() {
        Id unknownId = ADP_DatasetTestData.unknownDatasetId();
        try {
            ADP_SoqlStudioController.loadDataset(unknownId);
            Assert.fail('Expected an error for an unknown dataset.');
        } catch (AuraHandledException error) {
            Assert.isTrue(error.getMessage().contains('could not be found'));
        }
    }

    @IsTest
    static void loadingWithoutAnIdGivesAReadableMessage() {
        try {
            ADP_SoqlStudioController.loadDataset(null);
            Assert.fail('Expected an error for a missing Id.');
        } catch (AuraHandledException error) {
            Assert.isTrue(error.getMessage().contains('could not be found'));
        }
    }
}