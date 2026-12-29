/**
 * Tests for ADP_DatasetService: SOQL Studio's save button.
 *
 * These tests need the ADP SOQL Designer permission set, the ADP_DatasetTrigger and the
 * Trigger_Setting__mdt record "ADP_Dataset_Guard" to be deployed together with the classes.
 */
@IsTest
private class ADP_DatasetServiceTest {

    @IsTest
    static void savesANewDatasetAndStampsIt() {
        User designer = ADP_DatasetTestData.createUser(true);
        ADP_DatasetService.SaveResult result;

        System.runAs(designer) {
            result = ADP_DatasetService.save(ADP_DatasetTestData.accountRequest('New dataset'));
        }

        Assert.isNotNull(result.datasetId);
        Assert.areEqual('SELECT Id, Name FROM Account', result.generatedSoql);

        ADP_Dataset__c saved = ADP_DatasetSelector.selectById(result.datasetId);
        Assert.areEqual('New dataset', saved.Name);
        Assert.areEqual('Account', saved.Object_API_Name__c);
        Assert.areEqual('SELECT Id, Name FROM Account', saved.Generated_SOQL__c);
        Assert.isNotNull(saved.Last_Validated_On__c);
        Assert.isNull(saved.Last_Preview_Count__c, 'Saving does not count records; the Count button does.');
        Assert.isFalse(saved.Is_Active__c);
        Assert.isNull(ADP_DatasetConsistencyChecker.findProblem(saved));
        Assert.isFalse(ADP_DatasetService.isAuthorizedWrite(), 'The lock must be closed again after saving.');
    }

    @IsTest
    static void warnsWhenTheQueryFindsNothing() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            ADP_DatasetService.SaveResult empty = ADP_DatasetService.save(ADP_DatasetTestData.accountRequest('Empty result'));
            Assert.areEqual(1, empty.warnings.size());
            Assert.isTrue(empty.warnings[0].contains('finds no records'));

            insert new Account(Name = 'An account');
            ADP_DatasetService.SaveResult found = ADP_DatasetService.save(ADP_DatasetTestData.accountRequest('Has results'));
            Assert.isTrue(found.warnings.isEmpty());
        }
    }

    @IsTest
    static void changesAnExistingDataset() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            ADP_DatasetService.SaveResult first = ADP_DatasetService.save(ADP_DatasetTestData.accountRequest('Before'));

            ADP_DatasetService.SaveRequest change = ADP_DatasetTestData.accountRequest('After');
            change.datasetId = first.datasetId;
            change.isActive = true;
            change.criteria = ADP_SoqlTestData.recipe('Contact', new List<String>{ 'Id', 'LastName' });
            ADP_DatasetService.SaveResult second = ADP_DatasetService.save(change);

            Assert.areEqual(first.datasetId, second.datasetId);
            ADP_Dataset__c saved = ADP_DatasetSelector.selectById(first.datasetId);
            Assert.areEqual('After', saved.Name);
            Assert.areEqual('Contact', saved.Object_API_Name__c);
            Assert.areEqual('SELECT Id, LastName FROM Contact', saved.Generated_SOQL__c);
            Assert.isTrue(saved.Is_Active__c);
            Assert.areEqual(1, [SELECT COUNT() FROM ADP_Dataset__c]);
        }
    }

    @IsTest
    static void refusesPeopleWithoutTheDesignerPermission() {
        User plainUser = ADP_DatasetTestData.createUser(false);

        System.runAs(plainUser) {
            assertRefused(ADP_DatasetTestData.accountRequest('Not allowed'), 'ADP SOQL Designer permission');
            Assert.areEqual(0, [SELECT COUNT() FROM ADP_Dataset__c]);
        }
    }

    @IsTest
    static void refusesIncompleteRequests() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            assertRefused(null, 'Give the dataset a name');
            assertRefused(ADP_DatasetTestData.accountRequest(null), 'Give the dataset a name');
            assertRefused(ADP_DatasetTestData.accountRequest('   '), 'Give the dataset a name');
            assertRefused(ADP_DatasetTestData.accountRequest('x'.repeat(81)), 'at most 80 characters');

            ADP_DatasetService.SaveRequest noQuery = ADP_DatasetTestData.accountRequest('No query');
            noQuery.criteria = null;
            assertRefused(noQuery, 'Build the query in SOQL Studio');

            ADP_DatasetService.SaveRequest unknownDataset = ADP_DatasetTestData.accountRequest('Unknown');
            unknownDataset.datasetId = ADP_DatasetTestData.unknownDatasetId();
            assertRefused(unknownDataset, 'could not be found');

            Assert.areEqual(0, [SELECT COUNT() FROM ADP_Dataset__c]);
        }
    }

    @IsTest
    static void savesNothingWhenTheQueryFailsItsChecks() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            ADP_DatasetService.SaveRequest badField = ADP_DatasetTestData.accountRequest('Bad field');
            badField.criteria = ADP_SoqlTestData.recipe('Account', new List<String>{ 'No_Such_Field__c' });
            assertRefused(badField, 'was not found');

            ADP_DatasetService.SaveRequest badFilter = ADP_DatasetTestData.accountRequest('Bad filter');
            badFilter.criteria.filter = ADP_SoqlTestData.filterGroup(ADP_SoqlCriteria.LogicalOperator.ALL_OF, new List<ADP_SoqlCriteria.FilterCondition>{
                ADP_SoqlTestData.condition('Name', ADP_SoqlCriteria.ComparisonOperator.GREATER_THAN, ADP_SoqlTestData.num('5'))
            });
            assertRefused(badFilter, 'does not fit that field');

            Assert.areEqual(0, [SELECT COUNT() FROM ADP_Dataset__c]);
            Assert.isFalse(ADP_DatasetService.isAuthorizedWrite());
        }
    }

    @IsTest
    static void theLockIsClosedAgainEvenWhenTheSaveIsRefused() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            // A dataset name that is too long for the database field passes our checks but fails the save itself.
            ADP_DatasetService.SaveRequest request = ADP_DatasetTestData.accountRequest('Fine name');
            request.description = 'd'.repeat(32001);
            assertRefused(request, 'could not be saved');
            Assert.isFalse(ADP_DatasetService.isAuthorizedWrite());
            Assert.areEqual(0, [SELECT COUNT() FROM ADP_Dataset__c]);
        }
    }

    @IsTest
    static void anActiveDatasetCannotBeChanged() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            ADP_DatasetService.SaveRequest request = ADP_DatasetTestData.accountRequest('Frozen');
            request.isActive = true;
            ADP_DatasetService.SaveResult saved = ADP_DatasetService.save(request);
            Assert.isTrue(ADP_DatasetSelector.selectById(saved.datasetId).Is_Active__c);

            ADP_DatasetService.SaveRequest change = ADP_DatasetTestData.accountRequest('Changed');
            change.datasetId = saved.datasetId;
            assertRefused(change, 'switched on');
            Assert.areEqual('Frozen', ADP_DatasetSelector.selectById(saved.datasetId).Name);
        }
    }

    @IsTest
    static void switchingOffMakesADatasetEditableAgain() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            ADP_DatasetService.SaveRequest request = ADP_DatasetTestData.accountRequest('Round trip');
            request.isActive = true;
            Id datasetId = ADP_DatasetService.save(request).datasetId;

            ADP_DatasetService.switchOff(datasetId);
            Assert.isFalse(ADP_DatasetSelector.selectById(datasetId).Is_Active__c);

            ADP_DatasetService.SaveRequest change = ADP_DatasetTestData.accountRequest('Edited after switch off');
            change.datasetId = datasetId;
            ADP_DatasetService.save(change);
            Assert.areEqual('Edited after switch off', ADP_DatasetSelector.selectById(datasetId).Name);

            // Switching off something that is already off does nothing and does not fail.
            ADP_DatasetService.switchOff(datasetId);
        }
    }

    @IsTest
    static void switchingOnChecksTheQueryAgainAndStampsIt() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            Id datasetId = ADP_DatasetService.save(ADP_DatasetTestData.accountRequest('Switch on later')).datasetId;
            Datetime firstStamp = ADP_DatasetSelector.selectById(datasetId).Last_Validated_On__c;
            insert new Account(Name = 'An account');

            ADP_DatasetService.SaveResult result = ADP_DatasetService.switchOn(datasetId);

            ADP_Dataset__c saved = ADP_DatasetSelector.selectById(datasetId);
            Assert.isTrue(saved.Is_Active__c);
            Assert.isTrue(saved.Last_Validated_On__c >= firstStamp);
            Assert.isNull(saved.Last_Preview_Count__c, 'Switching on does not count records.');
            Assert.isTrue(result.warnings.isEmpty());

            try {
                ADP_DatasetService.switchOn(datasetId);
                Assert.fail('A dataset that is already on cannot be switched on again.');
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'switched on');
            }
        }
    }

    @IsTest
    static void onlyDesignersCanSwitchDatasetsOnOrOff() {
        User designer = ADP_DatasetTestData.createUser(true);
        User plainUser = ADP_DatasetTestData.createUser(false);
        Id datasetId;
        System.runAs(designer) {
            datasetId = ADP_DatasetService.save(ADP_DatasetTestData.accountRequest('Guarded')).datasetId;
        }

        System.runAs(plainUser) {
            try {
                ADP_DatasetService.switchOn(datasetId);
                Assert.fail('A person without the designer permission must not switch a dataset on.');
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'ADP SOQL Designer permission');
            }
            try {
                ADP_DatasetService.switchOff(datasetId);
                Assert.fail('A person without the designer permission must not switch a dataset off.');
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'ADP SOQL Designer permission');
            }
        }
    }

    @IsTest
    static void countingIsItsOwnStepAndOnlyRemembersForSwitchedOffDatasets() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            Id datasetId = ADP_DatasetService.save(ADP_DatasetTestData.accountRequest('Counted')).datasetId;
            insert new List<Account>{ new Account(Name = 'A'), new Account(Name = 'B') };

            Assert.areEqual(2, ADP_DatasetService.countRecords(datasetId));
            Assert.areEqual(2, ADP_DatasetSelector.selectById(datasetId).Last_Preview_Count__c);

            ADP_DatasetService.switchOn(datasetId);
            insert new Account(Name = 'C');
            Assert.areEqual(3, ADP_DatasetService.countRecords(datasetId), 'A switched-on dataset can still be counted.');
            Assert.isNull(ADP_DatasetSelector.selectById(datasetId).Last_Preview_Count__c, 'Switching on cleared the old count and a frozen dataset cannot store a new one.');
        }
    }

    @IsTest
    static void countingDoesNotRememberAnythingForPeopleWithoutThePermission() {
        User designer = ADP_DatasetTestData.createUser(true);
        User plainUser = ADP_DatasetTestData.createUser(false);
        Id datasetId;
        System.runAs(designer) {
            datasetId = ADP_DatasetService.save(ADP_DatasetTestData.accountRequest('Read only count')).datasetId;
        }

        System.runAs(plainUser) {
            Assert.areEqual(0, ADP_DatasetService.countRecords(datasetId));
            Assert.isNull(ADP_DatasetSelector.selectById(datasetId).Last_Preview_Count__c);

            Id unknownId = ADP_DatasetTestData.unknownDatasetId();
            try {
                ADP_DatasetService.countRecords(unknownId);
                Assert.fail('Expected an error for an unknown dataset.');
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'could not be found');
            }
        }
    }

    @IsTest
    static void changesAreWrittenToTheLogbook() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            ADP_DatasetService.SaveRequest request = ADP_DatasetTestData.accountRequest('Logged');
            request.isActive = true;
            Id datasetId = ADP_DatasetService.save(request).datasetId;
            ADP_DatasetService.switchOff(datasetId);

            List<ADP_Log__c> logs = [
                SELECT Level__c, Message__c, Component__c FROM ADP_Log__c
                WHERE Related_Record_Id__c = :String.valueOf(datasetId) ORDER BY CreatedDate, Id
            ];
            Assert.areEqual(2, logs.size());
            Assert.areEqual('Info', logs[0].Level__c);
            Assert.isTrue(logs[0].Message__c.contains('saved'));
            Assert.isTrue(logs[1].Message__c.contains('switched off'));
            Assert.areEqual('ADP_DatasetService', logs[0].Component__c);
        }
    }

    private static void assertRefused(ADP_DatasetService.SaveRequest request, String expectedText) {
        try {
            ADP_DatasetService.save(request);
            Assert.fail('Expected a rejection containing: ' + expectedText);
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, expectedText);
        }
    }
}