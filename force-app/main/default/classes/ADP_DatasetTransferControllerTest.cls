/** Tests for ADP_DatasetTransferController: the doorway for the Dataset Transfer screen. */
@IsTest
private class ADP_DatasetTransferControllerTest {

    @IsTest
    static void listsExportsAndImportsDatasets() {
        User designer = ADP_DatasetTestData.createUser(true);

        System.runAs(designer) {
            Id datasetId = ADP_DatasetService.save(ADP_DatasetTestData.accountRequest('Controller transfer')).datasetId;

            List<ADP_DatasetTransferController.DatasetRow> listed = ADP_DatasetTransferController.getDatasets();
            Assert.areEqual(1, listed.size());
            Assert.areEqual('Controller transfer', listed[0].name);
            Assert.areEqual('Account', listed[0].objectApiName);
            Assert.isFalse(listed[0].isActive);

            String fileText = ADP_DatasetTransferController.exportDatasets(new List<Id>{ datasetId });

            List<ADP_DatasetTransferController.ImportResultRow> skipped =
                ADP_DatasetTransferController.importDatasets(fileText, 'SKIP');
            Assert.areEqual('SKIPPED', skipped[0].status);

            List<ADP_DatasetTransferController.ImportResultRow> replaced =
                ADP_DatasetTransferController.importDatasets(fileText, 'REPLACE');
            Assert.areEqual('REPLACED', replaced[0].status, replaced[0].message);
            Assert.areEqual('Controller transfer', replaced[0].name);
        }
    }

    @IsTest
    static void turnsProblemsIntoReadableMessages() {
        User plainUser = ADP_DatasetTestData.createUser(false);

        System.runAs(plainUser) {
            try {
                ADP_DatasetTransferController.exportDatasets(null);
                Assert.fail('Expected an error.');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('at least one dataset'));
            }
            try {
                ADP_DatasetTransferController.importDatasets('{}', 'SKIP');
                Assert.fail('Expected an error.');
            } catch (AuraHandledException error) {
                Assert.isTrue(error.getMessage().contains('ADP SOQL Designer permission'));
            }
        }
    }
}