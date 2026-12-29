@IsTest
private class InactiveUserDeactivationBatchTest {
    private static final String TEST_ALIAS = 'iudtest';
    private static final String RUNNER = 'Runner';
    private static final String ADMIN = 'Admin';
    private static final String OPEN_CASE = 'OpenCase';
    private static final String CLOSED_CASE = 'ClosedCase';
    private static final String CLOSED_OPPORTUNITY = 'ClosedOpportunity';
    private static final String EXEMPT = 'Exempt';

    @TestSetup
    static void createFixtures() {
        Id adminProfile = [
            SELECT Id FROM Profile WHERE PermissionsModifyAllData = true AND UserLicense.Name = 'Salesforce' LIMIT 1
        ].Id;
        Id standardProfile = [
            SELECT Id FROM Profile
            WHERE PermissionsModifyAllData = false AND PermissionsManageUsers = false AND UserLicense.Name = 'Salesforce'
            LIMIT 1
        ].Id;
        String unique = String.valueOf(Crypto.getRandomLong());
        Map<String, User> users = new Map<String, User>();
        for (String role : new List<String>{ RUNNER, ADMIN, OPEN_CASE, CLOSED_CASE, CLOSED_OPPORTUNITY, EXEMPT }) {
            Id profileId = (role == RUNNER || role == ADMIN) ? adminProfile : standardProfile;
            users.put(role, makeUser(role, unique, profileId));
        }
        insert users.values();
        Id exemptionSetId = [
            SELECT Id FROM PermissionSet WHERE Name = 'Inactive_User_Deactivation_Exemption' AND NamespacePrefix = null
        ].Id;
        insert new PermissionSetAssignment(AssigneeId = users.get(EXEMPT).Id, PermissionSetId = exemptionSetId);

        System.runAs(users.get(RUNNER)) {
            String openStatus = [SELECT ApiName FROM CaseStatus WHERE IsClosed = false LIMIT 1].ApiName;
            String closedStatus = [SELECT ApiName FROM CaseStatus WHERE IsClosed = true LIMIT 1].ApiName;
            String closedStage = [SELECT ApiName FROM OpportunityStage WHERE IsClosed = true AND IsActive = true LIMIT 1].ApiName;
            insert new List<Case>{
                new Case(Subject = 'Open work', Status = openStatus, OwnerId = users.get(OPEN_CASE).Id),
                new Case(Subject = 'Closed work', Status = closedStatus, OwnerId = users.get(CLOSED_CASE).Id)
            };
            insert new Opportunity(
                Name = 'Closed opportunity', StageName = closedStage, CloseDate = Date.today(),
                OwnerId = users.get(CLOSED_OPPORTUNITY).Id
            );
        }
    }

    @IsTest
    static void liveBatch_protectsOwnersAndExemptUsers() {
        Map<String, User> users = loadFixtures();
        InactiveUserDeactivationBatch batch = scopedBatch(new InactiveUserDeactivationBatch(true), users);
        // LastLoginDate is read-only. Move the cutoff past test-user creation to exercise the never-login path.
        batch.cutoff = System.now().addDays(1);

        System.runAs(users.get(RUNNER)) {
            Test.startTest();
            Database.executeBatch(batch);
            Test.stopTest();
        }

        for (User person : loadFixtures().values()) {
            System.Assert.areEqual(person.LastName != CLOSED_CASE, person.IsActive, person.LastName);
        }
    }

    @IsTest
    static void preview_reportsOnlyEligibleUsersInPrivateFiles() {
        Map<String, User> users = loadFixtures();
        InactiveUserDeactivationBatch batch = scopedBatch(new InactiveUserDeactivationBatch(), users);
        batch.cutoff = System.now().addDays(1);

        Id previewId;
        System.runAs(users.get(RUNNER)) {
            Test.startTest();
            Id jobId = Database.executeBatch(batch);
            Test.stopTest();

            String title = 'Inactive user deactivation preview - ' + jobId;
            List<ContentVersion> previews = [
                SELECT Id, OwnerId, FirstPublishLocationId, VersionData, ContentDocumentId
                FROM ContentVersion WHERE Title = :title WITH USER_MODE
            ];
            System.Assert.areEqual(1, previews.size(), 'The runner should find one report for this scope.');
            ContentVersion preview = previews[0];
            previewId = preview.Id;
            System.Assert.areEqual(UserInfo.getUserId(), preview.OwnerId, 'The runner must own the file.');
            System.Assert.areEqual(UserInfo.getUserId(), preview.FirstPublishLocationId, 'Publish only to personal Files.');
            System.Assert.areEqual('UserId\n' + users.get(CLOSED_CASE).Id, preview.VersionData.toString(),
                'The report should contain only the eligible user.');
            Id documentId = preview.ContentDocumentId;
            for (ContentDocumentLink link : [
                SELECT LinkedEntityId FROM ContentDocumentLink WHERE ContentDocumentId = :documentId
            ]) {
                System.Assert.areEqual(UserInfo.getUserId(), link.LinkedEntityId, 'No records or other users may be linked.');
            }
        }

        System.runAs(users.get(CLOSED_CASE)) {
            Integer visibleReports = [SELECT COUNT() FROM ContentVersion WHERE Id = :previewId WITH USER_MODE];
            System.Assert.areEqual(0, visibleReports, 'The affected user must not see the preview even with its ID.');
        }
        System.Assert.isTrue(loadFixtures().get(CLOSED_CASE).IsActive, 'Preview must not deactivate its candidate.');
    }

    @IsTest
    static void liveBatch_doesNotDeactivateBoundaryAgeUsers() {
        Map<String, User> users = loadFixtures();
        InactiveUserDeactivationBatch batch = scopedBatch(new InactiveUserDeactivationBatch(true), users);
        batch.cutoff = users.get(CLOSED_CASE).CreatedDate;

        System.runAs(users.get(RUNNER)) {
            Test.startTest();
            Database.executeBatch(batch);
            Test.stopTest();
        }

        System.Assert.isTrue(loadFixtures().get(CLOSED_CASE).IsActive, 'Exactly 90 days old is not older than 90 days.');
    }

    @IsTest
    static void liveBatch_deactivatesAFullScope() {
        Map<String, User> users = loadFixtures();
        String unique = String.valueOf(Crypto.getRandomLong());
        List<User> fullScope = new List<User>();
        for (Integer index = 0; index < 200; index++) {
            fullScope.add(makeUser('Bulk' + index, unique, users.get(CLOSED_CASE).ProfileId));
        }
        insert fullScope;

        Set<Id> scopeIds = new Map<Id, User>(fullScope).keySet();
        InactiveUserDeactivationBatch batch = new InactiveUserDeactivationBatch(true);
        batch.testUserIds = scopeIds;
        batch.cutoff = System.now().addDays(1);

        System.runAs(users.get(RUNNER)) {
            Test.startTest();
            Database.executeBatch(batch);
            Test.stopTest();
        }

        Integer deactivated = [SELECT COUNT() FROM User WHERE Id IN :scopeIds AND IsActive = false];
        System.Assert.areEqual(200, deactivated, 'The entire scope should be deactivated.');
    }

    @IsTest
    static void start_rejectsNonAdministratorEvenIfExempt() {
        Map<String, User> users = loadFixtures();
        System.runAs(users.get(EXEMPT)) {
            try {
                new InactiveUserDeactivationBatch().start(null);
                System.Assert.fail('A runner without full visibility must be rejected.');
            } catch (InactiveUserDeactivationBatch.ConfigurationException error) {
                System.Assert.isTrue(error.getMessage().contains('Modify All Data'), error.getMessage());
            }
        }
    }

    private static Map<String, User> loadFixtures() {
        Map<String, User> users = new Map<String, User>();
        for (User person : [SELECT Id, LastName, IsActive, CreatedDate, ProfileId FROM User WHERE Alias = :TEST_ALIAS]) {
            users.put(person.LastName, person);
        }
        return users;
    }

    private static User makeUser(String role, String unique, Id profileId) {
        return new User(
            Alias = TEST_ALIAS,
            LastName = role,
            Email = role + '@example.com',
            Username = role + '.' + unique + '@example.com',
            ProfileId = profileId,
            IsActive = true,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles'
        );
    }

    private static InactiveUserDeactivationBatch scopedBatch(InactiveUserDeactivationBatch batch, Map<String, User> users) {
        batch.testUserIds = new Map<Id, User>(users.values()).keySet();
        return batch;
    }
}
