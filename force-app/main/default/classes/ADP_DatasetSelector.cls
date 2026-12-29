/**
 * The only place that reads datasets (ADP_Dataset__c) from the database.
 *
 * Why it exists: keeping every dataset query in one class means the list of fields and the
 * security rules (the query runs as the current person) are written once.
 *
 * !Tested-By: ADP_DatasetSelectorTest
 */
public with sharing class ADP_DatasetSelector {

    /** Most datasets a pick list will show. */
    private static final Integer MAX_LIST_SIZE = 2000;

    /**
     * Finds one dataset.
     * @param datasetId The dataset's Id.
     * @return The dataset, or null when it does not exist or the person cannot see it.
     */
    public static ADP_Dataset__c selectById(Id datasetId) {
        List<ADP_Dataset__c> datasets = [
            SELECT Id, Name, Description__c, Object_API_Name__c, Criteria_JSON__c, Generated_SOQL__c,
                   Is_Active__c, Last_Validated_On__c, Last_Preview_Count__c
            FROM ADP_Dataset__c
            WHERE Id = :datasetId
            WITH USER_MODE
            LIMIT 1
        ];
        return datasets.isEmpty() ? null : datasets[0];
    }

    /**
     * Lists every dataset the person can see, for pick lists. Query details are left out to keep it light.
     * @return Datasets ordered by name (at most MAX_LIST_SIZE).
     */
    public static List<ADP_Dataset__c> selectAllForList() {
        return [
            SELECT Id, Name, Object_API_Name__c, Is_Active__c, Last_Preview_Count__c, Last_Validated_On__c
            FROM ADP_Dataset__c
            WITH USER_MODE
            ORDER BY Name
            LIMIT :MAX_LIST_SIZE
        ];
    }

    /**
     * Finds several datasets by Id, with everything needed to export them.
     * @param datasetIds The datasets' Ids.
     * @return The datasets the person can see, ordered by name.
     */
    public static List<ADP_Dataset__c> selectByIds(Set<Id> datasetIds) {
        return [
            SELECT Id, Name, Description__c, Object_API_Name__c, Criteria_JSON__c, Generated_SOQL__c,
                   Is_Active__c, Last_Validated_On__c, Last_Preview_Count__c
            FROM ADP_Dataset__c
            WHERE Id IN :datasetIds
            WITH USER_MODE
            ORDER BY Name
        ];
    }

    /**
     * Finds datasets by exact name, so an import can tell which names already exist.
     * @param names The names to look for.
     * @return The datasets with those names that the person can see.
     */
    public static List<ADP_Dataset__c> selectByNames(Set<String> names) {
        return [
            SELECT Id, Name, Is_Active__c
            FROM ADP_Dataset__c
            WHERE Name IN :names
            WITH USER_MODE
        ];
    }
}