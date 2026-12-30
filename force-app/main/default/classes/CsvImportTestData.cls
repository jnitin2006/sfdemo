/**
 * Shared test data for the CSV import tests (CRM-TEST-005).
 */
@IsTest
public class CsvImportTestData {

    public static final String ADMIN_PROFILE = 'System Administrator';
    public static final String STANDARD_PROFILE = 'Standard User';
    public static final String DELETE_PERMISSION_SET = 'CSV_Import_Delete';

    /** Creates and saves a user with the given profile and permission sets. */
    public static User createUser(String profileName, List<String> permissionSetNames) {
        Id profileId = [SELECT Id FROM Profile WHERE Name = :profileName WITH SYSTEM_MODE LIMIT 1].Id;
        String unique = 'csv' + System.currentTimeMillis() + Math.abs(Crypto.getRandomInteger());
        User user = new User(
            Alias = 'csvimp', LastName = 'CSV Importer', Email = 'csv.importer@example.com',
            Username = unique + '@csvimporttest.example.com', ProfileId = profileId,
            TimeZoneSidKey = 'America/Los_Angeles', LocaleSidKey = 'en_US', LanguageLocaleKey = 'en_US', EmailEncodingKey = 'UTF-8'
        );
        insert as system user;
        if (permissionSetNames != null && !permissionSetNames.isEmpty()) {
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (PermissionSet permissionSet : [SELECT Id FROM PermissionSet WHERE Name IN :permissionSetNames WITH SYSTEM_MODE]) {
                assignments.add(new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetId = permissionSet.Id));
            }
            insert as system assignments;
        }
        return user;
    }

    /** An administrator who may also delete with the import. */
    public static User adminWithDelete() {
        return createUser(ADMIN_PROFILE, new List<String>{ DELETE_PERMISSION_SET });
    }

    /** A request with the common defaults filled in. */
    public static CsvImportRequest request(String objectApiName, String operation, List<String> headers) {
        CsvImportRequest request = new CsvImportRequest();
        request.objectApiName = objectApiName;
        request.operation = operation;
        request.headers = headers;
        request.mappings = new List<CsvImportRequest.Mapping>();
        request.dateFormat = CsvImportValueConverter.FORMAT_ISO;
        request.blanksClearFields = false;
        request.batchSize = 200;
        request.fileName = 'test.csv';
        return request;
    }

    /** A column-to-field mapping. */
    public static CsvImportRequest.Mapping mapping(Integer column, String fieldApiName) {
        CsvImportRequest.Mapping mapping = new CsvImportRequest.Mapping();
        mapping.column = column;
        mapping.fieldApiName = fieldApiName;
        return mapping;
    }

    /** A lookup mapping that finds the parent by one of its fields. */
    public static CsvImportRequest.Mapping lookup(Integer column, String fieldApiName, String parentObject, String parentMatchField) {
        CsvImportRequest.Mapping mapping = mapping(column, fieldApiName);
        mapping.parentObject = parentObject;
        mapping.parentMatchField = parentMatchField;
        return mapping;
    }

    /** Stores rows as a part file owned by the running user, the way the screen does. */
    public static Id stagePart(String importKey, Integer partNumber, Integer startRow, List<List<String>> rows) {
        return CsvImportController.stageRows(importKey, partNumber, startRow, JSON.serialize(rows));
    }

    /** A Case with an SLA escalation record, used to test matching by a text External ID (Unique_Key__c). */
    public static Case_SLA_Escalation__c escalation(Id caseId, String uniqueKey, Integer level) {
        return new Case_SLA_Escalation__c(Case__c = caseId, Unique_Key__c = uniqueKey, Escalation_Level__c = level);
    }

    /** An Id of the given object that does not exist. */
    public static Id fakeId(Schema.SObjectType type) {
        return Id.valueOf(type.getDescribe().getKeyPrefix() + '000000000001');
    }

    /** The result files of an import job. */
    public static List<ContentVersion> resultFiles(Id jobId) {
        String titlePattern = CsvImportBatch.RESULT_TITLE_PREFIX + jobId + '%';
        return [
            SELECT Title, Description, VersionData FROM ContentVersion
            WHERE Title LIKE :titlePattern AND IsLatest = true
            WITH SYSTEM_MODE ORDER BY Title
        ];
    }
}
