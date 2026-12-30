/**
 * The one trigger for Inventory__c. It holds no logic: the trigger framework runs the handlers
 * listed in Trigger_Setting__mdt (for example Inventory_Key).
 */
trigger InventoryTrigger on Inventory__c (before insert, before update) {
    Triggers.run(Inventory__c.SObjectType);
}
