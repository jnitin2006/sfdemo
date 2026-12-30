@IsTest
private class CsvImportControllerTest {

    private static String requestJson(List<Id> partIds) {
        CsvImportRequest request = CsvImportTestData.request('Account', CsvImportRequest.OPERATION_INSERT, new List<String>{ 'Name' });
        request.mappings.add(CsvImportTestData.mapping(0, 'Name'));
        request.partIds = partIds;
        return JSON.serialize(request);
    }

    private static void assertAuraError(String expectedText, Exception actual) {
        Assert.isInstanceOfType(actual, AuraHandledException.class);
        Assert.isTrue(actual.getMessage().contains(expectedText), 'Unexpected message: ' + actual.getMessage());
    }

    @IsTest
    static void describesObjectsAndFields() {
        Assert.isFalse(CsvImportController.getObjectOptions().isEmpty());
        Assert.areEqual('Id', CsvImportController.getFieldOptions('Contact')[0].apiName);
        Assert.areEqual('Id', CsvImportController.getParentMatchFields('Account')[0].apiName);
        try {
            CsvImportController.getFieldOptions('No_Such_Object__c');
            Assert.fail('Expected an unknown object to be rejected');
        } catch (Exception expected) {
            assertAuraError('not found', expected);
        }
        try {
            CsvImportController.getParentMatchFields(null);
            Assert.fail('Expected a blank object to be rejected');
        } catch (Exception expected) {
            assertAuraError('not found', expected);
        }
    }

    @IsTest
    static void deleteNeedsThePermissionSet() {
        Assert.isFalse(CsvImportController.canDelete());
        System.runAs(CsvImportTestData.adminWithDelete()) {
            Assert.isTrue(CsvImportController.canDelete());
        }
    }

    @IsTest
    static void importsEndToEndAndReportsProgress() {
        Id partId = CsvImportTestData.stagePart('e2e-key', 1, 1, new List<List<String>>{
            new List<String>{ 'CSV Controller One' }, new List<String>{ '' }
        });

        Test.startTest();
        Id jobId = CsvImportController.startImport(requestJson(new List<Id>{ partId }));
        Test.stopTest();

        CsvImportController.ImportStatus status = CsvImportController.getImportStatus(jobId);
        Assert.isTrue(status.done);
        Assert.areEqual(100, status.percent);
        Assert.areEqual(2, status.processed);
        Assert.areEqual(1, status.succeeded);
        Assert.areEqual(1, status.failed);
        Assert.areEqual(2, status.files.size());
        Boolean errorFileFound = false;
        for (CsvImportController.ResultFile file : status.files) {
            Assert.isNotNull(file.contentDocumentId);
            errorFileFound = errorFileFound || file.isError;
        }
        Assert.isTrue(errorFileFound);
    }

    @IsTest
    static void reportsProgressWhileRunning() {
        AsyncApexJob running = (AsyncApexJob) JSON.deserialize(
            '{"Status":"Processing","TotalJobItems":4,"JobItemsProcessed":1}', AsyncApexJob.class);
        CsvImportController.ImportStatus status = CsvImportController.buildStatus(CsvImportTestData.fakeId(AsyncApexJob.SObjectType), running);
        Assert.isFalse(status.done);
        Assert.areEqual(25, status.percent);
        Assert.isTrue(status.files.isEmpty());
    }

    @IsTest
    static void rejectsInvalidUploads() {
        List<List<String>> tooMany = new List<List<String>>();
        for (Integer i = 0; i <= CsvImportController.MAX_ROWS_PER_PART; i++) {
            tooMany.add(new List<String>{ 'x' });
        }
        Map<String, List<Object>> cases = new Map<String, List<Object>>{
            'bad key' => new List<Object>{ 'bad key!', 1, 1, '[["a"]]', 'not valid' },
            'bad part' => new List<Object>{ 'key', 0, 1, '[["a"]]', 'not valid' },
            'bad json' => new List<Object>{ 'key', 1, 1, '{oops', 'could not be read' },
            'no rows' => new List<Object>{ 'key', 1, 1, '[]', 'between 1 and' },
            'too many' => new List<Object>{ 'key', 1, 1, JSON.serialize(tooMany), 'between 1 and' }
        };
        for (String name : cases.keySet()) {
            List<Object> args = cases.get(name);
            try {
                CsvImportController.stageRows((String) args[0], (Integer) args[1], (Integer) args[2], (String) args[3]);
                Assert.fail('Expected the upload to be rejected: ' + name);
            } catch (Exception expected) {
                assertAuraError((String) args[4], expected);
            }
        }
    }

    @IsTest
    static void rejectsInvalidImportRequests() {
        List<String> invalid = new List<String>{
            '',
            '{not json',
            requestJson(new List<Id>()),
            requestJson(new List<Id>{ CsvImportTestData.fakeId(ContentVersion.SObjectType) })
        };
        List<String> expectedText = new List<String>{ 'empty', 'could not be read', 'no uploaded rows', 'could not be found' };
        for (Integer i = 0; i < invalid.size(); i++) {
            try {
                CsvImportController.startImport(invalid[i]);
                Assert.fail('Expected the request to be rejected: ' + invalid[i]);
            } catch (Exception expected) {
                assertAuraError(expectedText[i], expected);
            }
        }
    }

    @IsTest
    static void onlyReportsJobsTheUserStarted() {
        for (Id jobId : new List<Id>{ null, CsvImportTestData.fakeId(Account.SObjectType), CsvImportTestData.fakeId(AsyncApexJob.SObjectType) }) {
            try {
                CsvImportController.getImportStatus(jobId);
                Assert.fail('Expected the job to be rejected: ' + jobId);
            } catch (Exception expected) {
                assertAuraError('not found', expected);
            }
        }
    }
}
