/**
 * Tests bulk reservation processing, shared inventory aggregation and the inventory guards
 * (CRM-TEST-004, AC-14, AC-15 and the no-negative-inventory rule).
 */
@IsTest
private class InventoryReservationServiceTest {

    private static final Integer PRODUCT_COUNT = 4;
    private static final Integer ITEM_COUNT = 200;

    @TestSetup
    static void setup() {
        Account account = OrderFulfillmentTestData.account();
        Schema.Location warehouse = OrderFulfillmentTestData.warehouse('Bulk Warehouse');
        List<PricebookEntry> entries = OrderFulfillmentTestData.products(PRODUCT_COUNT, 'Bulk');
        List<Inventory__c> inventories = new List<Inventory__c>();
        for (PricebookEntry entry : entries) {
            inventories.add(OrderFulfillmentTestData.inventory(entry.Product2Id, warehouse.Id, 1000, 0));
        }
        insert as system inventories;

        Order record = OrderFulfillmentTestData.draftOrder(account.Id, warehouse.Id);
        insert as system record;
        List<OrderItem> items = new List<OrderItem>();
        for (Integer i = 0; i < ITEM_COUNT; i++) {
            items.add(OrderFulfillmentTestData.item(record.Id, entries[Math.mod(i, PRODUCT_COUNT)], 2));
        }
        insert as system items;
    }

    private static Id orderId() {
        return [SELECT Id FROM Order WITH SYSTEM_MODE LIMIT 1].Id;
    }

    private static List<Inventory__c> inventories() {
        return [SELECT Id, Reserved_Quantity__c, Available_Quantity__c FROM Inventory__c WITH SYSTEM_MODE];
    }

    @IsTest
    static void bulk_activate200Items_aggregatesSharedInventory() {
        Id orderId = orderId();

        Test.startTest();
        OrderFulfillmentTestData.setStatus(orderId, 'Activated');
        Test.stopTest();

        Assert.areEqual(ITEM_COUNT, OrderFulfillmentTestData.reservations(orderId).size(), 'One reservation per order product');
        for (Inventory__c inventory : inventories()) {
            Assert.areEqual(100, inventory.Reserved_Quantity__c, '50 order products x 2 units per inventory');
        }
        Assert.areEqual(OrderFulfillmentService.FS_READY, OrderFulfillmentTestData.reload(orderId).Fulfillment_Status__c, 'Ready');
    }

    @IsTest
    static void bulk_update200Quantities_resizesReservations() {
        Id orderId = orderId();
        OrderFulfillmentTestData.setStatus(orderId, 'Activated');
        List<OrderItem> items = OrderFulfillmentTestData.items(orderId);
        for (OrderItem item : items) {
            item.Quantity = 3;
        }

        Test.startTest();
        update as system items;
        Test.stopTest();

        for (Inventory__c inventory : inventories()) {
            Assert.areEqual(150, inventory.Reserved_Quantity__c, '50 order products x 3 units per inventory');
        }
        Assert.areEqual(ITEM_COUNT, OrderFulfillmentTestData.reservations(orderId).size(), 'No duplicate reservations');
    }

    @IsTest
    static void bulk_revertDeleteRestoreAndReactivate200Items() {
        Id orderId = orderId();
        OrderFulfillmentTestData.setStatus(orderId, 'Activated');

        Test.startTest();
        OrderFulfillmentTestData.setStatus(orderId, 'Draft');
        for (Inventory__c inventory : inventories()) {
            Assert.areEqual(0, inventory.Reserved_Quantity__c, 'Back to Draft releases all stock');
        }
        delete as system new Order(Id = orderId);
        undelete as system new Order(Id = orderId);
        OrderFulfillmentTestData.setStatus(orderId, 'Activated');
        Test.stopTest();

        Assert.areEqual(ITEM_COUNT, OrderFulfillmentTestData.items(orderId).size(), 'All 200 order products restored');
        List<Inventory_Reservation__c> reservations = OrderFulfillmentTestData.reservations(orderId);
        Assert.areEqual(ITEM_COUNT, reservations.size(), 'Reservations reactivated, not duplicated');
        for (Inventory__c inventory : inventories()) {
            Assert.areEqual(100, inventory.Reserved_Quantity__c, 'Stock reserved again once');
        }
    }

    @IsTest
    static void bulk_delete200DraftItems_leavesStockUntouched() {
        Id orderId = orderId();

        Test.startTest();
        delete as system OrderFulfillmentTestData.items(orderId);
        Test.stopTest();

        for (Inventory__c inventory : inventories()) {
            Assert.areEqual(0, inventory.Reserved_Quantity__c, 'Draft products hold no stock');
        }
    }

    @IsTest
    static void inventoryKey_allowsOneRecordPerProductAndWarehouse() {
        Inventory__c existing = [SELECT Product__c, Location__c, Unique_Key__c FROM Inventory__c WITH SYSTEM_MODE LIMIT 1];
        Assert.areEqual(InventoryService.key(existing.Product__c, existing.Location__c), existing.Unique_Key__c, 'Key is set');

        Test.startTest();
        Database.SaveResult result = Database.insert(
            OrderFulfillmentTestData.inventory(existing.Product__c, existing.Location__c, 5, 0), false, AccessLevel.SYSTEM_MODE
        );
        Test.stopTest();

        Assert.isFalse(result.isSuccess(), 'A second inventory record for the same product and warehouse is rejected');
    }

    @IsTest
    static void inventoryValidation_blocksNegativeAndOverReservedStock() {
        Inventory__c existing = [SELECT Id FROM Inventory__c WITH SYSTEM_MODE LIMIT 1];

        Test.startTest();
        Database.SaveResult negative = Database.update(new Inventory__c(Id = existing.Id, Total_Quantity__c = -1), false, AccessLevel.SYSTEM_MODE);
        Database.SaveResult overReserved = Database.update(new Inventory__c(Id = existing.Id, Reserved_Quantity__c = 5000), false, AccessLevel.SYSTEM_MODE);
        Test.stopTest();

        Assert.isFalse(negative.isSuccess(), 'Negative stock is rejected');
        Assert.isFalse(overReserved.isSuccess(), 'Reserving more than the total is rejected');
    }

    @IsTest
    static void addReserved_neverGoesBelowZero() {
        Inventory__c inventory = new Inventory__c(Total_Quantity__c = 10, Reserved_Quantity__c = 2);

        InventoryService.addReserved(inventory, -5);

        Assert.areEqual(0, inventory.Reserved_Quantity__c, 'Reserved quantity is floored at zero');
        Assert.areEqual(10, InventoryService.available(inventory), 'All stock available');
        Assert.isNull(InventoryService.key(null, null), 'No key without product and warehouse');
    }
}
