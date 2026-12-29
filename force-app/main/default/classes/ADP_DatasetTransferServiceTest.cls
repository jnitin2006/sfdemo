/**
 * Tests for ADP_DatasetTransferService: exporting datasets to a file and importing them back.
 *
 * These tests need the whole project deployed together (permission set, trigger, trigger setting).
 */
@IsTest
private class ADP_DatasetTransferServiceTest {

    @IsTest
    static void exportedDatasetsComeBackInAsSwitchedOffCopies() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            ADP_DatasetService.SaveRequest request = ADP_DatasetTestData.accountRequest('Travelling dataset');
            request.isActive = true;
            Id sourceId = ADP_DatasetService.save(request).datasetId;

            String fileText = ADP_DatasetTransferService.exportDatasets(new List<Id>{ sourceId });
            Assert.isTrue(fileText.contains('ADP_DATASET_EXPORT'));
            Assert.isFalse(fileText.contains(String.valueOf(sourceId)), 'The file must never hold record Ids.');

            // Pretend this is another org: the original is switched off and removed.
            ADP_DatasetService.switchOff(sourceId);
            delete [SELECT Id FROM ADP_Dataset__c WHERE Id = :sourceId];

            List<ADP_DatasetTransferService.ImportRow> rows =
                ADP_DatasetTransferService.importDatasets(fileText, ADP_DatasetTransferService.NameClashRule.SKIP);

            Assert.areEqual(1, rows.size());
            Assert.areEqual(ADP_DatasetTransferService.ImportStatus.CREATED, rows[0].status, rows[0].message);
            ADP_Dataset__c copy = [
                SELECT Name, Generated_SOQL__c, Is_Active__c, Last_Validated_On__c FROM ADP_Dataset__c LIMIT 1
            ];
            Assert.areEqual('Travelling dataset', copy.Name);
            Assert.areEqual('SELECT Id, Name FROM Account', copy.Generated_SOQL__c);
            Assert.isFalse(copy.Is_Active__c, 'Imported datasets always arrive switched off.');
            Assert.isNotNull(copy.Last_Validated_On__c);
        }
    }

    @IsTest
    static void aSameNameIsSkippedOrReplacedAsChosen() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            Id existingId = ADP_DatasetService.save(ADP_DatasetTestData.accountRequest('Twin')).datasetId;
            String fileText = ADP_DatasetTransferService.exportDatasets(new List<Id>{ existingId });

            List<ADP_DatasetTransferService.ImportRow> skipped =
                ADP_DatasetTransferService.importDatasets(fileText, ADP_DatasetTransferService.NameClashRule.SKIP);
            Assert.areEqual(ADP_DatasetTransferService.ImportStatus.SKIPPED, skipped[0].status);
            Assert.areEqual(1, [SELECT COUNT() FROM ADP_Dataset__c]);

            List<ADP_DatasetTransferService.ImportRow> replaced =
                ADP_DatasetTransferService.importDatasets(fileText, ADP_DatasetTransferService.NameClashRule.REPLACE);
            Assert.areEqual(ADP_DatasetTransferService.ImportStatus.REPLACED, replaced[0].status, replaced[0].message);
            Assert.areEqual(1, [SELECT COUNT() FROM ADP_Dataset__c]);
            Assert.areEqual(existingId, [SELECT Id FROM ADP_Dataset__c LIMIT 1].Id);
        }
    }

    @IsTest
    static void aSwitchedOnDatasetIsNeverReplaced() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            ADP_DatasetService.SaveRequest request = ADP_DatasetTestData.accountRequest('Locked twin');
            request.isActive = true;
            Id existingId = ADP_DatasetService.save(request).datasetId;
            String fileText = ADP_DatasetTransferService.exportDatasets(new List<Id>{ existingId });

            List<ADP_DatasetTransferService.ImportRow> rows =
                ADP_DatasetTransferService.importDatasets(fileText, ADP_DatasetTransferService.NameClashRule.REPLACE);

            Assert.areEqual(ADP_DatasetTransferService.ImportStatus.SKIPPED, rows[0].status);
            Assert.isTrue(rows[0].message.contains('switched on'));
        }
    }

    @IsTest
    static void oneBadDatasetDoesNotStopTheOthers() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            ADP_DatasetTransferService.TransferFile file = new ADP_DatasetTransferService.TransferFile();
            file.datasets.add(item('Good one', ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' })));
            file.datasets.add(item('Bad field', ADP_SoqlTestData.recipe('Account', new List<String>{ 'No_Such_Field__c' })));
            file.datasets.add(item('Bad object', ADP_SoqlTestData.recipe('No_Such_Object__c', new List<String>{ 'Id' })));
            file.datasets.add(item(null, ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' })));
            file.datasets.add(null);

            List<ADP_DatasetTransferService.ImportRow> rows =
                ADP_DatasetTransferService.importDatasets(JSON.serialize(file), ADP_DatasetTransferService.NameClashRule.SKIP);

            Assert.areEqual(5, rows.size());
            Assert.areEqual(ADP_DatasetTransferService.ImportStatus.CREATED, rows[0].status, rows[0].message);
            Assert.areEqual(ADP_DatasetTransferService.ImportStatus.FAILED, rows[1].status);
            Assert.isTrue(rows[1].message.contains('was not found'));
            Assert.areEqual(ADP_DatasetTransferService.ImportStatus.FAILED, rows[2].status);
            Assert.areEqual(ADP_DatasetTransferService.ImportStatus.FAILED, rows[3].status);
            Assert.areEqual(ADP_DatasetTransferService.ImportStatus.FAILED, rows[4].status);
            Assert.areEqual(1, [SELECT COUNT() FROM ADP_Dataset__c], 'Only the good dataset is saved.');
        }
    }

    @IsTest
    static void refusesUnusableFiles() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            assertImportRefused(null, 'file is empty');
            assertImportRefused('   ', 'file is empty');
            assertImportRefused('not json at all', 'could not be read');
            assertImportRefused('{"fileType":"SOMETHING_ELSE","formatVersion":1}', 'not a SOQL Studio export');
            assertImportRefused('{"fileType":"ADP_DATASET_EXPORT","formatVersion":99,"datasets":[]}', 'different version');
            assertImportRefused('{"fileType":"ADP_DATASET_EXPORT","formatVersion":1,"datasets":[]}', 'no datasets');

            ADP_DatasetTransferService.TransferFile tooMany = new ADP_DatasetTransferService.TransferFile();
            for (Integer index = 0; index <= ADP_DatasetTransferService.MAX_IMPORT_COUNT; index++) {
                tooMany.datasets.add(item('Dataset ' + index, ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id' })));
            }
            assertImportRefused(JSON.serialize(tooMany), 'at most');
        }
    }

    @IsTest
    static void onlyDesignersCanImportAndNothingChosenCannotBeExported() {
        User plainUser = ADP_DatasetTestData.createUser(false);

        System.runAs(plainUser) {
            assertImportRefused('{}', 'ADP SOQL Designer permission');
            try {
                ADP_DatasetTransferService.exportDatasets(new List<Id>());
                Assert.fail('Exporting nothing must be refused.');
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'at least one dataset');
            }
            try {
                ADP_DatasetTransferService.exportDatasets(new List<Id>{ ADP_DatasetTestData.unknownDatasetId() });
                Assert.fail('Exporting datasets that cannot be seen must be refused.');
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'could not be found');
            }
        }
    }

    private static ADP_DatasetTransferService.TransferDataset item(String name, ADP_SoqlCriteria criteria) {
        ADP_DatasetTransferService.TransferDataset result = new ADP_DatasetTransferService.TransferDataset();
        result.name = name;
        result.objectApiName = criteria.baseObject;
        result.criteria = criteria;
        return result;
    }

    private static void assertImportRefused(String fileText, String expectedText) {
        try {
            ADP_DatasetTransferService.importDatasets(fileText, ADP_DatasetTransferService.NameClashRule.SKIP);
            Assert.fail('Expected a rejection containing: ' + expectedText);
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, expectedText);
        }
    }
}