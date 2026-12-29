/**
 * Moves datasets between orgs: turns datasets into a file (export) and files back into datasets (import).
 *
 * Why it exists: datasets are records, not setup, so they do not travel with a normal deployment. The file
 * holds only the choices made in SOQL Studio (name, description, object and the saved query choices), never
 * Ids, so it works in any org. Importing goes through the very same save as SOQL Studio, which means every
 * imported dataset is fully checked in the new org, and always arrives switched off.
 *
 * !Tested-By: ADP_DatasetTransferServiceTest
 */
public with sharing class ADP_DatasetTransferService {

    /** What to do when an imported dataset has the same name as one that already exists. */
    public enum NameClashRule { SKIP, REPLACE }

    /** How one imported dataset turned out. */
    public enum ImportStatus { CREATED, REPLACED, SKIPPED, FAILED }

    /** Most datasets one import file may hold (each one runs the full checks, which use up limits). */
    public static final Integer MAX_IMPORT_COUNT = 20;

    private static final String FILE_TYPE = 'ADP_DATASET_EXPORT';
    private static final Integer FORMAT_VERSION = 1;
    private static final String COMPONENT = 'ADP_DatasetTransferService';

    /** The file as a whole. */
    public class TransferFile {
        public String fileType = FILE_TYPE;
        public Integer formatVersion = FORMAT_VERSION;
        public String exportedOn;
        public List<TransferDataset> datasets = new List<TransferDataset>();
    }

    /** One dataset inside the file. */
    public class TransferDataset {
        public String name;
        public String description;
        public String objectApiName;
        public ADP_SoqlCriteria criteria;
    }

    /** The result for one dataset of an import. */
    public class ImportRow {
        public String name;
        public ImportStatus status;
        public String message;
    }

    /**
     * Builds the export file for the chosen datasets.
     * @param datasetIds The datasets to export.
     * @return The file text (JSON).
     * @throws ADP_SoqlException when nothing is chosen or none of the datasets can be seen.
     */
    public static String exportDatasets(List<Id> datasetIds) {
        if (datasetIds == null || datasetIds.isEmpty()) {
            throw new ADP_SoqlException('Choose at least one dataset to export.');
        }
        List<ADP_Dataset__c> datasets = ADP_DatasetSelector.selectByIds(new Set<Id>(datasetIds));
        if (datasets.isEmpty()) {
            throw new ADP_SoqlException('The chosen datasets could not be found, or you cannot see them. Reload and try again.');
        }

        TransferFile file = new TransferFile();
        file.exportedOn = System.now().formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'Z\'');
        for (ADP_Dataset__c dataset : datasets) {
            TransferDataset item = new TransferDataset();
            item.name = dataset.Name;
            item.description = dataset.Description__c;
            item.objectApiName = dataset.Object_API_Name__c;
            item.criteria = ADP_SoqlCriteria.fromJson(dataset.Criteria_JSON__c);
            file.datasets.add(item);
        }
        Logger.forComponent(COMPONENT).info('Exported ' + file.datasets.size() + ' dataset(s) by ' + UserInfo.getName() + '.', null);
        Logger.flushMessages();
        return JSON.serializePretty(file, true);
    }

    /**
     * Reads an export file and creates (or replaces) the datasets in it. One dataset failing never stops the others.
     * @param fileText The text of the export file.
     * @param clashRule What to do when a dataset with the same name already exists.
     * @return One result per dataset in the file.
     * @throws ADP_SoqlException when the person is not a designer, or the file cannot be used at all.
     */
    public static List<ImportRow> importDatasets(String fileText, NameClashRule clashRule) {
        ADP_DatasetService.requireDesigner();
        TransferFile file = readFile(fileText);

        Map<String, ADP_Dataset__c> existingByName = findExisting(file.datasets);
        List<ImportRow> rows = new List<ImportRow>();
        for (TransferDataset item : file.datasets) {
            rows.add(importOne(item, existingByName.get(item?.name?.toLowerCase()), clashRule));
        }
        return rows;
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    /** Reads and sanity-checks the file before anything is imported. */
    private static TransferFile readFile(String fileText) {
        if (String.isBlank(fileText)) {
            throw new ADP_SoqlException('The file is empty. Choose a file that was exported from SOQL Studio.');
        }
        TransferFile file;
        try {
            file = (TransferFile) JSON.deserialize(fileText, TransferFile.class);
        } catch (Exception error) {
            throw new ADP_SoqlException('That file could not be read. Choose a file that was exported from SOQL Studio.');
        }
        if (file == null || file.fileType != FILE_TYPE) {
            throw new ADP_SoqlException('That file is not a SOQL Studio export. Choose a file that was exported from SOQL Studio.');
        }
        if (file.formatVersion != FORMAT_VERSION) {
            throw new ADP_SoqlException('That file was made by a different version of Async Data Pro and cannot be imported here.');
        }
        if (file.datasets == null || file.datasets.isEmpty()) {
            throw new ADP_SoqlException('The file has no datasets in it.');
        }
        if (file.datasets.size() > MAX_IMPORT_COUNT) {
            throw new ADP_SoqlException(
                'The file has ' + file.datasets.size() + ' datasets. Import at most ' + MAX_IMPORT_COUNT + ' at a time: split the file or export fewer datasets.'
            );
        }
        return file;
    }

    /** Looks up all names in one query (never one query per dataset). Names are matched ignoring letter case. */
    private static Map<String, ADP_Dataset__c> findExisting(List<TransferDataset> items) {
        Set<String> names = new Set<String>();
        for (TransferDataset item : items) {
            if (item != null && String.isNotBlank(item.name)) {
                names.add(item.name);
            }
        }
        Map<String, ADP_Dataset__c> result = new Map<String, ADP_Dataset__c>();
        for (ADP_Dataset__c existing : ADP_DatasetSelector.selectByNames(names)) {
            result.put(existing.Name.toLowerCase(), existing);
        }
        return result;
    }

    /** Imports one dataset and describes what happened, turning any refusal into a plain message. */
    private static ImportRow importOne(TransferDataset item, ADP_Dataset__c existing, NameClashRule clashRule) {
        ImportRow row = new ImportRow();
        row.name = item?.name;

        if (item == null || String.isBlank(item.name) || item.criteria == null) {
            return finish(row, ImportStatus.FAILED, 'This entry has no name or no saved query choices, so it was skipped.');
        }
        if (existing != null && clashRule == NameClashRule.SKIP) {
            return finish(row, ImportStatus.SKIPPED, 'A dataset with this name already exists. Choose "Replace" to overwrite it.');
        }
        if (existing != null && existing.Is_Active__c == true) {
            return finish(row, ImportStatus.SKIPPED, 'A dataset with this name exists and is switched on, so it cannot be replaced. Switch it off first.');
        }

        ADP_DatasetService.SaveRequest request = new ADP_DatasetService.SaveRequest();
        request.datasetId = existing?.Id;
        request.name = item.name;
        request.description = item.description;
        request.isActive = false;
        request.criteria = item.criteria;
        try {
            ADP_DatasetService.save(request);
            return finish(row, existing == null ? ImportStatus.CREATED : ImportStatus.REPLACED,
                existing == null ? 'Created. It is switched off until you switch it on.' : 'Replaced. It is switched off until you switch it on.');
        } catch (ADP_SoqlException error) {
            Logger.forComponent(COMPONENT).warn('Import of "' + item.name + '" was refused: ' + error.getMessage(), null);
            Logger.flushMessages();
            return finish(row, ImportStatus.FAILED, error.getMessage());
        }
    }

    private static ImportRow finish(ImportRow row, ImportStatus status, String message) {
        row.status = status;
        row.message = message;
        return row;
    }
}