/**
 * The doorway between the Dataset Transfer screen and the Apex code behind it.
 *
 * Why it exists: Lightning components can only talk to Apex through methods like these. Each method hands
 * the request to the transfer service and turns any problem into a message the screen can show as it is.
 * There is no business logic here.
 *
 * !Tested-By: ADP_DatasetTransferControllerTest
 */
public with sharing class ADP_DatasetTransferController {

    /** The exact words the screen sends for "replace datasets that already exist". */
    private static final String REPLACE = 'REPLACE';

    /** One dataset in the export pick list. */
    public class DatasetRow {
        @AuraEnabled public Id datasetId;
        @AuraEnabled public String name;
        @AuraEnabled public String objectApiName;
        @AuraEnabled public Boolean isActive;
        @AuraEnabled public Decimal lastPreviewCount;
    }

    /** One line of the import result. */
    public class ImportResultRow {
        @AuraEnabled public String name;
        /** CREATED, REPLACED, SKIPPED or FAILED. */
        @AuraEnabled public String status;
        @AuraEnabled public String message;
    }

    /**
     * Lists the datasets the person can see, for the export pick list.
     * @return The datasets, ordered by name.
     */
    @AuraEnabled(cacheable=true)
    public static List<DatasetRow> getDatasets() {
        try {
            List<DatasetRow> rows = new List<DatasetRow>();
            for (ADP_Dataset__c dataset : ADP_DatasetSelector.selectAllForList()) {
                DatasetRow row = new DatasetRow();
                row.datasetId = dataset.Id;
                row.name = dataset.Name;
                row.objectApiName = dataset.Object_API_Name__c;
                row.isActive = dataset.Is_Active__c;
                row.lastPreviewCount = dataset.Last_Preview_Count__c;
                rows.add(row);
            }
            return rows;
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_DatasetTransferController');
        }
    }

    /**
     * Builds the export file for the chosen datasets.
     * @param datasetIds The datasets to export.
     * @return The file text.
     */
    @AuraEnabled
    public static String exportDatasets(List<Id> datasetIds) {
        try {
            return ADP_DatasetTransferService.exportDatasets(datasetIds);
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_DatasetTransferController');
        }
    }

    /**
     * Imports the datasets in an export file.
     * @param fileText The text of the export file.
     * @param onNameClash REPLACE to overwrite switched-off datasets with the same name; anything else skips them.
     * @return One result per dataset in the file.
     */
    @AuraEnabled
    public static List<ImportResultRow> importDatasets(String fileText, String onNameClash) {
        try {
            ADP_DatasetTransferService.NameClashRule rule = onNameClash == REPLACE
                ? ADP_DatasetTransferService.NameClashRule.REPLACE
                : ADP_DatasetTransferService.NameClashRule.SKIP;

            List<ImportResultRow> rows = new List<ImportResultRow>();
            for (ADP_DatasetTransferService.ImportRow imported : ADP_DatasetTransferService.importDatasets(fileText, rule)) {
                ImportResultRow row = new ImportResultRow();
                row.name = imported.name;
                row.status = imported.status.name();
                row.message = imported.message;
                rows.add(row);
            }
            return rows;
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_DatasetTransferController');
        }
    }
}