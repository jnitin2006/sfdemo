/**
 * Server side of the csvImportWizard component (CRM-TEST-005).
 *
 * Steps: the screen reads the objects and fields it can offer, uploads the parsed rows in parts (stageRows),
 * starts the background import (startImport) and then polls for progress and result files (getImportStatus).
 *
 * Security: the class runs with sharing and every query and DML is in user mode. The request is re-validated on the
 * server, part files must belong to the running user, and job status is only returned for jobs the user started.
 * Error messages sent to the screen never include stack traces; unexpected failures are written to the log.
 */
public with sharing class CsvImportController {

    public static final Integer MAX_ROWS_PER_PART = 5000;

    private static final String COMPONENT = 'CsvImportController';
    private static final Pattern IMPORT_KEY = Pattern.compile('^[A-Za-z0-9-]{1,40}$');
    private static final String GENERIC_ERROR = 'Something went wrong. Ask your administrator to check the CSV import log.';
    private static final Set<String> FINISHED_STATUSES = new Set<String>{ 'Completed', 'Failed', 'Aborted' };

    /** Progress of an import, as shown on the screen. */
    public class ImportStatus {
        @AuraEnabled public String status;
        @AuraEnabled public Integer totalBatches;
        @AuraEnabled public Integer batchesProcessed;
        @AuraEnabled public Integer percent;
        @AuraEnabled public Boolean done;
        @AuraEnabled public String extendedStatus;
        @AuraEnabled public Integer processed;
        @AuraEnabled public Integer succeeded;
        @AuraEnabled public Integer failed;
        @AuraEnabled public List<ResultFile> files = new List<ResultFile>();
    }

    /** A result file the user can download. */
    public class ResultFile {
        @AuraEnabled public String title;
        @AuraEnabled public Id contentDocumentId;
        @AuraEnabled public Boolean isError;
    }

    /**
     * Lists the objects the user can import into.
     * @return Objects sorted by label.
     */
    @AuraEnabled(cacheable=true)
    public static List<CsvImportSchemaService.ObjectOption> getObjectOptions() {
        try {
            return CsvImportSchemaService.getObjects();
        } catch (Exception failure) {
            throw toAuraException(failure, false);
        }
    }

    /**
     * Lists the fields of an object that can be mapped or matched.
     * @param objectApiName The object.
     * @return Fields sorted by label, with Id first.
     */
    @AuraEnabled(cacheable=true)
    public static List<CsvImportSchemaService.FieldOption> getFieldOptions(String objectApiName) {
        try {
            return CsvImportSchemaService.getFields(objectApiName);
        } catch (Exception failure) {
            throw toAuraException(failure, false);
        }
    }

    /**
     * Lists the fields of a parent object that lookup values can be matched against.
     * @param objectApiName The parent object.
     * @return Matchable fields, with Id first.
     */
    @AuraEnabled(cacheable=true)
    public static List<CsvImportSchemaService.FieldOption> getParentMatchFields(String objectApiName) {
        try {
            return CsvImportSchemaService.getParentMatchFields(objectApiName);
        } catch (Exception failure) {
            throw toAuraException(failure, false);
        }
    }

    /**
     * Whether the user may delete records with the import.
     * @return True when the user has the CSV_Import_Delete custom permission.
     */
    @AuraEnabled
    public static Boolean canDelete() {
        return FeatureManagement.checkPermission(CsvImportProcessor.DELETE_PERMISSION);
    }

    /**
     * Stores one part of the parsed rows as a private file.
     * @param importKey A random key the screen creates for this import (letters, digits and dashes).
     * @param partNumber The part number, starting at 1.
     * @param startRow The file row number of the first row in this part (1 = first row after the header).
     * @param rowsJson The rows as a JSON list of lists of strings.
     * @return The part's ContentVersion Id.
     */
    @AuraEnabled
    public static Id stageRows(String importKey, Integer partNumber, Integer startRow, String rowsJson) {
        try {
            if (importKey == null || !IMPORT_KEY.matcher(importKey).matches() || partNumber == null || partNumber < 1
                    || startRow == null || startRow < 1) {
                throw new CsvImportException('The upload request is not valid.');
            }
            List<List<String>> rows = parseRows(rowsJson);
            ContentVersion part = new ContentVersion(
                Title = CsvImportBatch.PART_TITLE_PREFIX + importKey + ' ' + partNumber,
                PathOnClient = CsvImportBatch.PART_FILE_NAME,
                VersionData = Blob.valueOf(JSON.serialize(new CsvImportBatch.Part(startRow, rows))),
                Description = CsvImportBatch.ROWS_PREFIX + rows.size()
            );
            insert as user part;
            return part.Id;
        } catch (Exception failure) {
            throw toAuraException(failure, true);
        }
    }

    /**
     * Checks the request and starts the background import.
     * @param requestJson The CsvImportRequest as JSON.
     * @return The batch job Id.
     */
    @AuraEnabled
    public static Id startImport(String requestJson) {
        try {
            CsvImportRequest request = CsvImportRequest.parse(requestJson);
            new CsvImportProcessor(request);
            checkPartsOwned(request.partIds);
            Id jobId = Database.executeBatch(new CsvImportBatch(request), 1);
            Logger.forComponent(COMPONENT).info('CSV import started: ' + request.operation + ' ' + request.objectApiName
                + ' from "' + request.fileName + '" in ' + request.partIds.size() + ' part(s).', jobId);
            Logger.flushMessages();
            return jobId;
        } catch (Exception failure) {
            throw toAuraException(failure, true);
        }
    }

    /**
     * Reports the progress and result files of an import the user started.
     * @param jobId The batch job Id returned by startImport.
     * @return The status.
     */
    @AuraEnabled
    public static ImportStatus getImportStatus(Id jobId) {
        try {
            if (jobId == null || jobId.getSObjectType() != AsyncApexJob.SObjectType) {
                throw new CsvImportException('The import job was not found.');
            }
            Id userId = UserInfo.getUserId();
            // AsyncApexJob is not readable for most users, so this read runs in system mode. It stays safe because
            // the filter on CreatedById only returns jobs the running user started.
            List<AsyncApexJob> jobs = [
                SELECT Status, TotalJobItems, JobItemsProcessed, ExtendedStatus
                FROM AsyncApexJob
                WHERE Id = :jobId AND CreatedById = :userId
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            if (jobs.isEmpty()) {
                throw new CsvImportException('The import job was not found.');
            }
            return buildStatus(jobId, jobs[0]);
        } catch (Exception failure) {
            throw toAuraException(failure, true);
        }
    }

    // ---------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------

    @TestVisible
    private static ImportStatus buildStatus(Id jobId, AsyncApexJob job) {
        ImportStatus result = new ImportStatus();
        result.status = job.Status;
        result.totalBatches = job.TotalJobItems == null ? 0 : job.TotalJobItems;
        result.batchesProcessed = job.JobItemsProcessed == null ? 0 : job.JobItemsProcessed;
        result.percent = result.totalBatches == 0 ? 0 : (result.batchesProcessed * 100) / result.totalBatches;
        result.done = FINISHED_STATUSES.contains(job.Status);
        result.extendedStatus = job.ExtendedStatus;
        if (!result.done) {
            return result;
        }
        result.percent = 100;
        Id userId = UserInfo.getUserId();
        String titlePattern = CsvImportBatch.RESULT_TITLE_PREFIX + jobId + '%';
        for (ContentVersion file : [
            SELECT Title, ContentDocumentId, Description FROM ContentVersion
            WHERE Title LIKE :titlePattern AND OwnerId = :userId AND IsLatest = true
            WITH USER_MODE
            ORDER BY Title
        ]) {
            ResultFile resultFile = new ResultFile();
            resultFile.title = file.Title;
            resultFile.contentDocumentId = file.ContentDocumentId;
            resultFile.isError = file.Title.contains(CsvImportBatch.ERROR_SUFFIX);
            result.files.add(resultFile);
            if (String.isNotBlank(file.Description) && file.Description.startsWith('{')) {
                applySummary(result, file.Description);
            }
        }
        return result;
    }

    private static void applySummary(ImportStatus result, String summaryJson) {
        try {
            CsvImportBatch.Summary summary = (CsvImportBatch.Summary) JSON.deserialize(summaryJson, CsvImportBatch.Summary.class);
            result.processed = summary.processed;
            result.succeeded = summary.succeeded;
            result.failed = summary.failed;
        } catch (JSONException unreadable) {
            System.debug(LoggingLevel.WARN, 'CSV import summary could not be read: ' + unreadable.getMessage());
        }
    }

    private static List<List<String>> parseRows(String rowsJson) {
        List<List<String>> rows;
        try {
            rows = String.isBlank(rowsJson) ? null : (List<List<String>>) JSON.deserialize(rowsJson, List<List<String>>.class);
        } catch (JSONException badJson) {
            throw new CsvImportException('The uploaded rows could not be read.');
        }
        if (rows == null || rows.isEmpty() || rows.size() > MAX_ROWS_PER_PART) {
            throw new CsvImportException('Each upload must contain between 1 and ' + MAX_ROWS_PER_PART + ' rows.');
        }
        return rows;
    }

    private static void checkPartsOwned(List<Id> partIds) {
        if (partIds == null || partIds.isEmpty()) {
            throw new CsvImportException('There are no uploaded rows to import.');
        }
        Set<Id> requested = new Set<Id>(partIds);
        Id userId = UserInfo.getUserId();
        Integer owned = [
            SELECT COUNT() FROM ContentVersion
            WHERE Id IN :requested AND OwnerId = :userId
            WITH USER_MODE
        ];
        if (owned != requested.size() || requested.size() != partIds.size()) {
            throw new CsvImportException('Some uploaded rows could not be found. Start the import again.');
        }
    }

    /**
     * Turns a failure into a message that is safe to show.
     * @param failure The failure.
     * @param canSaveLog False in cacheable methods, which cannot save records; the failure then goes to the debug log.
     * @return The exception to throw.
     */
    private static AuraHandledException toAuraException(Exception failure, Boolean canSaveLog) {
        String message;
        if (failure instanceof CsvImportException) {
            message = failure.getMessage();
        } else if (canSaveLog) {
            Logger.forComponent(COMPONENT).error(failure, null);
            Logger.flushMessages();
            message = GENERIC_ERROR;
        } else {
            System.debug(LoggingLevel.ERROR, COMPONENT + ': ' + failure.getMessage());
            message = GENERIC_ERROR;
        }
        AuraHandledException handled = new AuraHandledException(message);
        handled.setMessage(message);
        return handled;
    }
}
