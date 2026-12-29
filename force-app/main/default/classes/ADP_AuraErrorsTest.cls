/** Tests for ADP_AuraErrors: what a screen sees when something goes wrong. */
@IsTest
private class ADP_AuraErrorsTest {

    @IsTest
    static void ourOwnMessagesPassThroughUnchanged() {
        AuraHandledException wrapped = ADP_AuraErrors.wrap(new ADP_SoqlException('Pick an object first.'), 'SomeController');

        Assert.areEqual('Pick an object first.', wrapped.getMessage());
        Assert.areEqual(0, [SELECT COUNT() FROM ADP_Log__c], 'Expected problems are not logged.');
    }

    @IsTest
    static void unexpectedProblemsAreLoggedAndHidden() {
        AuraHandledException wrapped = ADP_AuraErrors.wrap(new NullPointerException(), 'SomeController');

        Assert.isTrue(wrapped.getMessage().contains('Something went wrong'));
        ADP_Log__c logged = [SELECT Component__c, Level__c FROM ADP_Log__c LIMIT 1];
        Assert.areEqual('SomeController', logged.Component__c);
        Assert.areEqual('Error', logged.Level__c);
    }
}