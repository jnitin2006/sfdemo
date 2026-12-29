/** Previews or deactivates inactive internal users with no protected ownership or assignments. */
public with sharing class InactiveUserDeactivationBatch implements Database.Batchable<SObject> {
    private static final Integer INACTIVITY_DAYS = 90;
    private static final String EXEMPTION_SET = 'Inactive_User_Deactivation_Exemption';
    private static final String TERRITORY_ASSOCIATION = 'UserTerritory2Association';
    private static final Set<String> INTERNAL_USER_TYPES = new Set<String>{ 'Standard', 'CsnOnly', 'ChatterModerator' };
    private static final String INACTIVE_USERS =
        'SELECT Id FROM User WHERE IsActive = true AND UserType IN :internalUserTypes' +
        ' AND Id != :runnerId AND Profile.PermissionsModifyAllData = false AND Profile.PermissionsManageUsers = false' +
        ' AND (LastLoginDate < :cutoff OR (LastLoginDate = null AND CreatedDate < :cutoff))';

    private final Boolean deactivate;
    @TestVisible private Datetime cutoff = System.now().addDays(-INACTIVITY_DAYS);
    @TestVisible private Set<Id> testUserIds;

    /** Creates a preview that reports eligible users without changing their accounts. */
    public InactiveUserDeactivationBatch() {
        this(false);
    }

    /**
     * Selects preview or live mode.
     * @param deactivate True to deactivate; otherwise only record preview results.
     */
    public InactiveUserDeactivationBatch(Boolean deactivate) {
        this.deactivate = deactivate == true;
    }

    /**
     * Selects candidates after validating the runner and exemption setup.
     * @param context The batch job context.
     * @return A cursor over potentially eligible users.
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        requireAdministrator();
        exemptionPermissionSetId();
        Map<String, Object> binds = eligibilityBinds();
        String query = INACTIVE_USERS;
        if (testUserIds != null) {
            query += ' AND Id IN :testUserIds';
            binds.put('testUserIds', testUserIds);
        }
        return Database.getQueryLocatorWithBinds(query, binds, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Rechecks eligibility before previewing or updating a scope.
     * @param context The batch job context.
     * @param scope The candidate users in this transaction.
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        requireAdministrator();
        Set<Id> candidateIds = eligibleIds(new Map<Id, SObject>(scope).keySet(), exemptionPermissionSetId());
        if (deactivate) {
            List<User> updates = new List<User>();
            for (Id candidateId : candidateIds) {
                updates.add(new User(Id = candidateId, IsActive = false));
            }
            if (!updates.isEmpty()) {
                update as user updates;
            }
        } else {
            Logger log = Logger.forComponent('InactiveUserDeactivationBatch');
            for (Id candidateId : candidateIds) {
                log.info('Eligible for deactivation (preview job ' + context.getJobId() + ').', candidateId);
            }
            Logger.flushMessagesOrThrow();
        }
    }

    /**
     * No post-processing; Salesforce reports scope errors on the Apex Job.
     * @param context The batch job context.
     */
    public void finish(Database.BatchableContext context) {
    }

    private Set<Id> eligibleIds(Set<Id> scopeIds, Id exemptionSetId) {
        Map<String, Object> binds = eligibilityBinds();
        binds.put('scopeIds', scopeIds);
        // Anti-joins don't load the potentially large sets of owned records.
        List<User> candidates = Database.queryWithBinds(
            INACTIVE_USERS + ' AND Id IN :scopeIds' +
            ' AND Id NOT IN (SELECT OwnerId FROM Case WHERE IsClosed = false)' +
            ' AND Id NOT IN (SELECT OwnerId FROM Opportunity)',
            binds,
            AccessLevel.SYSTEM_MODE
        );
        Set<Id> candidateIds = new Map<Id, User>(candidates).keySet();
        if (candidateIds.isEmpty()) {
            return candidateIds;
        }
        for (PermissionSetAssignment assignment : [
            SELECT AssigneeId FROM PermissionSetAssignment
            WHERE AssigneeId IN :candidateIds AND PermissionSetId = :exemptionSetId
            WITH SYSTEM_MODE
        ]) {
            candidateIds.remove(assignment.AssigneeId);
        }
        if (!candidateIds.isEmpty() && Schema.getGlobalDescribe().containsKey(TERRITORY_ASSOCIATION)) {
            for (SObject assignment : Database.queryWithBinds(
                'SELECT UserId FROM UserTerritory2Association WHERE UserId IN :candidateIds GROUP BY UserId',
                new Map<String, Object>{ 'candidateIds' => candidateIds },
                AccessLevel.SYSTEM_MODE
            )) {
                candidateIds.remove((Id) assignment.get('UserId'));
            }
        }

        return candidateIds;
    }

    private Map<String, Object> eligibilityBinds() {
        return new Map<String, Object>{
            'runnerId' => UserInfo.getUserId(), 'cutoff' => cutoff, 'internalUserTypes' => INTERNAL_USER_TYPES
        };
    }

    private static void requireAdministrator() {
        // A restricted runner could mistake hidden ownership or territory records for no records.
        Id runnerId = UserInfo.getUserId();
        if ([
            SELECT Profile.PermissionsModifyAllData FROM User WHERE Id = :runnerId WITH SYSTEM_MODE
        ].Profile.PermissionsModifyAllData != true) {
            throw new ConfigurationException('The batch runner must have Modify All Data on their profile.');
        }
    }

    private static Id exemptionPermissionSetId() {
        List<PermissionSet> exemptionSets = [
            SELECT Id FROM PermissionSet WHERE Name = :EXEMPTION_SET AND NamespacePrefix = null WITH SYSTEM_MODE
        ];
        if (exemptionSets.isEmpty()) {
            throw new ConfigurationException('Deploy the required exemption permission set before running the batch.');
        }
        return exemptionSets[0].Id;
    }

    @TestVisible private class ConfigurationException extends Exception {
    }
}
