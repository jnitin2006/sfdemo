/**
 * Fixed values about datasets (ADP_Dataset__c) shared by the dataset classes.
 *
 * Why it exists: the name of the designer permission and the list of protected fields
 * are used by the service, the trigger guard and the checks. Keeping them here means
 * there is exactly one list to maintain.
 */
public with sharing class ADP_DatasetConstants {

    /** Not meant to be created; this class only holds values. */
    private ADP_DatasetConstants() {
    }

    /** Said whenever a dataset cannot be found (or cannot be seen by the person). */
    public static final String NOT_FOUND_MESSAGE =
        'That dataset could not be found, or you cannot see it. Reload and try again.';

    /** The custom permission that lets a person create or change datasets in SOQL Studio. */
    public static final String DESIGNER_PERMISSION = 'ADP_SOQL_Designer';

    /**
     * Fields that only SOQL Studio may change. They describe the query itself, so
     * changing them by hand (data loader, API, flow) could make a dataset lie about what it finds.
     */
    public static final Set<Schema.SObjectField> PROTECTED_FIELDS = new Set<Schema.SObjectField>{
        ADP_Dataset__c.Object_API_Name__c,
        ADP_Dataset__c.Criteria_JSON__c,
        ADP_Dataset__c.Generated_SOQL__c,
        ADP_Dataset__c.Last_Validated_On__c,
        ADP_Dataset__c.Last_Preview_Count__c
    };

    /**
     * Everything about a dataset that must stand still while it is switched on: the query details plus the
     * name and description. Only "Is Active" itself may change (to switch the dataset off).
     */
    public static final Set<Schema.SObjectField> LOCKED_WHILE_ACTIVE = buildLockedWhileActive();

    private static Set<Schema.SObjectField> buildLockedWhileActive() {
        Set<Schema.SObjectField> locked = new Set<Schema.SObjectField>(PROTECTED_FIELDS);
        locked.add(ADP_Dataset__c.Name);
        locked.add(ADP_Dataset__c.Description__c);
        return locked;
    }
}