/** Tests for Logger: messages are collected, then saved as ADP_Log__c records. */
@IsTest
private class LoggerTest {

    @IsTest
    static void savesEachLevelWithItsDetails() {
        Logger log = Logger.forComponent('LoggerTest');
        Id someId = UserInfo.getUserId();
        log.info('A note', someId);
        log.warn('A worry', someId);
        log.error('A problem', someId);
        Assert.areEqual(3, Logger.pendingCount());

        Logger.flushMessages();

        Assert.areEqual(0, Logger.pendingCount());
        List<ADP_Log__c> saved = [
            SELECT Component__c, Level__c, Message__c, Related_Record_Id__c, Running_Mode__c, Logged_On__c
            FROM ADP_Log__c ORDER BY Level__c
        ];
        Assert.areEqual(3, saved.size());
        Assert.areEqual('Error', saved[0].Level__c);
        Assert.areEqual('Info', saved[1].Level__c);
        Assert.areEqual('Warning', saved[2].Level__c);
        Assert.areEqual('LoggerTest', saved[0].Component__c);
        Assert.areEqual(String.valueOf(someId), saved[0].Related_Record_Id__c);
        Assert.areEqual('Screen or API', saved[0].Running_Mode__c);
        Assert.isNotNull(saved[0].Logged_On__c);
    }

    @IsTest
    static void keepsTheStackTraceOfAFailure() {
        try {
            throw new ADP_SoqlException('Something broke.');
        } catch (Exception error) {
            Logger.forComponent('LoggerTest').error(error);
        }
        Logger.flushMessages();

        ADP_Log__c saved = [SELECT Level__c, Message__c, Stack_Trace__c, Related_Record_Id__c FROM ADP_Log__c LIMIT 1];
        Assert.areEqual('Error', saved.Level__c);
        Assert.areEqual('Something broke.', saved.Message__c);
        Assert.isNotNull(saved.Stack_Trace__c);
        Assert.isNull(saved.Related_Record_Id__c);
    }

    @IsTest
    static void aFailureCanBeLinkedToARecord() {
        Id someId = UserInfo.getUserId();
        Logger.forComponent('LoggerTest').error(new ADP_SoqlException('Linked failure'), someId);
        Logger.flushMessages();

        Assert.areEqual(String.valueOf(someId), [SELECT Related_Record_Id__c FROM ADP_Log__c LIMIT 1].Related_Record_Id__c);
    }

    @IsTest
    static void flushingNothingDoesNothing() {
        Logger.flushMessages();
        Assert.areEqual(0, [SELECT COUNT() FROM ADP_Log__c]);
    }

    @IsTest
    static void veryLongMessagesAreShortenedInsteadOfFailing() {
        Logger.forComponent('LoggerTest').info('x'.repeat(40000), null);
        Logger.flushMessages();

        Assert.areEqual(32768, [SELECT Message__c FROM ADP_Log__c LIMIT 1].Message__c.length());
    }

    @IsTest
    static void recordsTheRunningMode() {
        Test.startTest();
        System.enqueueJob(new LogFromQueueable());
        Test.stopTest();

        Assert.areEqual('Queueable', [SELECT Running_Mode__c FROM ADP_Log__c LIMIT 1].Running_Mode__c);
    }

    /** A tiny background job that writes one log entry, so the test can see the "Queueable" running mode. */
    private class LogFromQueueable implements Queueable {
        public void execute(QueueableContext context) {
            Logger.forComponent('LoggerTest').info('From a background job', null);
            Logger.flushMessages();
        }
    }
}