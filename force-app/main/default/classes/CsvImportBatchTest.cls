@IsTest
private class CsvImportBatchTest {

    /** Lets the test call start, execute and finish directly, so several slices run in one test. */
    private class TestContext implements Database.BatchableContext {
        public Id getJobId() {
            return CsvImportTestData.fakeId(AsyncApexJob.SObjectType);
        }
        public Id getChildJobId() {
            return null;
        }
    }

    private static CsvImportRequest accountInsert(List<Id> partIds, Integer batchSize) {
        CsvImportRequest request = CsvImportTestData.request('Account', CsvImportRequest.OPERATION_INSERT, new List<String>{ 'Name', 'Employees' });
        request.mappings.add(CsvImportTestData.mapping(0, 'Name'));
        request.mappings.add(CsvImportTestData.mapping(1, 'NumberOfEmployees'));
        request.partIds = partIds;
        request.batchSize = batchSize;
        return request;
    }

    private static Map<String, ContentVersion> filesBySuffix(Id jobId) {
        Map<String, ContentVersion> files = new Map<String, ContentVersion>();
        for (ContentVersion file : CsvImportTestData.resultFiles(jobId)) {
            files.put(file.Title.substringAfter(String.valueOf(jobId)), file);
        }
        return files;
    }

    @IsTest
    static void importsAllRowsAndWritesResultFiles() {
        Id partId = CsvImportTestData.stagePart('batchtest', 1, 1, new List<List<String>>{
            new List<String>{ 'CSV Batch One', '10' },
            new List<String>{ 'CSV Batch, Two', 'ten' }
        });

        Test.startTest();
        Id jobId = Database.executeBatch(new CsvImportBatch(accountInsert(new List<Id>{ partId }, 200)), 1);
        Test.stopTest();

        Map<String, ContentVersion> files = filesBySuffix(jobId);
        Assert.areEqual(new Set<String>{ CsvImportBatch.SUCCESS_SUFFIX, CsvImportBatch.ERROR_SUFFIX }, files.keySet());
        CsvImportBatch.Summary summary = (CsvImportBatch.Summary) JSON.deserialize(
            files.get(CsvImportBatch.SUCCESS_SUFFIX).Description, CsvImportBatch.Summary.class);
        Assert.areEqual(2, summary.processed);
        Assert.areEqual(1, summary.succeeded);
        Assert.areEqual(1, summary.failed);
        String errors = files.get(CsvImportBatch.ERROR_SUFFIX).VersionData.toString();
        Assert.isTrue(errors.contains('Name,Employees,Row Number,Error'), errors);
        Assert.isTrue(errors.contains('"CSV Batch, Two",ten,2,'), 'Original values are kept and quoted: ' + errors);
        Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Name = 'CSV Batch One' WITH SYSTEM_MODE]);
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion WHERE Id = :partId WITH SYSTEM_MODE], 'Part files are removed');
    }

    @IsTest
    static void processesSeveralSlicesInFileOrderAndSplitsLargeResults() {
        Id firstPart = CsvImportTestData.stagePart('slices', 1, 1, new List<List<String>>{
            new List<String>{ 'CSV Slice 1', '1' }, new List<String>{ 'CSV Slice 2', '2' }, new List<String>{ 'CSV Slice 3', 'x' }
        });
        Id secondPart = CsvImportTestData.stagePart('slices', 2, 4, new List<List<String>>{
            new List<String>{ 'CSV Slice 4', '4' }, new List<String>{ 'CSV Slice 5', 'y' }
        });
        CsvImportBatch.maxBufferChars = 1;
        CsvImportBatch batch = new CsvImportBatch(accountInsert(new List<Id>{ firstPart, secondPart }, 2));
        Database.BatchableContext context = new TestContext();

        Test.startTest();
        List<Object> slices = (List<Object>) batch.start(context);
        for (Object slice : slices) {
            batch.execute(context, new List<Object>{ slice });
        }
        batch.finish(context);
        Test.stopTest();

        Assert.areEqual(3, slices.size(), 'Two slices for the first part, one for the second');
        Assert.areEqual(1, ((CsvImportBatch.Slice) slices[1]).size);
        Assert.areEqual(3, [SELECT COUNT() FROM Account WHERE Name LIKE 'CSV Slice %' WITH SYSTEM_MODE]);
        List<ContentVersion> files = CsvImportTestData.resultFiles(context.getJobId());
        Assert.isTrue(files.size() > 2, 'Large results are split into numbered files');
        Boolean summaryFound = false;
        for (ContentVersion file : files) {
            Assert.isTrue(file.Title.contains('(Part '), file.Title);
            if (file.Description != null) {
                CsvImportBatch.Summary summary = (CsvImportBatch.Summary) JSON.deserialize(file.Description, CsvImportBatch.Summary.class);
                Assert.areEqual(5, summary.processed);
                Assert.areEqual(2, summary.failed);
                summaryFound = true;
            }
        }
        Assert.isTrue(summaryFound);
    }

    @IsTest
    static void marksRowsFailedWhenAPartIsMissing() {
        Id partId = CsvImportTestData.stagePart('missing', 1, 1, new List<List<String>>{
            new List<String>{ 'CSV Lost 1', '1' }, new List<String>{ 'CSV Lost 2', '2' }
        });
        CsvImportBatch batch = new CsvImportBatch(accountInsert(new List<Id>{ partId }, 200));
        Database.BatchableContext context = new TestContext();
        List<Object> slices = (List<Object>) batch.start(context);
        Id documentId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :partId WITH SYSTEM_MODE].ContentDocumentId;
        delete as system new ContentDocument(Id = documentId);

        Test.startTest();
        batch.execute(context, slices);
        batch.finish(context);
        Test.stopTest();

        List<ContentVersion> files = CsvImportTestData.resultFiles(context.getJobId());
        Assert.areEqual(2, files.size());
        for (ContentVersion file : files) {
            if (file.Title.endsWith(CsvImportBatch.ERROR_SUFFIX)) {
                Assert.isTrue(file.VersionData.toString().contains('could not be found'), file.VersionData.toString());
            } else {
                CsvImportBatch.Summary summary = (CsvImportBatch.Summary) JSON.deserialize(file.Description, CsvImportBatch.Summary.class);
                Assert.areEqual(2, summary.failed);
            }
        }
    }

    @IsTest
    static void readsRowCountsAndWritesCsvLines() {
        Assert.areEqual(25, CsvImportBatch.rowCount('rows=25'));
        Assert.areEqual(0, CsvImportBatch.rowCount('rows=lots'));
        Assert.areEqual(0, CsvImportBatch.rowCount(null));
        Assert.areEqual('a,"b,c","say ""hi""","line' + '\n' + 'break",', CsvImportBatch.toCsvLine(
            new List<String>{ 'a', 'b,c', 'say "hi"', 'line\nbreak', null }));
    }
}
