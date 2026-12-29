/**
 * Helper that sets up people and datasets for the dataset tests.
 *
 * Why it exists: several tests need "a person who is an ADP SOQL Designer" and "a person who is not".
 * Building them in one place stops the test classes from repeating the same set-up code.
 */
@IsTest
public class ADP_DatasetTestData {

    /**
     * Creates a test person.
     * @param withDesignerPermission True to give the ADP SOQL Designer permission set.
     * @return The saved person. Run the test steps inside System.runAs(person).
     */
    public static User createUser(Boolean withDesignerPermission) {
        Profile adminProfile = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        String unique = String.valueOf(Math.abs(Crypto.getRandomInteger())) + String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User person = new User(
            Alias = 'adptest',
            Email = 'adp.test.' + unique + '@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Tester',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = adminProfile.Id,
            TimeZoneSidKey = 'America/New_York',
            Username = 'adp.test.' + unique + '@example.com.adp'
        );
        insert person;

        if (withDesignerPermission) {
            PermissionSet designerSet = [SELECT Id FROM PermissionSet WHERE Name = 'ADP_SOQL_Designer' LIMIT 1];
            insert new PermissionSetAssignment(AssigneeId = person.Id, PermissionSetId = designerSet.Id);
        }
        return person;
    }

    /**
     * Builds (without saving) a dataset whose saved choices, query, object and validation stamp all agree.
     * @return A consistent dataset for the Account object.
     */
    public static ADP_Dataset__c consistentDataset() {
        ADP_SoqlCriteria criteria = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id', 'Name' });
        return new ADP_Dataset__c(
            Name = 'Test dataset',
            Object_API_Name__c = 'Account',
            Criteria_JSON__c = criteria.toJson(),
            Generated_SOQL__c = ADP_SoqlGenerator.generate(criteria),
            Last_Validated_On__c = System.now()
        );
    }

    /**
     * Creates a request to save a simple Account dataset.
     * @param name The dataset name.
     * @return A request ready to hand to ADP_DatasetService.save().
     */
    public static ADP_DatasetService.SaveRequest accountRequest(String name) {
        ADP_DatasetService.SaveRequest request = new ADP_DatasetService.SaveRequest();
        request.name = name;
        request.description = 'Created by a test.';
        request.criteria = ADP_SoqlTestData.recipe('Account', new List<String>{ 'Id', 'Name' });
        return request;
    }

    /**
     * Gives a dataset Id that looks real but matches no record.
     * @return An Id with the dataset prefix that does not exist.
     */
    public static Id unknownDatasetId() {
        return Id.valueOf(ADP_Dataset__c.SObjectType.getDescribe().getKeyPrefix() + '000000000001');
    }
}