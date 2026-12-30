/**
 * Inventory balances used by order reservations (CRM-TEST-004).
 *
 * Locking: every caller locks all the Inventory__c rows it needs in ONE `FOR UPDATE` query, after locking
 * the reservations it changes. Rows are then changed and saved in ascending Id order. SOQL doesn't allow
 * ORDER BY together with FOR UPDATE, so a single query per transaction is what keeps the lock order consistent.
 * A lock timeout becomes an InventoryException with a "try again" message.
 *
 * WITHOUT SHARING (justified, approved in the CRM-TEST-004 plan): stock must be checked and reserved against
 * every inventory record, whatever the running user can see. Otherwise a user with limited visibility
 * could oversell. The class has no user-facing entry point; it is only called by InventoryReservationService
 * from trigger automation, and all access is explicitly system mode.
 *
 * !Tested-By: InventoryReservationServiceTest
 */
public without sharing class InventoryService {

    public static final String LOCK_MESSAGE = 'Inventory is being updated by another transaction. Try again in a moment.';

    private static final Logger LOG = Logger.forComponent('InventoryService');

    /** Thrown when inventory can't be locked or saved consistently. */
    public class InventoryException extends Exception {}

    /** Unique key of an inventory record: ProductId:LocationId. Null when either part is missing. */
    public static String key(Id productId, Id locationId) {
        if (productId == null || locationId == null) {
            return null;
        }
        return String.valueOf(productId) + ':' + String.valueOf(locationId);
    }

    /**
     * Locks, in one query, the inventory rows of the given products at the given warehouses plus the rows
     * with the given Ids.
     */
    public static Map<Id, Inventory__c> lock(Set<Id> productIds, Set<Id> locationIds, Set<Id> inventoryIds) {
        try {
            return new Map<Id, Inventory__c>([
                SELECT Id, Product__c, Product__r.Name, Location__c, Total_Quantity__c, Reserved_Quantity__c
                FROM Inventory__c
                WHERE Id IN :inventoryIds OR (Product__c IN :productIds AND Location__c IN :locationIds)
                WITH SYSTEM_MODE
                FOR UPDATE
            ]);
        } catch (QueryException e) {
            LOG.error(e);
            throw new InventoryException(LOCK_MESSAGE, e);
        }
    }

    /** Indexes inventory rows by ProductId:LocationId. */
    public static Map<String, Inventory__c> byKey(List<Inventory__c> inventories) {
        Map<String, Inventory__c> result = new Map<String, Inventory__c>();
        for (Inventory__c inventory : inventories) {
            result.put(key(inventory.Product__c, inventory.Location__c), inventory);
        }
        return result;
    }

    /** Units that can still be reserved. */
    public static Decimal available(Inventory__c inventory) {
        return nz(inventory.Total_Quantity__c) - nz(inventory.Reserved_Quantity__c);
    }

    /** Adds (or, when negative, removes) reserved units in memory. Never lets Reserved go below zero. */
    public static void addReserved(Inventory__c inventory, Decimal delta) {
        Decimal reserved = nz(inventory.Reserved_Quantity__c) + nz(delta);
        if (reserved < 0) {
            LOG.warn('Reserved quantity would go below zero and was set to 0.', inventory.Id);
            reserved = 0;
        }
        inventory.Reserved_Quantity__c = reserved;
    }

    /** Saves the changed inventory rows in ascending Id order. Any failure rolls the whole save back. */
    public static void save(Map<Id, Inventory__c> inventories, Set<Id> changedIds) {
        if (changedIds.isEmpty()) {
            return;
        }
        List<Id> ids = new List<Id>(changedIds);
        ids.sort();
        List<Inventory__c> rows = new List<Inventory__c>();
        for (Id inventoryId : ids) {
            Inventory__c inventory = inventories.get(inventoryId);
            rows.add(new Inventory__c(Id = inventory.Id, Reserved_Quantity__c = inventory.Reserved_Quantity__c));
        }
        update as system rows;
    }

    /** Treats a blank number as zero. */
    public static Decimal nz(Decimal value) {
        return value == null ? 0 : value;
    }
}
