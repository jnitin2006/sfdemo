/**
 * A quick "does this dataset still add up?" check, used by the trigger guard.
 *
 * Why it exists: the saved choices (Criteria JSON), the finished query (Generated SOQL), the object
 * name and the "last validated" stamp must always agree. This class rebuilds the query from the saved
 * choices and compares it with the stored query. It reads no records and runs no query, so it is safe
 * and cheap to use inside a trigger.
 *
 * !Tested-By: ADP_DatasetConsistencyCheckerTest
 */
public with sharing class ADP_DatasetConsistencyChecker {

    /**
     * Looks for the first thing that does not add up.
     * @param dataset The dataset to check (as it will be saved).
     * @return A plain-words message about the first problem, or null when everything agrees.
     */
    public static String findProblem(ADP_Dataset__c dataset) {
        ADP_SoqlCriteria criteria;
        String rebuiltSoql;
        try {
            criteria = ADP_SoqlCriteria.fromJson(dataset.Criteria_JSON__c);
            rebuiltSoql = ADP_SoqlGenerator.generate(criteria);
        } catch (ADP_SoqlException error) {
            return error.getMessage();
        }

        if (rebuiltSoql != dataset.Generated_SOQL__c) {
            return 'The saved query does not match the saved choices. Open the dataset in SOQL Studio and save it again.';
        }
        if (String.isBlank(dataset.Object_API_Name__c) || !dataset.Object_API_Name__c.equalsIgnoreCase(criteria.baseObject)) {
            return 'The dataset\'s object does not match the saved choices. Open the dataset in SOQL Studio and save it again.';
        }
        if (dataset.Last_Validated_On__c == null) {
            return 'The dataset has not passed its checks yet. Open it in SOQL Studio and save it first.';
        }
        return null;
    }
}