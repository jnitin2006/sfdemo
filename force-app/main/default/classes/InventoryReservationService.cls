/**
 * Creates, resizes, reactivates and releases inventory reservations for order products (CRM-TEST-004).
 *
 * Rules:
 *  - An order product has at most one reservation (Unique_Key__c = OrderItem Id). Reserving again reactivates
 *    or resizes it, so retries and repeated triggers never create duplicates.
 *  - Reserving works in groups (an order, or a single order product). A group is all-or-nothing: if any
 *    product lacks inventory or stock, nothing in that group is reserved and an error is returned for it.
 *    Other groups in the same call are not affected. Groups are processed in ascending Id order.
 *  - Quantities are aggregated per inventory record, so several products drawing on the same stock are
 *    checked together.
 *  - Releasing only touches Active reservations, so stock is never released twice.
 *
 * Transactions: everything is synchronous. Reservations are locked first, then inventory (one FOR UPDATE
 * query each). Any DML failure throws, which rolls back the whole save.
 *
 * WITHOUT SHARING (justified, approved in the CRM-TEST-004 plan): reservations and stock must be read and
 * changed for every record, whatever the running user can see, to stop overselling. It has no
 * user-facing entry point; it is only called from trigger handlers, and all access is explicitly system mode.
 *
 * !Tested-By: InventoryReservationServiceTest
 */
public without sharing class InventoryReservationService {

    public static final String ACTIVE = 'Active';
    public static final String RELEASED = 'Released';

    @TestVisible
    private static final String MISSING_WAREHOUSE = 'Choose a Warehouse on the order before activating it.';
    @TestVisible
    private static final String MISSING_INVENTORY = 'There is no inventory record for {0} at this warehouse.';
    @TestVisible
    private static final String INSUFFICIENT_STOCK = 'Not enough stock of {0}: {1} more needed but only {2} available.';

    /** One order product that should hold an active reservation of `quantity` units at `locationId`. */
    private class Line {
        final Id groupId;
        final OrderItem item;
        final Id locationId;
        final Decimal quantity;

        Line(Id groupId, OrderItem item, Id locationId, Decimal quantity) {
            this.groupId = groupId;
            this.item = item;
            this.locationId = locationId;
            this.quantity = InventoryService.nz(quantity);
        }
    }

    /**
     * Reserves stock for every product on the given orders, at each order's warehouse.
     * Returns an error message for each order that could not be fully reserved; those orders reserve nothing.
     */
    public static Map<Id, String> reserveOrders(List<Order> orders) {
        Map<Id, String> errors = new Map<Id, String>();
        Map<Id, Id> warehouseByOrder = new Map<Id, Id>();
        for (Order record : orders) {
            if (record.Warehouse__c == null) {
                errors.put(record.Id, MISSING_WAREHOUSE);
            } else {
                warehouseByOrder.put(record.Id, record.Warehouse__c);
            }
        }
        if (warehouseByOrder.isEmpty()) {
            return errors;
        }

        Set<Id> orderIds = warehouseByOrder.keySet();
        List<Line> lines = new List<Line>();
        for (OrderItem item : [
            SELECT Id, OrderId, Product2Id, Quantity
            FROM OrderItem
            WHERE OrderId IN :orderIds
            WITH SYSTEM_MODE
        ]) {
            lines.add(new Line(item.OrderId, item, warehouseByOrder.get(item.OrderId), item.Quantity));
        }
        errors.putAll(apply(lines));
        return errors;
    }

    /**
     * Resizes the active reservations of order products whose quantity changed, keeping their warehouse.
     * Products without an active reservation are ignored. Returns an error message per order product.
     */
    public static Map<Id, String> adjustItems(List<OrderItem> items) {
        Map<Id, OrderItem> itemsById = new Map<Id, OrderItem>(items);
        List<Line> lines = new List<Line>();
        if (itemsById.isEmpty()) {
            return new Map<Id, String>();
        }
        Set<String> keys = keys(itemsById.keySet());
        for (Inventory_Reservation__c reservation : [
            SELECT Unique_Key__c, Inventory__r.Location__c
            FROM Inventory_Reservation__c
            WHERE Unique_Key__c IN :keys AND Status__c = :ACTIVE
            WITH SYSTEM_MODE
        ]) {
            OrderItem item = itemsById.get((Id) reservation.Unique_Key__c);
            lines.add(new Line(item.Id, item, reservation.Inventory__r.Location__c, item.Quantity));
        }
        return apply(lines);
    }

    /** Releases every active reservation of the given orders. Safe to call more than once. */
    public static void releaseOrders(Set<Id> orderIds) {
        if (orderIds.isEmpty()) {
            return;
        }
        List<Inventory_Reservation__c> reservations = [
            SELECT Id, Inventory__c, Quantity__c
            FROM Inventory_Reservation__c
            WHERE Order__c IN :orderIds AND Status__c = :ACTIVE
            WITH SYSTEM_MODE
            FOR UPDATE
        ];
        if (reservations.isEmpty()) {
            return;
        }

        Set<Id> inventoryIds = new Set<Id>();
        for (Inventory_Reservation__c reservation : reservations) {
            inventoryIds.add(reservation.Inventory__c);
        }
        Map<Id, Inventory__c> inventories = InventoryService.lock(new Set<Id>(), new Set<Id>(), inventoryIds);

        Datetime now = Datetime.now();
        for (Inventory_Reservation__c reservation : reservations) {
            InventoryService.addReserved(inventories.get(reservation.Inventory__c), -InventoryService.nz(reservation.Quantity__c));
            reservation.Status__c = RELEASED;
            reservation.Released_Date__c = now;
        }
        InventoryService.save(inventories, inventoryIds);
        update as system reservations;
    }

    private static Map<Id, String> apply(List<Line> lines) {
        Map<Id, String> errors = new Map<Id, String>();
        if (lines.isEmpty()) {
            return errors;
        }

        Set<Id> productIds = new Set<Id>();
        Set<Id> locationIds = new Set<Id>();
        Set<Id> itemIds = new Set<Id>();
        Map<Id, List<Line>> linesByGroup = new Map<Id, List<Line>>();
        for (Line line : lines) {
            productIds.add(line.item.Product2Id);
            locationIds.add(line.locationId);
            itemIds.add(line.item.Id);
            if (!linesByGroup.containsKey(line.groupId)) {
                linesByGroup.put(line.groupId, new List<Line>());
            }
            linesByGroup.get(line.groupId).add(line);
        }

        Map<Id, Inventory_Reservation__c> existingByItem = lockReservations(itemIds);
        Set<Id> heldInventoryIds = new Set<Id>();
        for (Inventory_Reservation__c reservation : existingByItem.values()) {
            if (reservation.Status__c == ACTIVE) {
                heldInventoryIds.add(reservation.Inventory__c);
            }
        }
        Map<Id, Inventory__c> inventories = InventoryService.lock(productIds, locationIds, heldInventoryIds);
        Map<String, Inventory__c> inventoryByKey = InventoryService.byKey(inventories.values());
        Map<Id, Product2> products = new Map<Id, Product2>([SELECT Id, Name FROM Product2 WHERE Id IN :productIds WITH SYSTEM_MODE]);

        Set<Id> changedInventoryIds = new Set<Id>();
        List<Inventory_Reservation__c> toInsert = new List<Inventory_Reservation__c>();
        List<Inventory_Reservation__c> toUpdate = new List<Inventory_Reservation__c>();

        List<Id> groupIds = new List<Id>(linesByGroup.keySet());
        groupIds.sort();
        for (Id groupId : groupIds) {
            Map<Id, Decimal> deltaByInventory = new Map<Id, Decimal>();
            List<Inventory_Reservation__c> staged = new List<Inventory_Reservation__c>();
            String error = null;

            for (Line line : linesByGroup.get(groupId)) {
                Inventory__c inventory = inventoryByKey.get(InventoryService.key(line.item.Product2Id, line.locationId));
                if (inventory == null) {
                    error = String.format(MISSING_INVENTORY, new List<Object>{ products.get(line.item.Product2Id)?.Name });
                    break;
                }
                Inventory_Reservation__c existing = existingByItem.get(line.item.Id);
                Boolean isActive = existing != null && existing.Status__c == ACTIVE;
                if (isActive) {
                    addDelta(deltaByInventory, existing.Inventory__c, -InventoryService.nz(existing.Quantity__c));
                }
                addDelta(deltaByInventory, inventory.Id, line.quantity);

                if (isActive && existing.Inventory__c == inventory.Id && existing.Quantity__c == line.quantity
                        && existing.Order__c == line.item.OrderId && existing.Order_Product__c == line.item.Id) {
                    continue;
                }
                staged.add(new Inventory_Reservation__c(
                    Id = existing?.Id,
                    Unique_Key__c = String.valueOf(line.item.Id),
                    Status__c = ACTIVE,
                    Quantity__c = line.quantity,
                    Inventory__c = inventory.Id,
                    Order__c = line.item.OrderId,
                    Order_Product__c = line.item.Id,
                    Product__c = line.item.Product2Id,
                    Released_Date__c = null
                ));
            }

            if (error == null) {
                error = checkStock(deltaByInventory, inventories);
            }
            if (error != null) {
                errors.put(groupId, error);
                continue;
            }

            for (Id inventoryId : deltaByInventory.keySet()) {
                Decimal delta = deltaByInventory.get(inventoryId);
                if (delta != 0) {
                    InventoryService.addReserved(inventories.get(inventoryId), delta);
                    changedInventoryIds.add(inventoryId);
                }
            }
            for (Inventory_Reservation__c reservation : staged) {
                if (reservation.Id == null) {
                    toInsert.add(reservation);
                } else {
                    toUpdate.add(reservation);
                }
            }
        }

        InventoryService.save(inventories, changedInventoryIds);
        if (!toInsert.isEmpty()) {
            insert as system toInsert;
        }
        if (!toUpdate.isEmpty()) {
            update as system toUpdate;
        }
        return errors;
    }

    /** Returns an error when any inventory would need more units than it has available. */
    private static String checkStock(Map<Id, Decimal> deltaByInventory, Map<Id, Inventory__c> inventories) {
        List<Id> inventoryIds = new List<Id>(deltaByInventory.keySet());
        inventoryIds.sort();
        for (Id inventoryId : inventoryIds) {
            Decimal needed = deltaByInventory.get(inventoryId);
            Inventory__c inventory = inventories.get(inventoryId);
            Decimal available = InventoryService.available(inventory);
            if (needed > 0 && needed > available) {
                return String.format(INSUFFICIENT_STOCK, new List<Object>{
                    inventory.Product__r?.Name, needed.format(), Math.max(available, 0).format()
                });
            }
        }
        return null;
    }

    private static Map<Id, Inventory_Reservation__c> lockReservations(Set<Id> itemIds) {
        Map<Id, Inventory_Reservation__c> result = new Map<Id, Inventory_Reservation__c>();
        Set<String> itemKeys = keys(itemIds);
        try {
            for (Inventory_Reservation__c reservation : [
                SELECT Id, Unique_Key__c, Status__c, Quantity__c, Inventory__c, Order__c, Order_Product__c
                FROM Inventory_Reservation__c
                WHERE Unique_Key__c IN :itemKeys
                WITH SYSTEM_MODE
                FOR UPDATE
            ]) {
                result.put((Id) reservation.Unique_Key__c, reservation);
            }
        } catch (QueryException e) {
            throw new InventoryService.InventoryException(InventoryService.LOCK_MESSAGE, e);
        }
        return result;
    }

    private static void addDelta(Map<Id, Decimal> deltaByInventory, Id inventoryId, Decimal delta) {
        Decimal current = deltaByInventory.containsKey(inventoryId) ? deltaByInventory.get(inventoryId) : 0;
        deltaByInventory.put(inventoryId, current + delta);
    }

    private static Set<String> keys(Set<Id> ids) {
        Set<String> result = new Set<String>();
        for (Id value : ids) {
            result.add(String.valueOf(value));
        }
        return result;
    }
}
