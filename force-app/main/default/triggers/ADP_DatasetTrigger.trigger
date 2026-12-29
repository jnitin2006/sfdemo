/**
 * The one trigger for ADP_Dataset__c. It holds no logic: it hands over to the trigger framework,
 * which runs the handlers listed in Trigger_Setting__mdt (for example the dataset guard).
 */
trigger ADP_DatasetTrigger on ADP_Dataset__c (before insert, before update, before delete) {
    Triggers.run(ADP_Dataset__c.SObjectType);
}