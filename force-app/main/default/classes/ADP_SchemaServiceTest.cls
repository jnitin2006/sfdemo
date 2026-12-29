/** Tests for ADP_SchemaService: finding objects, fields and relationships. */
@IsTest
private class ADP_SchemaServiceTest {

    @IsTest
    static void findsVisibleObjectsIgnoringLetterCase() {
        Assert.areEqual('Account', ADP_SchemaService.getObject('Account').getName());
        Assert.areEqual('Account', ADP_SchemaService.getObject('account').getName());
        // Asking twice must give the same answer (the second answer comes from memory).
        Assert.areEqual('Contact', ADP_SchemaService.getObject('Contact').getName());
        Assert.areEqual('Contact', ADP_SchemaService.getObject('Contact').getName());
    }

    @IsTest
    static void rejectsMissingObjects() {
        for (String badName : new List<String>{ null, '', 'No_Such_Object__c' }) {
            try {
                ADP_SchemaService.getObject(badName);
                Assert.fail('Expected a rejection for: ' + badName);
            } catch (ADP_SoqlException error) {
                Assert.isTrue(String.isNotBlank(error.getMessage()));
            }
        }
    }

    @IsTest
    static void resolvesOwnFieldsAndParentPaths() {
        Schema.DescribeSObjectResult account = ADP_SchemaService.getObject('Account');
        ADP_SchemaService.FieldInfo ownField = ADP_SchemaService.resolveField(account, 'Name');
        Assert.areEqual('Name', ownField.field.getName());
        Assert.areEqual('Account', ownField.owningObject.getName());

        ADP_SchemaService.FieldInfo ownerName = ADP_SchemaService.resolveField(account, 'Owner.Name');
        Assert.areEqual('Name', ownerName.field.getName());
        Assert.areEqual('User', ownerName.owningObject.getName());

        Schema.DescribeSObjectResult contact = ADP_SchemaService.getObject('Contact');
        ADP_SchemaService.FieldInfo deep = ADP_SchemaService.resolveField(contact, 'Account.Owner.Name');
        Assert.areEqual('User', deep.owningObject.getName());
        Assert.areEqual('Account.Owner.Name', deep.fieldPath);
    }

    @IsTest
    static void triesEachKindOfRecordForLinksThatCanPointToSeveral() {
        // Case Owner can be a user or a queue; Email only exists on users, so the user must be found.
        Schema.DescribeSObjectResult caseObject = ADP_SchemaService.getObject('Case');
        ADP_SchemaService.FieldInfo ownerEmail = ADP_SchemaService.resolveField(caseObject, 'Owner.Email');
        Assert.areEqual('User', ownerEmail.owningObject.getName());
    }

    @IsTest
    static void rejectsFieldsAndLinksThatDoNotExist() {
        Schema.DescribeSObjectResult account = ADP_SchemaService.getObject('Account');
        for (String badPath : new List<String>{ 'No_Such_Field__c', 'NoSuchLink.Name', 'Owner.No_Such_Field__c' }) {
            try {
                ADP_SchemaService.resolveField(account, badPath);
                Assert.fail('Expected a rejection for: ' + badPath);
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'was not found');
            }
        }
    }

    @IsTest
    static void findsChildObjects() {
        Schema.DescribeSObjectResult account = ADP_SchemaService.getObject('Account');
        Assert.areEqual('Contact', ADP_SchemaService.getChildObject(account, 'Contacts').getName());
        Assert.areEqual('Contact', ADP_SchemaService.getChildObject(account, 'contacts').getName());
        try {
            ADP_SchemaService.getChildObject(account, 'NoSuchChildren');
            Assert.fail('Expected a rejection for an unknown child list.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'does not exist');
        }
    }
}