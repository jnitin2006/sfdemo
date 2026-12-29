/** Tests for ADP_SoqlIdentifiers: only plain names may get into a query. */
@IsTest
private class ADP_SoqlIdentifiersTest {

    @IsTest
    static void acceptsPlainNamesAndParentPaths() {
        Assert.areEqual('Account', ADP_SoqlIdentifiers.requireName('Account', 'object'));
        Assert.areEqual('My_Field__c', ADP_SoqlIdentifiers.requireName('My_Field__c', 'field'));
        Assert.areEqual('Owner.Manager.Name', ADP_SoqlIdentifiers.requireFieldPath('Owner.Manager.Name', 'field'));
    }

    @IsTest
    static void rejectsEmptyAndSneakyNames() {
        List<String> badNames = new List<String>{ null, '', ' ', 'Name; DELETE', 'a b', '1Field', 'Name--', 'x\'y' };
        for (String badName : badNames) {
            try {
                ADP_SoqlIdentifiers.requireName(badName, 'object');
                Assert.fail('Expected a rejection for: ' + badName);
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'object is missing or not valid');
            }
        }
    }

    @IsTest
    static void rejectsBadFieldPaths() {
        for (String badPath : new List<String>{ null, 'Owner..Name', '.Name', 'Name.', 'Owner.Na me' }) {
            try {
                ADP_SoqlIdentifiers.requireFieldPath(badPath, 'field');
                Assert.fail('Expected a rejection for: ' + badPath);
            } catch (ADP_SoqlException error) {
                ADP_SoqlTestData.assertMessageContains(error, 'field is missing or not valid');
            }
        }
    }

    @IsTest
    static void rejectsPathsThatGoTooManyLevelsUp() {
        Assert.areEqual('A.B.C.D.E.F', ADP_SoqlIdentifiers.requireFieldPath('A.B.C.D.E.F', 'field'));
        try {
            ADP_SoqlIdentifiers.requireFieldPath('A.B.C.D.E.F.G', 'field');
            Assert.fail('Expected a rejection for a path of more than 5 parent levels.');
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, 'more than 5 levels');
        }
    }
}