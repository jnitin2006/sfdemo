@IsTest
private class CsvImportSchemaServiceTest {

    @IsTest
    static void listsImportableObjectsOnly() {
        Set<String> names = new Set<String>();
        for (CsvImportSchemaService.ObjectOption option : CsvImportSchemaService.getObjects()) {
            names.add(option.value);
            Assert.isFalse(option.value.endsWith('__mdt'), 'Custom metadata must not be offered: ' + option.value);
            Assert.isFalse(option.value.endsWith('__Share'), 'Share objects must not be offered: ' + option.value);
        }
        Assert.isTrue(names.contains('Account'));
        Assert.isTrue(names.contains('Contact'));
    }

    @IsTest
    static void listsFieldsWithIdFirstAndLookupDetails() {
        List<CsvImportSchemaService.FieldOption> fields = CsvImportSchemaService.getFields('contact');
        Assert.areEqual('Id', fields[0].apiName, 'Id must come first');
        CsvImportSchemaService.FieldOption accountLookup;
        for (CsvImportSchemaService.FieldOption option : fields) {
            if (option.apiName == 'AccountId') {
                accountLookup = option;
            }
        }
        Assert.isNotNull(accountLookup);
        Assert.areEqual(new List<String>{ 'Account' }, accountLookup.referenceTo);
        Assert.areEqual('Account', accountLookup.relationshipName);
        Assert.areEqual('REFERENCE', accountLookup.type);
    }

    @IsTest
    static void listsTextMatchableParentFields() {
        Set<String> names = new Set<String>();
        for (CsvImportSchemaService.FieldOption option : CsvImportSchemaService.getParentMatchFields('Account')) {
            names.add(option.apiName);
            Assert.isTrue(option.textMatchable);
        }
        Assert.isTrue(names.contains('Id'));
        Assert.isTrue(names.contains('Name'));
        Assert.isFalse(names.contains('AnnualRevenue'), 'Numbers cannot be matched as text');
    }

    @IsTest
    static void rejectsUnknownObjects() {
        for (String name : new List<String>{ null, '', 'No_Such_Object__c' }) {
            try {
                CsvImportSchemaService.describeObject(name);
                Assert.fail('Expected "' + name + '" to be rejected');
            } catch (CsvImportException expected) {
                Assert.isTrue(expected.getMessage().contains('not found'), expected.getMessage());
            }
        }
    }

    @IsTest
    static void identifiesMatchableFields() {
        Assert.isTrue(CsvImportSchemaService.isMatchable(Account.Id.getDescribe()));
        Assert.isTrue(CsvImportSchemaService.isMatchable(Case_SLA_Escalation__c.Unique_Key__c.getDescribe()));
        Assert.isFalse(CsvImportSchemaService.isMatchable(Contact.LastName.getDescribe()));
        Assert.isTrue(CsvImportSchemaService.isSupported(Contact.Birthdate.getDescribe()));
        Assert.isFalse(CsvImportSchemaService.isSupported(Contact.MailingAddress.getDescribe()));
    }
}
