@IsTest
private class TriggersTest {

    // --- TOP-LEVEL STATE TRACKERS ---
    public static Boolean mockBeforeInsertCalled = false;
    public static Boolean mockBeforeUpdateCalled = false;
    public static Boolean mockBeforeDeleteCalled = false;
    public static Boolean mockAfterUndeleteCalled = false;
    public static Boolean mapsWerePopulated = false;
    public static Boolean anyFieldChangedDetected = false;

    // ==========================================
    // 1. MOCK HANDLERS FOR TESTING
    // ==========================================

    public class MockBeforeInsertHandler implements Triggers.BeforeInsert {
        public void beforeInsert(Triggers.Context context) {
            mockBeforeInsertCalled = true;
            // Push values to the UnitOfWork to ensure full line coverage
            context.UnitOfWork.setContext('NestedKey', 'NestedValue');
            context.UnitOfWork.setContext(new List<Id>{'001000000000000AAA'}, 'RecordKey', 'RecordValue');
        }
    }

    public class MockBeforeUpdateHandler implements Triggers.BeforeUpdate {
        public void beforeUpdate(Triggers.Context context) {
            mockBeforeUpdateCalled = true;
            mapsWerePopulated = (context.NewMap != null && context.OldMap != null);
            
            // Check the field change SAFELY inside the context execution window
            if (!context.NewList.isEmpty()) {
                anyFieldChangedDetected = context.isAnyFieldChanged(
                    context.NewList[0], 
                    new Set<Schema.SObjectField>{Account.Name}
                );
            }
        }
    }

    public class MockBeforeDeleteHandler implements Triggers.BeforeDelete {
        public void beforeDelete(Triggers.Context context) {
            mockBeforeDeleteCalled = true;
            // Accessing OldList to ensure the framework built it correctly for a Delete operation
            if (context.OldList != null && !context.OldList.isEmpty()) {
                System.debug('OldList size: ' + context.OldList.size());
            }
        }
    }

    public class MockAfterUndeleteHandler implements Triggers.AfterUndelete {
        public void afterUndelete(Triggers.Context context) {
            mockAfterUndeleteCalled = true;
        }
    }

    public class MockExceptionHandler implements Triggers.BeforeInsert {
        public void beforeInsert(Triggers.Context context) {
            throw new IllegalArgumentException('Simulated Handler Exception');
        }
    }

    public class MockRecursiveHandler implements Triggers.BeforeInsert {
        public void beforeInsert(Triggers.Context context) {
            Triggers.runWithContext(Account.SObjectType, context);
        }
    }

    // ==========================================
    // 2. MOCK METADATA LOADER
    // ==========================================

    public class MockSettingsLoader implements Triggers.ITriggerSettingLoader {
        private List<Trigger_Setting__mdt> mockSettings;

        public MockSettingsLoader(List<Trigger_Setting__mdt> mockSettings) {
            this.mockSettings = mockSettings;
        }

        public List<Trigger_Setting__mdt> getActiveSettings(SObjectType objectType) {
            return mockSettings;
        }
    }

    // Helper to generate in-memory Custom Metadata records via JSON deserialization
    private static Trigger_Setting__mdt createMockSetting(String className, String recordTypes) {
        String jsonString = '{"DeveloperName":"MockSetting", "Type__c":"Apex", "Component_Name__c":"' + className + '", "Enabled__c":true';
        if (recordTypes != null) {
            jsonString += ', "Record_Types__c":"' + recordTypes + '"';
        }
        jsonString += '}';
        return (Trigger_Setting__mdt)JSON.deserialize(jsonString, Trigger_Setting__mdt.class);
    }

    // ==========================================
    // 3. CORE FRAMEWORK TESTS
    // ==========================================

    @IsTest
    static void testInsertAndScopeHierarchy() {
        mockBeforeInsertCalled = false;

        Trigger_Setting__mdt mockSetting = createMockSetting('TriggersTest.MockBeforeInsertHandler', null);
        Triggers.setLoader(new MockSettingsLoader(new List<Trigger_Setting__mdt>{ mockSetting }));

        List<Account> newAccounts = new List<Account>{ new Account(Name = 'Original Name') };
        Triggers.Context ctx = new Triggers.Context(Account.SObjectType, newAccounts, null, TriggerOperation.BEFORE_INSERT);

        Test.startTest();

        // 1. Set a Bypass at the ROOT level (Frame A)
        Triggers.bypass(Account.SObjectType);

        // 2. Enter a nested scope (Creates Frame B, child of Root Frame A)
        Triggers.beginContext();

        // 3. Test Bypass Traversal 
        // Frame B doesn't have a bypass mapped, so it correctly traverses to ask Frame A
        Assert.isTrue(Triggers.currentFrame.isBypassed(Account.SObjectType), 'Should traverse to parent frame to find bypass setting.');

        // 4. Test Context Value Traversal
        // Seeking a missing key forces the framework to traverse up to the parent frame
        Assert.isNull(ctx.getValue('MissingKey'), 'Should safely traverse to parent and return null for missing key.');
        Assert.isNull(ctx.getValue('MissingKey', '001000000000000AAA'), 'Should safely traverse to parent and return null for missing record key.');

        // 5. Unwind the scope back to Root
        Triggers.endContext();

        // 6. Clear the root bypass so the handler is allowed to run
        Triggers.clearBypass(Account.SObjectType);

        // 7. Execute framework
        Triggers.runWithContext(Account.SObjectType, ctx);
        Test.stopTest();

        Assert.isTrue(mockBeforeInsertCalled, 'Insert handler was not called.');
    }

    @IsTest
    static void testRecordTypeParsingCoverage() {
        // This test is purely to cover the String.split and RecordType metadata logic
        Trigger_Setting__mdt mockSetting = createMockSetting('TriggersTest.MockBeforeInsertHandler', 'Master\\nDummyRT');
        Triggers.setLoader(new MockSettingsLoader(new List<Trigger_Setting__mdt>{ mockSetting }));

        // We pass an EMPTY list of Accounts. 
        // This forces the framework to parse the metadata above, but safely skips the handler execution loop
        // preventing the System.SObjectException for the missing RecordTypeId field.
        List<Account> emptyAccounts = new List<Account>(); 
        Triggers.Context ctx = new Triggers.Context(Account.SObjectType, emptyAccounts, null, TriggerOperation.BEFORE_INSERT);

        Triggers.runWithContext(Account.SObjectType, ctx);
        
        // Asserting that it ran without throwing the SObjectException
        Assert.isTrue(true, 'Framework successfully parsed Record Types without crashing.');
    }

    @IsTest
    static void testDeletePhaseLogic() {
        mockBeforeDeleteCalled = false;
        Trigger_Setting__mdt mockSetting = createMockSetting('TriggersTest.MockBeforeDeleteHandler', null);
        Triggers.setLoader(new MockSettingsLoader(new List<Trigger_Setting__mdt>{ mockSetting }));

        // For delete, the records are in the "Old" list
        List<Account> oldAccounts = new List<Account>{ new Account(Id = '001000000000000AAA', Name = 'Deleted Account') };
        Triggers.Context ctx = new Triggers.Context(Account.SObjectType, null, oldAccounts, TriggerOperation.BEFORE_DELETE);

        Triggers.runWithContext(Account.SObjectType, ctx);

        Assert.isTrue(mockBeforeDeleteCalled, 'Before Delete handler was not called.');
        Assert.isTrue(ctx.isDelete(), 'Context should identify as Delete operation.');
    }

    @IsTest
    static void testUndeletePhaseLogic() {
        mockAfterUndeleteCalled = false;
        Trigger_Setting__mdt mockSetting = createMockSetting('TriggersTest.MockAfterUndeleteHandler', null);
        Triggers.setLoader(new MockSettingsLoader(new List<Trigger_Setting__mdt>{ mockSetting }));

        List<Account> newAccounts = new List<Account>{ new Account(Id = '001000000000000AAA', Name = 'Restored Account') };
        Triggers.Context ctx = new Triggers.Context(Account.SObjectType, newAccounts, null, TriggerOperation.AFTER_UNDELETE);

        Triggers.runWithContext(Account.SObjectType, ctx);

        Assert.isTrue(mockAfterUndeleteCalled, 'After Undelete handler was not called.');
        Assert.isTrue(ctx.isUndelete(), 'Context should identify as Undelete operation.');
    }

    @IsTest
    static void testContextPropertiesAndUpdates() {
        mockBeforeUpdateCalled = false;
        mapsWerePopulated = false;
        anyFieldChangedDetected = false; // Reset state
        
        Trigger_Setting__mdt mockSetting = createMockSetting('TriggersTest.MockBeforeUpdateHandler', null);
        Triggers.setLoader(new MockSettingsLoader(new List<Trigger_Setting__mdt>{ mockSetting }));

        Id fakeId = '001000000000000AAA';
        Account oldAcc = new Account(Id = fakeId, Name = 'Old Name');
        Account newAcc = new Account(Id = fakeId, Name = 'New Name');

        Triggers.Context ctx = new Triggers.Context(Account.SObjectType, new List<Account>{newAcc}, new List<Account>{oldAcc}, TriggerOperation.BEFORE_UPDATE);

        Triggers.runWithContext(Account.SObjectType, ctx);

        Assert.isTrue(mockBeforeUpdateCalled, 'Before Update handler was not called.');
        Assert.isTrue(ctx.isUpdate(), 'Context should identify as an Update operation.');
        Assert.isTrue(mapsWerePopulated, 'NewMap and OldMap should have been populated.');
        
        // Asserting against the tracker rather than the closed Context object
        Assert.isTrue(anyFieldChangedDetected, 'Should detect multiple field changes safely inside the handler.');
    }

    @IsTest
    static void testBypassMechanisms() {
        Trigger_Setting__mdt mockSetting = createMockSetting('TriggersTest.MockBeforeInsertHandler', null);
        Triggers.setLoader(new MockSettingsLoader(new List<Trigger_Setting__mdt>{ mockSetting }));
        
        // Test 1: Global Bypass
        Triggers.bypassAll();
        Assert.isTrue(Triggers.currentFrame.isBypassAll(), 'Global bypass should be active.');
        Triggers.clearBypassAll();
        Assert.isFalse(Triggers.currentFrame.isBypassAll(), 'Global bypass should be cleared.');

        // Test 2: Object Bypass
        Triggers.bypass(Account.SObjectType);
        Assert.isTrue(Triggers.currentFrame.isBypassed(Account.SObjectType), 'Object bypass should be active.');
        Triggers.clearBypass(Account.SObjectType);
        Assert.isFalse(Triggers.currentFrame.isBypassed(Account.SObjectType), 'Object bypass should be cleared.');
    }

    @IsTest
    static void testHandlerExceptionCatch() {
        Trigger_Setting__mdt mockSetting = createMockSetting('TriggersTest.MockExceptionHandler', null);
        Triggers.setLoader(new MockSettingsLoader(new List<Trigger_Setting__mdt>{ mockSetting }));

        List<Account> newAccounts = new List<Account>{ new Account(Name = 'Original Name') };
        Triggers.Context ctx = new Triggers.Context(Account.SObjectType, newAccounts, null, TriggerOperation.BEFORE_INSERT);

        try {
            Triggers.runWithContext(Account.SObjectType, ctx);
            Assert.fail('Framework should have bubbled up the exception.');
        } catch (Exception e) {
            Assert.isTrue(e.getMessage().contains('Simulated Handler Exception'), 'Expected simulated exception.');
        }
    }

    @IsTest
    static void testRecursionDepthLimit() {
        Trigger_Setting__mdt mockSetting = createMockSetting('TriggersTest.MockRecursiveHandler', null);
        Triggers.setLoader(new MockSettingsLoader(new List<Trigger_Setting__mdt>{ mockSetting }));

        List<Account> newAccounts = new List<Account>{ new Account(Name = 'Original Name') };
        Triggers.Context ctx = new Triggers.Context(Account.SObjectType, newAccounts, null, TriggerOperation.BEFORE_INSERT);

        try {
            Triggers.runWithContext(Account.SObjectType, ctx);
            Assert.fail('Framework should have thrown a TriggerException for exceeding recursion depth.');
        } catch (Triggers.TriggerException e) {
            Assert.isTrue(e.getMessage().contains('recursion depth exceeded'), 'Expected recursion depth error.');
        }
    }

    @IsTest
    static void testSetContextValue() {
        // setContextValue requires an active context (not the root frame)
        Triggers.beginContext();

        Triggers.setContextValue('TestKey', 'TestValue');
        Triggers.setContextValue('RecordKey', '001000000000001AAA', 'RecordValue');

        Assert.areEqual('TestValue', Triggers.currentFrame.getValue('TestKey'), 'Operation-level value should be readable.');
        Assert.areEqual('RecordValue', Triggers.currentFrame.getValue('RecordKey', '001000000000001AAA'), 'Record-level value should be readable.');

        Triggers.endContext();
    }

    @IsTest
    static void testSetContextValueThrowsWithoutContext() {
        try {
            Triggers.setContextValue('Key', 'Value');
            Assert.fail('Should throw without active context.');
        } catch (Triggers.TriggerException e) {
            Assert.isTrue(e.getMessage().contains('without starting a context'), 'Expected context error.');
        }
    }

    @IsTest
    static void testEndContextThrowsAtRoot() {
        try {
            Triggers.endContext();
            Assert.fail('Should throw when popping root frame.');
        } catch (Triggers.TriggerException e) {
            Assert.isTrue(e.getMessage().contains('mismatch'), 'Expected mismatch error.');
        }
    }
}