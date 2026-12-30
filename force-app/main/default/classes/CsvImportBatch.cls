/**
 * Runs a CSV import in the background (CRM-TEST-005).
 *
 * The screen uploads the rows as private "part" files (ContentVersion, at most 5,000 rows each). start() splits
 * those parts into slices of request.batchSize rows. Each execute() call (scope size 1) saves one slice through
 * CsvImportProcessor in user mode. Only one part is held in memory at a time, so large files stay within heap limits.
 *
 * Results are written as CSV files owned by the user who started the import:
 *   'CSV Import Result <jobId> - Successes'  Row Number, Record Id, Action
 *   'CSV Import Result <jobId> - Errors'     the original columns, Row Number, Error
 * Large results are split into numbered files. The last Successes file always exists; its Description holds the
 * totals as JSON so the screen can show them. finish() deletes the part files.
 */
public with sharing class CsvImportBatch implements Database.Batchable<Object>, Database.Stateful {

    public static final String RESULT_TITLE_PREFIX = 'CSV Import Result ';
    public static final String PART_TITLE_PREFIX = 'CSV Import Part ';
    public static final String PART_FILE_NAME = 'csv-import-part.json';
    public static final String ROWS_PREFIX = 'rows=';
    public static final String SUCCESS_SUFFIX = ' - Successes';
    public static final String ERROR_SUFFIX = ' - Errors';

    private static final String COMPONENT = 'CsvImportBatch';
    /** Results are written to a file once the buffer passes this many characters. Lowered by tests. */
    @TestVisible
    private static Integer maxBufferChars = 1000000;
    private static final String BOM = '\uFEFF';
    private static final String CRLF = '\r\n';

    private final CsvImportRequest request;
    private Integer processed = 0;
    private Integer succeeded = 0;
    private Integer failed = 0;
    private List<String> successLines = new List<String>();
    private List<String> errorLines = new List<String>();
    private Integer successChars = 0;
    private Integer errorChars = 0;
    private Integer successFiles = 0;
    private Integer errorFiles = 0;

    /** The rows of one staged part file. */
    public class Part {
        public Integer startRow;
        public List<List<String>> rows;

        public Part(Integer startRow, List<List<String>> rows) {
            this.startRow = startRow;
            this.rows = rows;
        }
    }

    /** A run of rows inside one part. */
    public class Slice {
        public Id partId;
        public Integer offset;
        public Integer size;

        public Slice(Id partId, Integer offset, Integer size) {
            this.partId = partId;
            this.offset = offset;
            this.size = size;
        }
    }

    /** The totals stored on the last Successes file. */
    public class Summary {
        public Integer processed;
        public Integer succeeded;
        public Integer failed;
    }

    /**
     * @param request A request that CsvImportProcessor has already accepted.
     */
    public CsvImportBatch(CsvImportRequest request) {
        this.request = request;
    }

    /**
     * Splits the part files into slices, keeping the file order.
     * @param context The batch context.
     * @return The slices.
     */
    public Iterable<Object> start(Database.BatchableContext context) {
        Map<Id, Integer> rowCounts = new Map<Id, Integer>();
        Id userId = UserInfo.getUserId();
        List<Id> partIds = request.partIds == null ? new List<Id>() : request.partIds;
        for (ContentVersion part : [
            SELECT Id, Description FROM ContentVersion
            WHERE Id IN :partIds AND OwnerId = :userId
            WITH USER_MODE
        ]) {
            rowCounts.put(part.Id, rowCount(part.Description));
        }
        List<Object> slices = new List<Object>();
        Integer sliceSize = request.batchSize;
        for (Id partId : partIds) {
            Integer total = rowCounts.get(partId);
            for (Integer offset = 0; total != null && offset < total; offset += sliceSize) {
                slices.add(new Slice(partId, offset, Math.min(sliceSize, total - offset)));
            }
        }
        return slices;
    }

    /**
     * Saves one slice. A failure that stops the whole slice marks each of its rows as failed.
     * @param context The batch context.
     * @param scope One Slice.
     */
    public void execute(Database.BatchableContext context, List<Object> scope) {
        Id jobId = context.getJobId();
        for (Object item : scope) {
            Slice slice = (Slice) item;
            Part part = null;
            try {
                part = loadPart(slice.partId);
                List<List<String>> rows = new List<List<String>>();
                for (Integer i = slice.offset; i < slice.offset + slice.size && i < part.rows.size(); i++) {
                    rows.add(part.rows[i]);
                }
                Integer firstRow = part.startRow + slice.offset;
                record(new CsvImportProcessor(request).process(firstRow, rows));
            } catch (Exception failure) {
                Logger.forComponent(COMPONENT).error(failure, jobId);
                failSlice(slice, part, failure);
            }
        }
        flush(jobId, false);
        Logger.flushMessages();
    }

    /**
     * Writes the remaining results with the totals, removes the part files and logs a summary.
     * @param context The batch context.
     */
    public void finish(Database.BatchableContext context) {
        Id jobId = context.getJobId();
        Logger log = Logger.forComponent(COMPONENT);
        try {
            flush(jobId, true);
            deleteParts();
            log.info('CSV import of ' + request.objectApiName + ' (' + request.operation + ', file "' + request.fileName + '") finished: '
                + processed + ' rows, ' + succeeded + ' succeeded, ' + failed + ' failed.', jobId);
        } catch (Exception failure) {
            log.error(failure, jobId);
        }
        Logger.flushMessages();
    }

    // ---------------------------------------------------------------------------
    // Results
    // ---------------------------------------------------------------------------

    private void record(List<CsvImportProcessor.RowResult> results) {
        for (CsvImportProcessor.RowResult result : results) {
            processed++;
            if (result.success) {
                succeeded++;
                addSuccess(new List<String>{ String.valueOf(result.rowNumber), result.recordId, result.action });
            } else {
                failed++;
                List<String> line = new List<String>(result.values);
                line.add(result.rowNumber == null ? '' : String.valueOf(result.rowNumber));
                line.add(result.message);
                addError(line);
            }
        }
    }

    private void failSlice(Slice slice, Part part, Exception failure) {
        String message = failure instanceof CsvImportException
            ? failure.getMessage()
            : 'These rows could not be processed because of an unexpected error. Ask your administrator to check the CSV import log.';
        Integer firstRow = part == null ? null : part.startRow + slice.offset;
        List<CsvImportProcessor.RowResult> results = new List<CsvImportProcessor.RowResult>();
        for (Integer i = 0; i < slice.size; i++) {
            Integer index = slice.offset + i;
            List<String> values = part == null || index >= part.rows.size() ? null : part.rows[index];
            CsvImportProcessor.RowResult result = new CsvImportProcessor.RowResult(firstRow == null ? null : firstRow + i, values);
            result.fail(message);
            results.add(result);
        }
        record(results);
    }

    private void addSuccess(List<String> values) {
        String line = toCsvLine(values);
        successLines.add(line);
        successChars += line.length() + CRLF.length();
    }

    private void addError(List<String> values) {
        String line = toCsvLine(values);
        errorLines.add(line);
        errorChars += line.length() + CRLF.length();
    }

    /** Writes buffered results to files when they are large, or always when the import is finishing. */
    private void flush(Id jobId, Boolean finishing) {
        List<ContentVersion> files = new List<ContentVersion>();
        if (!errorLines.isEmpty() && (finishing || errorChars > maxBufferChars)) {
            List<String> header = new List<String>(request.headers);
            header.add('Row Number');
            header.add('Error');
            errorFiles++;
            files.add(resultFile(jobId, ERROR_SUFFIX, errorFiles, finishing && errorFiles == 1, header, errorLines, null));
            errorLines = new List<String>();
            errorChars = 0;
        }
        if (finishing || successChars > maxBufferChars) {
            Summary summary = null;
            if (finishing) {
                summary = new Summary();
                summary.processed = processed;
                summary.succeeded = succeeded;
                summary.failed = failed;
            }
            successFiles++;
            files.add(resultFile(jobId, SUCCESS_SUFFIX, successFiles, finishing && successFiles == 1,
                new List<String>{ 'Row Number', 'Record Id', 'Action' }, successLines, summary));
            successLines = new List<String>();
            successChars = 0;
        }
        if (!files.isEmpty()) {
            insert as user files;
        }
    }

    private ContentVersion resultFile(Id jobId, String suffix, Integer fileNumber, Boolean onlyFile, List<String> header,
            List<String> lines, Summary summary) {
        String title = RESULT_TITLE_PREFIX + jobId + suffix + (onlyFile ? '' : ' (Part ' + fileNumber + ')');
        String body = BOM + toCsvLine(header) + CRLF + String.join(lines, CRLF) + (lines.isEmpty() ? '' : CRLF);
        return new ContentVersion(
            Title = title,
            PathOnClient = title.replace(' ', '_') + '.csv',
            VersionData = Blob.valueOf(body),
            Description = summary == null ? null : JSON.serialize(summary)
        );
    }

    // ---------------------------------------------------------------------------
    // Part files
    // ---------------------------------------------------------------------------

    private Part loadPart(Id partId) {
        Id userId = UserInfo.getUserId();
        List<ContentVersion> parts = [
            SELECT VersionData FROM ContentVersion
            WHERE Id = :partId AND OwnerId = :userId
            WITH USER_MODE
            LIMIT 1
        ];
        if (parts.isEmpty()) {
            throw new CsvImportException('The uploaded rows could not be found. Start the import again.');
        }
        return (Part) JSON.deserialize(parts[0].VersionData.toString(), Part.class);
    }

    private void deleteParts() {
        Id userId = UserInfo.getUserId();
        List<Id> partIds = request.partIds == null ? new List<Id>() : request.partIds;
        List<Id> documentIds = new List<Id>();
        for (ContentVersion part : [
            SELECT ContentDocumentId FROM ContentVersion
            WHERE Id IN :partIds AND OwnerId = :userId
            WITH USER_MODE
        ]) {
            documentIds.add(part.ContentDocumentId);
        }
        if (!documentIds.isEmpty()) {
            Database.delete(documentIds, false, AccessLevel.USER_MODE);
        }
    }

    // ---------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------

    /**
     * Reads the row count stored on a part file.
     * @param description The part file's Description, for example rows=2000.
     * @return The row count, or 0 when it cannot be read.
     */
    @TestVisible
    private static Integer rowCount(String description) {
        if (description == null || !description.startsWith(ROWS_PREFIX)) {
            return 0;
        }
        String digits = description.removeStart(ROWS_PREFIX);
        return digits.isNumeric() ? Integer.valueOf(digits) : 0;
    }

    /**
     * Joins values into one CSV line, quoting values that contain commas, quotes or line breaks.
     * @param values The values.
     * @return The CSV line.
     */
    @TestVisible
    private static String toCsvLine(List<String> values) {
        List<String> cells = new List<String>();
        for (String value : values) {
            String text = value == null ? '' : value;
            if (text.contains(',') || text.contains('"') || text.contains('\n') || text.contains('\r')) {
                text = '"' + text.replace('"', '""') + '"';
            }
            cells.add(text);
        }
        return String.join(cells, ',');
    }
}
