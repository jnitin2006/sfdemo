/**
 * The one trigger for Account. It holds no logic: it hands over to the trigger framework,
 * which runs the handlers listed in Trigger_Setting__mdt (for example Account_Priority).
 */
trigger AccountTrigger on Account (before insert, before update) {
    Triggers.run(Account.SObjectType);
}
