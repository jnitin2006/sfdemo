/**
 * The instructions for one CSV import, built by the csvImportWizard component (CRM-TEST-005).
 *
 * Column numbers point at the CSV header row and start at 0. Nothing in here is trusted:
 * CsvImportProcessor checks every value against the schema and the running user's access before use.
 */
public with sharing class CsvImportRequest {

    public static final String OPERATION_INSERT = 'Insert';
    public static final String OPERATION_UPDATE = 'Update';
    public static final String OPERATION_UPSERT = 'Upsert';
    public static final String OPERATION_DELETE = 'Delete';

    /** API name of the object to import into, for example Contact. */
    public String objectApiName;
    /** Insert, Update, Upsert or Delete. */
    public String operation;
    /** The CSV header row. */
    public List<String> headers;
    /** Which column fills which field. Not used for Delete. */
    public List<Mapping> mappings;
    /** Field that identifies existing records for Update, Upsert and Delete: Id or an External ID or unique field. */
    public String matchField;
    /** Column holding the matchField value. */
    public Integer matchColumn;
    /** Date format used in the file. See CsvImportValueConverter. */
    public String dateFormat;
    /** When true, blank cells clear the field on Update and Upsert. When false, blank cells are ignored. */
    public Boolean blanksClearFields;
    /** Rows saved per batch run. */
    public Integer batchSize;
    /** The staged row files (ContentVersion Ids), in file order. */
    public List<Id> partIds;
    /** Name of the uploaded file, used in log messages. */
    public String fileName;

    /** One column-to-field mapping. */
    public class Mapping {
        /** Column number in the CSV. */
        public Integer column;
        /** Field to fill. */
        public String fieldApiName;
        /** For lookup fields: the parent object to search (needed when the lookup can point at several objects). */
        public String parentObject;
        /** For lookup fields: the parent field to match the cell value against. Blank or Id means the cell holds the Id. */
        public String parentMatchField;
    }

    /**
     * Reads a request sent by the component.
     * @param requestJson The request as JSON.
     * @return The request.
     */
    public static CsvImportRequest parse(String requestJson) {
        if (String.isBlank(requestJson)) {
            throw new CsvImportException('The import request is empty.');
        }
        try {
            return (CsvImportRequest) JSON.deserialize(requestJson, CsvImportRequest.class);
        } catch (JSONException badJson) {
            throw new CsvImportException('The import request could not be read.');
        }
    }
}
