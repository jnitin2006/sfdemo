/**
 * Sets Inventory__c.Unique_Key__c to ProductId:LocationId so each product has only one inventory record
 * per warehouse (CRM-TEST-004). Registered in Trigger_Setting__mdt (record Inventory_Key).
 *
 * !Tested-By: InventoryReservationServiceTest
 */
public with sharing class InventoryKeyHandler implements Triggers.BeforeInsert, Triggers.BeforeUpdate {

    /** Runs before new inventory records are saved. */
    public void beforeInsert(Triggers.Context context) {
        setKeys(context.NewList);
    }

    /** Runs before changed inventory records are saved. */
    public void beforeUpdate(Triggers.Context context) {
        setKeys(context.NewList);
    }

    private static void setKeys(List<SObject> records) {
        for (SObject record : records) {
            Inventory__c inventory = (Inventory__c) record;
            inventory.Unique_Key__c = InventoryService.key(inventory.Product__c, inventory.Location__c);
        }
    }
}
