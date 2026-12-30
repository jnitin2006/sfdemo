/**
 * Tests for AccountPriorityHandler / AccountTrigger (CRM-TEST001).
 */
@IsTest
private class AccountPriorityHandlerTest {

    private static final String PRIORITY_PERMISSION_SET = 'Account_Priority_Read';
    private static final String FRAMEWORK_PERMISSION_SET = 'Trigger_Framework_Access';

    private static Account newAccount(String name, Decimal annualRevenue) {
        return new Account(Name = name, AnnualRevenue = annualRevenue);
    }

    private static Map<Id, Account> reload(List<Account> accounts) {
        return new Map<Id, Account>([
            SELECT Id, Name, AnnualRevenue, Account_Priority__c
            FROM Account
            WHERE Id IN :new Map<Id, Account>(accounts).keySet()
            WITH SYSTEM_MODE
        ]);
    }

    private static Account reload(Account account) {
        return reload(new List<Account>{ account }).get(account.Id);
    }

    @IsTest
    static void insert_revenueFifteenMillion_setsHigh() {
        Account account = newAccount('AC1', 15000000);

        Test.startTest();
        insert account;
        Test.stopTest();

        Assert.areEqual('High', reload(account).Account_Priority__c, 'AC1: 15M revenue must be High on create.');
    }

    @IsTest
    static void update_revenueFiveToTwelveMillion_changesMediumToHigh() {
        Account account = newAccount('AC2', 5000000);
        insert account;
        Assert.areEqual('Medium', reload(account).Account_Priority__c, 'AC2: 5M revenue must start as Medium.');

        Test.startTest();
        account.AnnualRevenue = 12000000;
        update account;
        Test.stopTest();

        Assert.areEqual('High', reload(account).Account_Priority__c, 'AC2: raising revenue to 12M must change priority to High.');
    }

    @IsTest
    static void update_revenueCleared_clearsPriority() {
        Account account = newAccount('AC3', 2000000);
        insert account;
        Assert.areEqual('Medium', reload(account).Account_Priority__c, 'AC3: 2M revenue must start as Medium.');

        Test.startTest();
        account.AnnualRevenue = null;
        update account;
        Test.stopTest();

        Assert.isNull(reload(account).Account_Priority__c, 'AC3: clearing revenue must clear the priority.');
    }

    @IsTest
    static void insert_boundaryValues_classifiedCorrectly() {
        Map<String, String> expectedByName = new Map<String, String>{
            'TenMillion' => 'High',
            'JustBelowTenMillion' => 'Medium',
            'OneMillion' => 'Medium',
            'JustBelowOneMillion' => 'Low',
            'Zero' => 'Low',
            'Negative' => 'Low',
            'Blank' => null
        };
        List<Account> accounts = new List<Account>{
            newAccount('TenMillion', 10000000),
            newAccount('JustBelowTenMillion', 9999999.99),
            newAccount('OneMillion', 1000000),
            newAccount('JustBelowOneMillion', 999999.99),
            newAccount('Zero', 0),
            newAccount('Negative', -500),
            newAccount('Blank', null)
        };

        Test.startTest();
        insert accounts;
        Test.stopTest();

        for (Account saved : reload(accounts).values()) {
            Assert.areEqual(expectedByName.get(saved.Name), saved.Account_Priority__c, 'Wrong priority for ' + saved.Name);
        }
    }

    @IsTest
    static void insertAndUpdate_twoHundredAccounts_allClassifiedWithinLimits() {
        List<Decimal> revenues = new List<Decimal>{ 15000000, 5000000, 500000, null };
        List<String> expectedAfterInsert = new List<String>{ 'High', 'Medium', 'Low', null };
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < 200; i++) {
            accounts.add(newAccount('Bulk ' + i, revenues[Math.mod(i, 4)]));
        }

        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        insert accounts;
        Map<Id, Account> afterInsert = reload(accounts);

        // Rotate every account to the next revenue band in one bulk update.
        for (Integer i = 0; i < accounts.size(); i++) {
            accounts[i].AnnualRevenue = revenues[Math.mod(i + 1, 4)];
        }
        update accounts;
        Integer queriesUsed = Limits.getQueries() - queriesBefore;
        Test.stopTest();

        Map<Id, Account> afterUpdate = reload(accounts);
        for (Integer i = 0; i < accounts.size(); i++) {
            Id accountId = accounts[i].Id;
            Assert.areEqual(expectedAfterInsert[Math.mod(i, 4)], afterInsert.get(accountId).Account_Priority__c, 'AC4: wrong priority after bulk insert.');
            Assert.areEqual(expectedAfterInsert[Math.mod(i + 1, 4)], afterUpdate.get(accountId).Account_Priority__c, 'AC4: wrong priority after bulk update.');
        }
        // Two DML statements plus one reload query; the handler itself issues no SOQL.
        Assert.isTrue(queriesUsed <= 5, 'AC4: bulk processing used too many queries: ' + queriesUsed);
    }

    @IsTest
    static void update_unrelatedFieldOnly_doesNotRecalculatePriority() {
        Account account = newAccount('AC5', 5000000);
        insert account;

        // Put a value on the record that the rules would never produce for 5M,
        // so any recalculation would be visible.
        account.Account_Priority__c = 'Low';
        Database.update(account, AccessLevel.SYSTEM_MODE);
        Assert.areEqual('Low', reload(account).Account_Priority__c, 'AC5: unchanged revenue must not trigger recalculation.');

        Test.startTest();
        update new Account(Id = account.Id, Name = 'AC5 renamed', Description = 'Unrelated change');
        Test.stopTest();

        Account saved = reload(account);
        Assert.areEqual('AC5 renamed', saved.Name, 'The unrelated change must be saved.');
        Assert.areEqual('Low', saved.Account_Priority__c, 'AC5: updating an unrelated field must not recalculate the priority.');
    }

    @IsTest
    static void permissionSet_grantsReadButNotEdit() {
        User user = createStandardUser(new List<String>{ FRAMEWORK_PERMISSION_SET, PRIORITY_PERMISSION_SET });

        Boolean canRead;
        Boolean canEdit;
        System.runAs(user) {
            Schema.DescribeFieldResult field = Account.Account_Priority__c.getDescribe();
            canRead = field.isAccessible();
            canEdit = field.isUpdateable();
        }

        Assert.isTrue(canRead, 'Users with the permission set must be able to read Account Priority.');
        Assert.isFalse(canEdit, 'Account Priority must stay read-only for users.');
    }

    @IsTest
    static void insert_byUserWithoutFieldAccess_stillSetsPriority() {
        User user = createStandardUser(new List<String>{ FRAMEWORK_PERMISSION_SET });
        Account account = newAccount('No FLS', 15000000);

        Test.startTest();
        System.runAs(user) {
            insert account;
        }
        Test.stopTest();

        Assert.areEqual('High', reload(account).Account_Priority__c, 'Automation must set the priority even when the user cannot edit the field.');
    }

    private static User createStandardUser(List<String> permissionSetNames) {
        Id profileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' WITH SYSTEM_MODE LIMIT 1].Id;
        String unique = String.valueOf(Crypto.getRandomInteger()).replace('-', '');
        User user = new User(
            Alias = 'acpr' + unique.left(4),
            Email = 'acctpriority' + unique + '@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Account Priority Test',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = profileId,
            TimeZoneSidKey = 'America/Los_Angeles',
            Username = 'acctpriority' + unique + '@example.com.test'
        );
        insert user;

        List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
        for (PermissionSet permissionSet : [SELECT Id FROM PermissionSet WHERE Name IN :permissionSetNames WITH SYSTEM_MODE]) {
            assignments.add(new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetId = permissionSet.Id));
        }
        Assert.areEqual(permissionSetNames.size(), assignments.size(), 'Missing permission set(s): ' + permissionSetNames);
        insert assignments;
        return user;
    }
}
