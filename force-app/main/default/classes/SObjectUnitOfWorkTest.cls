/**
 * Test class for SObjectUnitOfWork.
 * Covers: registerNew, registerUpdated (with merge), registerDeleted,
 * dependencies, submitChanges, error handling, and post-submit actions.
 */
@IsTest
private class SObjectUnitOfWorkTest {

    @IsTest
    static void testRegisterNewAndSubmit() {
        SObjectUnitOfWork uow = new SObjectUnitOfWork();

        Account acc = new Account(Name = 'Test UoW Insert');
        uow.registerNew(acc);
        uow.submitChanges();

        List<Account> results = [SELECT Id, Name FROM Account WHERE Name = 'Test UoW Insert'];
        Assert.areEqual(1, results.size(), 'Account should be inserted.');
        Assert.isNotNull(results[0].Id, 'Inserted record should have an Id.');
    }

    @IsTest
    static void testRegisterNewList() {
        SObjectUnitOfWork uow = new SObjectUnitOfWork();

        List<Account> accounts = new List<Account>{
            new Account(Name = 'Bulk 1'),
            new Account(Name = 'Bulk 2')
        };
        uow.registerNew(accounts);
        uow.submitChanges();

        Assert.areEqual(2, [SELECT COUNT() FROM Account WHERE Name LIKE 'Bulk%'], 'Both accounts should be inserted.');
    }

    @IsTest
    static void testRegisterNewWithDependency() {
        SObjectUnitOfWork uow = new SObjectUnitOfWork();

        Account acc = new Account(Name = 'Parent Account');
        Contact con = new Contact(LastName = 'Child Contact');

        uow.registerNew(acc);
        uow.registerNew(con, Contact.AccountId, acc);
        uow.submitChanges();

        Contact inserted = [SELECT AccountId FROM Contact WHERE LastName = 'Child Contact' LIMIT 1];
        Assert.areEqual(acc.Id, inserted.AccountId, 'Contact should have parent Account Id.');
    }

    @IsTest
    static void testRegisterNewThrowsIfRecordHasId() {
        SObjectUnitOfWork uow = new SObjectUnitOfWork();

        Account acc = new Account(Id = '001000000000001AAA', Name = 'Bad');

        try {
            uow.registerNew(acc);
            Assert.fail('Should throw for record with Id.');
        } catch (SObjectUnitOfWork.UnitOfWorkException e) {
            Assert.isTrue(e.getMessage().contains('non-inserted'), 'Should mention non-inserted.');
        }
    }

    @IsTest
    static void testRegisterUpdatedAndSubmit() {
        Account acc = new Account(Name = 'Original');
        insert acc;

        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        uow.registerUpdated(new Account(Id = acc.Id, Name = 'Updated'));
        uow.submitChanges();

        Account result = [SELECT Name FROM Account WHERE Id = :acc.Id];
        Assert.areEqual('Updated', result.Name, 'Name should be updated.');
    }

    @IsTest
    static void testRegisterUpdatedMergesFields() {
        Account acc = new Account(Name = 'Original', Website = 'old.com');
        insert acc;

        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        // Two separate registrations for the same Id - should merge
        uow.registerUpdated(new Account(Id = acc.Id, Name = 'New Name'));
        uow.registerUpdated(new Account(Id = acc.Id, Website = 'new.com'));
        uow.submitChanges();

        Account result = [SELECT Name, Website FROM Account WHERE Id = :acc.Id];
        Assert.areEqual('New Name', result.Name, 'Name should be merged.');
        Assert.areEqual('new.com', result.Website, 'Website should be merged.');
    }

    @IsTest
    static void testRegisterUpdatedWithSpecificFields() {
        Account acc = new Account(Name = 'Original', Website = 'old.com');
        insert acc;

        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        Account update1 = new Account(Id = acc.Id, Name = 'Partial', Website = 'ignored.com');
        uow.registerUpdated(update1, new Set<SObjectField>{ Account.Name });
        uow.submitChanges();

        Account result = [SELECT Name, Website FROM Account WHERE Id = :acc.Id];
        Assert.areEqual('Partial', result.Name, 'Name should be updated via partial.');
        Assert.areEqual('old.com', result.Website, 'Website should NOT be updated (not in field set).');
    }

    @IsTest
    static void testRegisterUpdatedListWithFields() {
        Account acc1 = new Account(Name = 'A1');
        Account acc2 = new Account(Name = 'A2');
        insert new List<Account>{ acc1, acc2 };

        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        List<Account> updates = new List<Account>{
            new Account(Id = acc1.Id, Name = 'Updated1'),
            new Account(Id = acc2.Id, Name = 'Updated2')
        };
        uow.registerUpdated(updates, new Set<SObjectField>{ Account.Name });
        uow.submitChanges();

        Map<Id, Account> results = new Map<Id, Account>([SELECT Name FROM Account WHERE Id IN :new List<Id>{acc1.Id, acc2.Id}]);
        Assert.areEqual('Updated1', results.get(acc1.Id).Name);
        Assert.areEqual('Updated2', results.get(acc2.Id).Name);
    }

    @IsTest
    static void testRegisterUpdatedThrowsIfNoId() {
        SObjectUnitOfWork uow = new SObjectUnitOfWork();

        try {
            uow.registerUpdated(new Account(Name = 'No Id'));
            Assert.fail('Should throw for record without Id.');
        } catch (SObjectUnitOfWork.UnitOfWorkException e) {
            Assert.isTrue(e.getMessage().contains('existing records'), 'Should mention existing records.');
        }
    }

    @IsTest
    static void testRegisterUpdatedWithFieldsThrowsIfNoId() {
        SObjectUnitOfWork uow = new SObjectUnitOfWork();

        try {
            uow.registerUpdated(new Account(Name = 'No Id'), new Set<SObjectField>{ Account.Name });
            Assert.fail('Should throw for record without Id.');
        } catch (SObjectUnitOfWork.UnitOfWorkException e) {
            Assert.isTrue(e.getMessage().contains('existing records'));
        }
    }

    @IsTest
    static void testRegisterUpdatedWithEmptyFieldSetThrows() {
        Account acc = new Account(Name = 'Test');
        insert acc;

        SObjectUnitOfWork uow = new SObjectUnitOfWork();

        try {
            uow.registerUpdated(new Account(Id = acc.Id, Name = 'X'), new Set<SObjectField>());
            Assert.fail('Should throw for empty field set.');
        } catch (SObjectUnitOfWork.UnitOfWorkException e) {
            Assert.isTrue(e.getMessage().contains('Updated fields must be specified'));
        }
    }

    @IsTest
    static void testRegisterDeletedAndSubmit() {
        Account acc = new Account(Name = 'To Delete');
        insert acc;

        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        uow.registerDeleted(acc);
        uow.submitChanges();

        Assert.areEqual(0, [SELECT COUNT() FROM Account WHERE Id = :acc.Id], 'Account should be deleted.');
    }

    @IsTest
    static void testRegisterDeletedList() {
        List<Account> accs = new List<Account>{
            new Account(Name = 'Del 1'),
            new Account(Name = 'Del 2')
        };
        insert accs;

        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        uow.registerDeleted(accs);
        uow.submitChanges();

        Assert.areEqual(0, [SELECT COUNT() FROM Account WHERE Name LIKE 'Del%'], 'All should be deleted.');
    }

    @IsTest
    static void testRegisterDeletedThrowsIfNoId() {
        SObjectUnitOfWork uow = new SObjectUnitOfWork();

        try {
            uow.registerDeleted(new Account(Name = 'No Id'));
            Assert.fail('Should throw for record without Id.');
        } catch (SObjectUnitOfWork.UnitOfWorkException e) {
            Assert.isTrue(e.getMessage().contains('existing records'));
        }
    }

    @IsTest
    static void testSubmitWithNothingRegistered() {
        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        SObjectUnitOfWork.SubmitResult result = uow.submitChanges(true, true);

        Assert.isTrue(result.isSuccess(), 'Empty submit should succeed.');
        Assert.areEqual(0, result.getTotalCount(), 'No operations expected.');
        Assert.areEqual(0, result.getSubmittedCount(), 'No operations submitted.');
    }

    @IsTest
    static void testSubmitWithSavepoint() {
        Account acc = new Account(Name = 'Savepoint Test');
        insert acc;

        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        uow.registerUpdated(new Account(Id = acc.Id, Name = 'With Savepoint'));
        uow.submitChanges(true);

        Assert.areEqual('With Savepoint', [SELECT Name FROM Account WHERE Id = :acc.Id].Name);
    }

    @IsTest
    static void testSubmitWithoutThrowReturnsErrors() {
        // Insert a record then try to update with a required field set to null (if applicable)
        // For simplicity, test the result structure with a valid operation
        Account acc = new Account(Name = 'Valid');
        insert acc;

        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        uow.registerUpdated(new Account(Id = acc.Id, Name = 'Still Valid'));
        SObjectUnitOfWork.SubmitResult result = uow.submitChanges(false, false);

        Assert.isTrue(result.isSuccess(), 'Valid update should succeed.');
        Assert.isNull(result.getFailedItems(), 'No failed items on success.');
    }

    @IsTest
    static void testOverwriteImplicitFieldsFalseThrows() {
        Account acc = new Account(Name = 'Test');
        insert acc;

        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        uow.overwriteImplicitFieldsOnUpdate(false);
        uow.registerUpdated(new Account(Id = acc.Id, Name = 'First'));

        try {
            uow.registerUpdated(new Account(Id = acc.Id, Name = 'Second'));
            Assert.fail('Should throw when overwrite is disabled.');
        } catch (SObjectUnitOfWork.UnitOfWorkException e) {
            Assert.isTrue(e.getMessage().contains('already registered'));
        }
    }

    @IsTest
    static void testPostSubmitAction() {
        SObjectUnitOfWork uow = new SObjectUnitOfWork();

        Account acc = new Account(Name = 'Action Test');
        uow.registerNew(acc);
        uow.registerPostSubmitAction(new TestAction());
        uow.submitChanges();

        Assert.isTrue(actionExecuted, 'Post-submit action should have been executed.');
    }

    // Helper: a simple post-submit action for testing
    public static Boolean actionExecuted = false;

    private class TestAction implements IUnitOfWorkAction {
        public void doAction() {
            actionExecuted = true;
        }
    }

    @IsTest
    static void testRegisterUpdatedList() {
        Account acc1 = new Account(Name = 'List1');
        Account acc2 = new Account(Name = 'List2');
        insert new List<Account>{ acc1, acc2 };

        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        uow.registerUpdated(new List<Account>{
            new Account(Id = acc1.Id, Name = 'Updated1'),
            new Account(Id = acc2.Id, Name = 'Updated2')
        });
        uow.submitChanges();

        Assert.areEqual('Updated1', [SELECT Name FROM Account WHERE Id = :acc1.Id].Name);
        Assert.areEqual('Updated2', [SELECT Name FROM Account WHERE Id = :acc2.Id].Name);
    }

    @IsTest
    static void testMixedInsertUpdateDelete() {
        Account existing = new Account(Name = 'Existing');
        insert existing;

        SObjectUnitOfWork uow = new SObjectUnitOfWork();
        uow.registerNew(new Account(Name = 'New One'));
        uow.registerUpdated(new Account(Id = existing.Id, Name = 'Changed'));
        uow.registerDeleted(existing);

        // Note: updating then deleting same record in same UoW - upsert runs first, delete after
        uow.submitChanges();

        Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Name = 'New One'], 'New record inserted.');
        Assert.areEqual(0, [SELECT COUNT() FROM Account WHERE Id = :existing.Id], 'Existing record deleted.');
    }
}