/**
 * Works out who to notify for a Case SLA escalation (CRM-TEST-003).
 *
 *  Level 1 (warning):   the Case owner. For a queue, its active user members.
 *  Level 2 (breached):  the owner(s) and the owner's manager (the support manager).
 *  Level 3 (director):  the owner's manager's manager (the support director).
 *
 * Inactive users are skipped. When nobody is left, the active user members of the fallback public group
 * from SLA_Monitor_Setting__mdt are used. Reads User and GroupMember in system mode because the monitor
 * must find recipients the running user may not be able to see.
 *
 * !Tested-By: CaseSlaEscalationServiceTest
 */
public inherited sharing class CaseSlaRecipientResolver {

    private static final String USER_PREFIX = User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();

    private final Map<Id, User> ownerUsers = new Map<Id, User>();
    private final Map<Id, Set<Id>> activeMembersByQueue = new Map<Id, Set<Id>>();
    private final Set<Id> fallbackUsers = new Set<Id>();
    private final Map<Id, String> namesById = new Map<Id, String>();

    /** Loads everything needed for these Cases with a fixed number of queries. */
    public CaseSlaRecipientResolver(List<Case> cases, String fallbackGroupName) {
        Set<Id> userOwnerIds = new Set<Id>();
        Set<Id> queueIds = new Set<Id>();
        for (Case record : cases) {
            if (record.OwnerId == null) {
                continue;
            }
            if (String.valueOf(record.OwnerId).startsWith(USER_PREFIX)) {
                userOwnerIds.add(record.OwnerId);
            } else {
                queueIds.add(record.OwnerId);
            }
        }

        if (!userOwnerIds.isEmpty()) {
            ownerUsers.putAll([
                SELECT Id, Name, IsActive,
                       ManagerId, Manager.Name, Manager.IsActive,
                       Manager.ManagerId, Manager.Manager.Name, Manager.Manager.IsActive
                FROM User
                WHERE Id IN :userOwnerIds
                WITH SYSTEM_MODE
            ]);
        }

        List<GroupMember> memberships = new List<GroupMember>();
        if (!queueIds.isEmpty()) {
            memberships.addAll([SELECT GroupId, UserOrGroupId FROM GroupMember WHERE GroupId IN :queueIds WITH SYSTEM_MODE]);
        }
        List<GroupMember> fallbackMemberships = new List<GroupMember>();
        if (String.isNotBlank(fallbackGroupName)) {
            fallbackMemberships = [
                SELECT UserOrGroupId FROM GroupMember
                WHERE Group.DeveloperName = :fallbackGroupName AND Group.Type = 'Regular'
                WITH SYSTEM_MODE
            ];
        }

        Set<Id> memberUserIds = new Set<Id>();
        for (GroupMember member : memberships) {
            if (isUser(member.UserOrGroupId)) {
                memberUserIds.add(member.UserOrGroupId);
            }
        }
        for (GroupMember member : fallbackMemberships) {
            if (isUser(member.UserOrGroupId)) {
                memberUserIds.add(member.UserOrGroupId);
            }
        }
        Map<Id, User> activeMembers = memberUserIds.isEmpty()
            ? new Map<Id, User>()
            : new Map<Id, User>([SELECT Id, Name FROM User WHERE Id IN :memberUserIds AND IsActive = TRUE WITH SYSTEM_MODE]);
        for (User member : activeMembers.values()) {
            namesById.put(member.Id, member.Name);
        }

        for (GroupMember member : memberships) {
            if (activeMembers.containsKey(member.UserOrGroupId)) {
                if (!activeMembersByQueue.containsKey(member.GroupId)) {
                    activeMembersByQueue.put(member.GroupId, new Set<Id>());
                }
                activeMembersByQueue.get(member.GroupId).add(member.UserOrGroupId);
            }
        }
        for (GroupMember member : fallbackMemberships) {
            if (activeMembers.containsKey(member.UserOrGroupId)) {
                fallbackUsers.add(member.UserOrGroupId);
            }
        }
    }

    /** Returns the active users to notify for a Case at an escalation level. Never null. */
    public Set<Id> recipientsFor(Case record, Integer level) {
        Set<Id> recipients = new Set<Id>();
        User owner = ownerUsers.get(record.OwnerId);

        if (level == CaseSlaCalculator.LEVEL_WARNING || level == CaseSlaCalculator.LEVEL_BREACHED) {
            if (owner != null) {
                addIfActive(recipients, owner.Id, owner.Name, owner.IsActive);
            } else if (activeMembersByQueue.containsKey(record.OwnerId)) {
                recipients.addAll(activeMembersByQueue.get(record.OwnerId));
            }
        }
        if (level == CaseSlaCalculator.LEVEL_BREACHED && owner != null && owner.ManagerId != null) {
            addIfActive(recipients, owner.ManagerId, owner.Manager.Name, owner.Manager.IsActive);
        }
        if (level == CaseSlaCalculator.LEVEL_DIRECTOR && owner != null && owner.ManagerId != null && owner.Manager.ManagerId != null) {
            addIfActive(recipients, owner.Manager.ManagerId, owner.Manager.Manager.Name, owner.Manager.Manager.IsActive);
        }

        if (recipients.isEmpty()) {
            recipients.addAll(fallbackUsers);
        }
        return recipients;
    }

    /** Describes recipients for the escalation history, for example "Ana Lee (005...)". */
    public String describe(Set<Id> recipients) {
        List<String> parts = new List<String>();
        for (Id recipient : recipients) {
            String name = namesById.get(recipient);
            parts.add(name == null ? String.valueOf(recipient) : name + ' (' + recipient + ')');
        }
        parts.sort();
        return String.join(parts, ', ');
    }

    private void addIfActive(Set<Id> recipients, Id userId, String name, Boolean isActive) {
        if (isActive == true) {
            recipients.add(userId);
            namesById.put(userId, name);
        }
    }

    private static Boolean isUser(Id recordId) {
        return recordId != null && String.valueOf(recordId).startsWith(USER_PREFIX);
    }
}
