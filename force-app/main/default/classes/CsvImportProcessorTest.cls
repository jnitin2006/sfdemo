@IsTest
private class CsvImportProcessorTest {

    private static final List<String> CONTACT_HEADERS = new List<String>{ 'Last Name', 'Company', 'Birthdate' };

    @TestSetup
    static void makeData() {
        insert as system new List<Account>{
            new Account(Name = 'Acme CSV Test'),
            new Account(Name = 'Twin CSV Test'),
            new Account(Name = 'Twin CSV Test')
        };
    }

    private static CsvImportRequest contactInsert() {
        CsvImportRequest request = CsvImportTestData.request('Contact', CsvImportRequest.OPERATION_INSERT, CONTACT_HEADERS);
        request.mappings.add(CsvImportTestData.mapping(0, 'LastName'));
        request.mappings.add(CsvImportTestData.lookup(1, 'AccountId', 'Account', 'Name'));
        request.mappings.add(CsvImportTestData.mapping(2, 'Birthdate'));
        return request;
    }

    private static void assertRejected(CsvImportRequest request, String expectedText) {
        try {
            new CsvImportProcessor(request);
            Assert.fail('Expected the request to be rejected with: ' + expectedText);
        } catch (CsvImportException expected) {
            Assert.isTrue(expected.getMessage().contains(expectedText), 'Unexpected message: ' + expected.getMessage());
        }
    }

    private static Id caseId() {
        CaseSlaTestData.useStandardPolicies();
        Case record = new Case(Subject = 'CSV import test', Status = 'New', Priority = 'High');
        insert as system record;
        return record.Id;
    }

    @IsTest
    static void insertsWithParentsFoundByNameAndReportsEachRow() {
        List<List<String>> rows = new List<List<String>>{
            new List<String>{ 'Found', 'acme csv test', '1990-05-17' },
            new List<String>{ 'Missing parent', 'Nobody Inc', '' },
            new List<String>{ 'Two parents', 'Twin CSV Test', '' },
            new List<String>{ 'Bad date', 'Acme CSV Test', '1990-13-01' },
            new List<String>{ '', 'Acme CSV Test', '' },
            new List<String>{ 'Short row' }
        };

        Test.startTest();
        List<CsvImportProcessor.RowResult> results = new CsvImportProcessor(contactInsert()).process(1, rows);
        Test.stopTest();

        Assert.areEqual(6, results.size());
        Assert.isTrue(results[0].success, 'Row message: ' + results[0].message);
        Assert.areEqual(CsvImportProcessor.ACTION_CREATED, results[0].action);
        Contact created = [SELECT Account.Name, Birthdate FROM Contact WHERE Id = :results[0].recordId WITH SYSTEM_MODE];
        Assert.areEqual('Acme CSV Test', created.Account.Name, 'Parent matching ignores letter case');
        Assert.areEqual(Date.newInstance(1990, 5, 17), created.Birthdate);
        Assert.isTrue(results[1].message.startsWith('No Account found'), 'Row message: ' + results[1].message);
        Assert.isTrue(results[2].message.contains('must be unique'), 'Row message: ' + results[2].message);
        Assert.isTrue(results[3].message.startsWith('Birthdate'), 'Row message: ' + results[3].message);
        Assert.isFalse(results[4].success, 'A missing required field fails on save');
        Assert.isTrue(results[5].success, 'Missing trailing cells are treated as blank');
        Assert.areEqual(6, results[5].rowNumber);
    }

    @IsTest
    static void insertsWithParentIdInTheCell() {
        Account acme = [SELECT Id FROM Account WHERE Name = 'Acme CSV Test' WITH SYSTEM_MODE LIMIT 1];
        CsvImportRequest request = CsvImportTestData.request('Contact', CsvImportRequest.OPERATION_INSERT, new List<String>{ 'Name', 'AccountId' });
        request.mappings.add(CsvImportTestData.mapping(0, 'LastName'));
        request.mappings.add(CsvImportTestData.lookup(1, 'AccountId', null, 'Id'));

        List<CsvImportProcessor.RowResult> results = new CsvImportProcessor(request).process(1, new List<List<String>>{
            new List<String>{ 'By Id', acme.Id },
            new List<String>{ 'Wrong Id', CsvImportTestData.fakeId(Contact.SObjectType) }
        });

        Assert.isTrue(results[0].success, 'Row message: ' + results[0].message);
        Assert.areEqual(acme.Id, [SELECT AccountId FROM Contact WHERE Id = :results[0].recordId WITH SYSTEM_MODE].AccountId);
        Assert.isFalse(results[1].success);
    }

    @IsTest
    static void updatesByIdAndHonoursTheBlankCellsSetting() {
        Contact keep = new Contact(LastName = 'Keep', Title = 'Old title');
        Contact clear = new Contact(LastName = 'Clear', Title = 'Old title');
        insert as system new List<Contact>{ keep, clear };
        List<String> headers = new List<String>{ 'Id', 'Title' };

        CsvImportRequest ignoreBlanks = CsvImportTestData.request('Contact', CsvImportRequest.OPERATION_UPDATE, headers);
        ignoreBlanks.matchField = 'Id';
        ignoreBlanks.matchColumn = 0;
        ignoreBlanks.mappings.add(CsvImportTestData.mapping(1, 'Title'));
        CsvImportRequest clearBlanks = (CsvImportRequest) JSON.deserialize(JSON.serialize(ignoreBlanks), CsvImportRequest.class);
        clearBlanks.blanksClearFields = true;

        Test.startTest();
        List<CsvImportProcessor.RowResult> kept = new CsvImportProcessor(ignoreBlanks).process(1, new List<List<String>>{
            new List<String>{ keep.Id, '' },
            new List<String>{ '', 'x' },
            new List<String>{ 'not-an-id', 'x' },
            new List<String>{ keep.Id, 'duplicate' }
        });
        List<CsvImportProcessor.RowResult> cleared = new CsvImportProcessor(clearBlanks).process(1, new List<List<String>>{
            new List<String>{ clear.Id, '' }
        });
        Test.stopTest();

        Assert.isTrue(kept[0].success, 'Row message: ' + kept[0].message);
        Assert.areEqual(CsvImportProcessor.ACTION_UPDATED, kept[0].action);
        Assert.isTrue(kept[1].message.contains('blank'), 'Row message: ' + kept[1].message);
        Assert.isTrue(kept[2].message.contains('not a valid Contact Id'), 'Row message: ' + kept[2].message);
        Assert.isTrue(kept[3].message.contains('Another row'), 'Row message: ' + kept[3].message);
        Assert.isTrue(cleared[0].success, 'Row message: ' + cleared[0].message);
        Map<Id, Contact> saved = new Map<Id, Contact>([SELECT Title FROM Contact WHERE Id IN :new List<Id>{ keep.Id, clear.Id } WITH SYSTEM_MODE]);
        Assert.areEqual('Old title', saved.get(keep.Id).Title, 'Blank cells are ignored by default');
        Assert.isNull(saved.get(clear.Id).Title, 'Blank cells clear the field when asked');
    }

    @IsTest
    static void updatesByExternalId() {
        Id parentCaseId = caseId();
        insert as system new List<Case_SLA_Escalation__c>{
            CsvImportTestData.escalation(parentCaseId, 'CSV-KEY-1', 1),
            CsvImportTestData.escalation(parentCaseId, 'CSV-KEY-2', 1)
        };
        CsvImportRequest request = CsvImportTestData.request('Case_SLA_Escalation__c', CsvImportRequest.OPERATION_UPDATE, new List<String>{ 'Key', 'Level' });
        request.matchField = 'Unique_Key__c';
        request.matchColumn = 0;
        request.mappings.add(CsvImportTestData.mapping(1, 'Escalation_Level__c'));

        Test.startTest();
        List<CsvImportProcessor.RowResult> results = new CsvImportProcessor(request).process(1, new List<List<String>>{
            new List<String>{ 'CSV-KEY-1', '3' },
            new List<String>{ 'CSV-KEY-404', '2' }
        });
        Test.stopTest();

        Assert.isTrue(results[0].success, 'Row message: ' + results[0].message);
        Assert.isTrue(results[1].message.startsWith('No '), 'Row message: ' + results[1].message);
        Assert.areEqual(3, [SELECT Escalation_Level__c FROM Case_SLA_Escalation__c WHERE Unique_Key__c = 'CSV-KEY-1' WITH SYSTEM_MODE].Escalation_Level__c);
    }

    @IsTest
    static void upsertsByIdAndByExternalId() {
        Contact existing = new Contact(LastName = 'Existing');
        insert as system existing;
        Id parentCaseId = caseId();
        insert as system CsvImportTestData.escalation(parentCaseId, 'CSV-UPSERT-1', 1);

        CsvImportRequest byId = CsvImportTestData.request('Contact', CsvImportRequest.OPERATION_UPSERT, new List<String>{ 'Id', 'Last Name' });
        byId.matchField = 'Id';
        byId.matchColumn = 0;
        byId.mappings.add(CsvImportTestData.mapping(1, 'LastName'));

        CsvImportRequest byKey = CsvImportTestData.request('Case_SLA_Escalation__c', CsvImportRequest.OPERATION_UPSERT,
            new List<String>{ 'Key', 'Case', 'Level' });
        byKey.matchField = 'Unique_Key__c';
        byKey.matchColumn = 0;
        byKey.mappings.add(CsvImportTestData.lookup(1, 'Case__c', 'Case', 'Id'));
        byKey.mappings.add(CsvImportTestData.mapping(2, 'Escalation_Level__c'));

        Test.startTest();
        List<CsvImportProcessor.RowResult> contacts = new CsvImportProcessor(byId).process(1, new List<List<String>>{
            new List<String>{ existing.Id, 'Renamed' },
            new List<String>{ '', 'Brand new' }
        });
        List<CsvImportProcessor.RowResult> escalations = new CsvImportProcessor(byKey).process(1, new List<List<String>>{
            new List<String>{ 'CSV-UPSERT-1', '', '2' },
            new List<String>{ 'CSV-UPSERT-2', parentCaseId, '1' },
            new List<String>{ '', parentCaseId, '1' }
        });
        Test.stopTest();

        Assert.areEqual(CsvImportProcessor.ACTION_UPDATED, contacts[0].action, 'Row message: ' + contacts[0].message);
        Assert.areEqual(CsvImportProcessor.ACTION_CREATED, contacts[1].action, 'Row message: ' + contacts[1].message);
        Assert.areEqual('Renamed', [SELECT LastName FROM Contact WHERE Id = :existing.Id WITH SYSTEM_MODE].LastName);
        Assert.areEqual(CsvImportProcessor.ACTION_UPDATED, escalations[0].action, 'Row message: ' + escalations[0].message);
        Assert.areEqual(CsvImportProcessor.ACTION_CREATED, escalations[1].action, 'Row message: ' + escalations[1].message);
        Assert.isFalse(escalations[2].success, 'A blank external ID cannot be upserted');
    }

    @IsTest
    static void deletesByIdAndByExternalIdWithThePermission() {
        User deleter = CsvImportTestData.adminWithDelete();
        System.runAs(deleter) {
            Contact doomed = new Contact(LastName = 'Doomed');
            insert as system doomed;
            Id parentCaseId = caseId();
            insert as system CsvImportTestData.escalation(parentCaseId, 'CSV-DEL-1', 1);

            CsvImportRequest byId = CsvImportTestData.request('Contact', CsvImportRequest.OPERATION_DELETE, new List<String>{ 'Id' });
            byId.matchField = 'Id';
            byId.matchColumn = 0;
            CsvImportRequest byKey = CsvImportTestData.request('Case_SLA_Escalation__c', CsvImportRequest.OPERATION_DELETE, new List<String>{ 'Key' });
            byKey.matchField = 'Unique_Key__c';
            byKey.matchColumn = 0;

            Test.startTest();
            List<CsvImportProcessor.RowResult> contacts = new CsvImportProcessor(byId).process(1, new List<List<String>>{
                new List<String>{ doomed.Id },
                new List<String>{ CsvImportTestData.fakeId(Contact.SObjectType) }
            });
            List<CsvImportProcessor.RowResult> escalations = new CsvImportProcessor(byKey).process(1, new List<List<String>>{
                new List<String>{ 'CSV-DEL-1' }
            });
            Test.stopTest();

            Assert.areEqual(CsvImportProcessor.ACTION_DELETED, contacts[0].action, 'Row message: ' + contacts[0].message);
            Assert.isFalse(contacts[1].success, 'A record that does not exist cannot be deleted');
            Assert.areEqual(CsvImportProcessor.ACTION_DELETED, escalations[0].action, 'Row message: ' + escalations[0].message);
            Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE Id = :doomed.Id WITH SYSTEM_MODE]);
        }
    }

    @IsTest
    static void deleteNeedsTheCustomPermission() {
        CsvImportRequest request = CsvImportTestData.request('Contact', CsvImportRequest.OPERATION_DELETE, new List<String>{ 'Id' });
        request.matchField = 'Id';
        request.matchColumn = 0;
        assertRejected(request, 'permission to delete');
    }

    @IsTest
    static void respectsTheUsersObjectAndFieldAccess() {
        User standard = CsvImportTestData.createUser(CsvImportTestData.STANDARD_PROFILE, null);
        System.runAs(standard) {
            CsvImportRequest noObject = CsvImportTestData.request('Case_SLA_Escalation__c', CsvImportRequest.OPERATION_INSERT, new List<String>{ 'Key' });
            noObject.mappings.add(CsvImportTestData.mapping(0, 'Unique_Key__c'));
            assertRejected(noObject, 'not found or you do not have access');

            CsvImportRequest readOnlyField = CsvImportTestData.request('Contact', CsvImportRequest.OPERATION_INSERT, new List<String>{ 'Created' });
            readOnlyField.mappings.add(CsvImportTestData.mapping(0, 'CreatedDate'));
            assertRejected(readOnlyField, 'permission to set');
        }
    }

    @IsTest
    static void rejectsInvalidRequests() {
        try {
            new CsvImportProcessor(null);
            Assert.fail('Expected a null request to be rejected');
        } catch (CsvImportException expected) {
            Assert.isTrue(expected.getMessage().contains('empty'));
        }

        CsvImportRequest request = contactInsert();
        request.operation = 'Merge';
        assertRejected(request, 'Choose an operation');

        request = contactInsert();
        request.headers = new List<String>();
        assertRejected(request, 'no header row');

        request = contactInsert();
        request.batchSize = CsvImportProcessor.MAX_BATCH_SIZE + 1;
        assertRejected(request, 'Batch size');

        request = contactInsert();
        request.mappings.clear();
        assertRejected(request, 'Map at least one column');

        request = contactInsert();
        request.mappings.add(CsvImportTestData.mapping(0, 'No_Such_Field__c'));
        assertRejected(request, 'cannot be imported');

        request = contactInsert();
        request.mappings.add(CsvImportTestData.mapping(0, 'Id'));
        assertRejected(request, 'cannot be imported');

        request = contactInsert();
        request.mappings.add(CsvImportTestData.mapping(1, 'lastname'));
        assertRejected(request, 'more than one column');

        request = contactInsert();
        request.mappings[0].column = 9;
        assertRejected(request, 'Choose the column');

        request = contactInsert();
        request.mappings[1].parentObject = 'Contact';
        assertRejected(request, 'cannot point to');

        request = contactInsert();
        request.mappings[1].parentMatchField = 'AnnualRevenue';
        assertRejected(request, 'cannot be used to find');
    }

    @IsTest
    static void rejectsInvalidMatchFields() {
        CsvImportRequest request = CsvImportTestData.request('Contact', CsvImportRequest.OPERATION_UPDATE, CONTACT_HEADERS);
        request.mappings.add(CsvImportTestData.mapping(0, 'LastName'));
        assertRejected(request, 'identifies existing');

        request.matchField = 'LastName';
        request.matchColumn = 0;
        assertRejected(request, 'cannot be used to identify');

        request.matchField = 'Id';
        request.matchColumn = null;
        assertRejected(request, 'Choose the column');
    }
}
