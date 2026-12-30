/**
 * Tests order activation, quantity changes, product replacement, restore, cancellation, shipping status
 * and overlapping reservations (CRM-TEST-004, AC-01 to AC-13, AC-16 to AC-20).
 */
@IsTest
private class OrderFulfillmentHandlerTest {

    @TestSetup
    static void setup() {
        OrderFulfillmentTestData.account();
        Schema.Location warehouse = OrderFulfillmentTestData.warehouse('Main Warehouse');
        List<PricebookEntry> entries = OrderFulfillmentTestData.products(4, 'Product');
        insert as system new List<Inventory__c>{
            OrderFulfillmentTestData.inventory(entries[0].Product2Id, warehouse.Id, 100, 30),
            OrderFulfillmentTestData.inventory(entries[1].Product2Id, warehouse.Id, 50, 0),
            OrderFulfillmentTestData.inventory(entries[3].Product2Id, warehouse.Id, 100, 0)
        };
        // Product 2 deliberately has no inventory record.
    }

    private static Id accountId() {
        return [SELECT Id FROM Account WITH SYSTEM_MODE LIMIT 1].Id;
    }

    private static Id warehouseId() {
        return [SELECT Id FROM Location WHERE Name = 'Main Warehouse' WITH SYSTEM_MODE LIMIT 1].Id;
    }

    private static PricebookEntry entry(Integer index) {
        String name = 'Product ' + index;
        return [SELECT Id, Product2Id, UnitPrice FROM PricebookEntry WHERE Product2.Name = :name WITH SYSTEM_MODE LIMIT 1];
    }

    private static Inventory__c inventoryOf(Integer index) {
        String name = 'Product ' + index;
        return [
            SELECT Id, Total_Quantity__c, Reserved_Quantity__c, Available_Quantity__c
            FROM Inventory__c WHERE Product__r.Name = :name WITH SYSTEM_MODE LIMIT 1
        ];
    }

    private static Order orderOf(Integer productIndex, Decimal quantity) {
        return OrderFulfillmentTestData.orderWith(accountId(), warehouseId(), new List<PricebookEntry>{ entry(productIndex) }, new List<Decimal>{ quantity });
    }

    private static String failureOf(Id orderId, String status) {
        try {
            OrderFulfillmentTestData.setStatus(orderId, status);
        } catch (DmlException e) {
            return e.getMessage();
        }
        return null;
    }

    @IsTest
    static void activate_withStock_reservesAndMarksReady() {
        Order record = orderOf(0, 50);

        Test.startTest();
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        Test.stopTest();

        Inventory__c inventory = inventoryOf(0);
        Assert.areEqual(80, inventory.Reserved_Quantity__c, 'Reserved stock should grow by 50');
        Assert.areEqual(20, inventory.Available_Quantity__c, 'Available stock should drop to 20');
        List<Inventory_Reservation__c> reservations = OrderFulfillmentTestData.reservations(record.Id);
        Assert.areEqual(1, reservations.size(), 'One reservation per order product');
        Assert.areEqual(50, reservations[0].Quantity__c, 'Reservation should hold 50 units');
        Assert.areEqual(InventoryReservationService.ACTIVE, reservations[0].Status__c, 'Reservation should be active');
        Assert.areEqual(OrderFulfillmentService.FS_READY, OrderFulfillmentTestData.reload(record.Id).Fulfillment_Status__c, 'Order should be ready');
        List<Shipment__c> shipments = OrderFulfillmentTestData.shipments(record.Id);
        Assert.areEqual(1, shipments.size(), 'One readiness shipment');
        Assert.areEqual(OrderFulfillmentService.SHIPMENT_READY, shipments[0].Status__c, 'Shipment should be ready');
    }

    @IsTest
    static void activate_withShortStock_rejectedWithoutPartialReservation() {
        Order record = OrderFulfillmentTestData.orderWith(accountId(), warehouseId(),
            new List<PricebookEntry>{ entry(0), entry(1) }, new List<Decimal>{ 50, 80 });

        Test.startTest();
        String error = failureOf(record.Id, 'Activated');
        Test.stopTest();

        Assert.isNotNull(error, 'Activation should fail');
        Assert.isTrue(error.contains('Not enough stock of Product 1'), 'Error should name the short product: ' + error);
        Assert.areEqual(30, inventoryOf(0).Reserved_Quantity__c, 'Stock of the other product must not be reserved');
        Assert.areEqual(0, inventoryOf(1).Reserved_Quantity__c, 'Short product must not be reserved');
        Assert.isTrue(OrderFulfillmentTestData.reservations(record.Id).isEmpty(), 'No reservations on failure');
        Order reloaded = OrderFulfillmentTestData.reload(record.Id);
        Assert.areEqual('Draft', reloaded.Status, 'Order should stay Draft');
        Assert.areEqual(OrderFulfillmentService.FS_DRAFT, reloaded.Fulfillment_Status__c, 'Fulfillment keeps the committed value');
    }

    @IsTest
    static void activate_withMoreThanAvailable_rejected() {
        Order record = orderOf(0, 80);

        Test.startTest();
        String error = failureOf(record.Id, 'Activated');
        Test.stopTest();

        Assert.isTrue(error.contains('80 more needed but only 70 available'), 'Error should give the numbers: ' + error);
        Assert.areEqual(30, inventoryOf(0).Reserved_Quantity__c, 'Nothing reserved');
    }

    @IsTest
    static void activate_withoutInventoryRecord_rejectedWithMeaningfulError() {
        Order record = orderOf(2, 1);

        Test.startTest();
        String error = failureOf(record.Id, 'Activated');
        Test.stopTest();

        Assert.isTrue(error.contains('There is no inventory record for Product 2'), 'Missing inventory should be explained: ' + error);
        Assert.isTrue(OrderFulfillmentTestData.reservations(record.Id).isEmpty(), 'No partial reservations');
    }

    @IsTest
    static void activate_withoutWarehouse_rejected() {
        Order record = orderOf(0, 1);
        update as system new Order(Id = record.Id, Warehouse__c = null);

        Test.startTest();
        String error = failureOf(record.Id, 'Activated');
        Test.stopTest();

        Assert.isTrue(error.contains(InventoryReservationService.MISSING_WAREHOUSE), 'Missing warehouse should be explained: ' + error);
    }

    @IsTest
    static void quantity_increased_reservesExtraUnits() {
        Order record = orderOf(0, 10);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        OrderItem item = OrderFulfillmentTestData.items(record.Id)[0];

        Test.startTest();
        update as system new OrderItem(Id = item.Id, Quantity = 15);
        Test.stopTest();

        Assert.areEqual(45, inventoryOf(0).Reserved_Quantity__c, '5 more units should be reserved');
        List<Inventory_Reservation__c> reservations = OrderFulfillmentTestData.reservations(record.Id);
        Assert.areEqual(1, reservations.size(), 'Reservation is updated, not duplicated');
        Assert.areEqual(15, reservations[0].Quantity__c, 'Reservation should hold 15 units');
        Assert.areEqual(OrderFulfillmentService.FS_READY, OrderFulfillmentTestData.reload(record.Id).Fulfillment_Status__c, 'Still ready');
    }

    @IsTest
    static void quantity_increasedBeyondStock_rejected() {
        Order record = orderOf(0, 10);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        OrderItem item = OrderFulfillmentTestData.items(record.Id)[0];

        Test.startTest();
        DmlException failure;
        try {
            update as system new OrderItem(Id = item.Id, Quantity = 100);
        } catch (DmlException e) {
            failure = e;
        }
        Test.stopTest();

        Assert.isNotNull(failure, 'Increase beyond stock should fail');
        Assert.isTrue(failure.getMessage().contains('Not enough stock'), failure.getMessage());
        Assert.areEqual(40, inventoryOf(0).Reserved_Quantity__c, 'Reserved stock unchanged');
        Assert.areEqual(10, OrderFulfillmentTestData.reservations(record.Id)[0].Quantity__c, 'Reservation unchanged');
    }

    @IsTest
    static void quantity_decreased_releasesSurplus() {
        Order record = orderOf(0, 15);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        OrderItem item = OrderFulfillmentTestData.items(record.Id)[0];

        Test.startTest();
        update as system new OrderItem(Id = item.Id, Quantity = 8);
        Test.stopTest();

        Assert.areEqual(38, inventoryOf(0).Reserved_Quantity__c, '7 units should be released');
        Assert.areEqual(8, OrderFulfillmentTestData.reservations(record.Id)[0].Quantity__c, 'Reservation should hold 8 units');
    }

    @IsTest
    static void productChange_viaDraftDeleteAndReAdd_movesReservation() {
        Order record = orderOf(0, 10);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');

        Test.startTest();
        OrderFulfillmentTestData.setStatus(record.Id, 'Draft');
        Assert.areEqual(30, inventoryOf(0).Reserved_Quantity__c, 'Back to Draft releases the old product');
        Assert.areEqual(OrderFulfillmentService.SHIPMENT_ON_HOLD, OrderFulfillmentTestData.shipments(record.Id)[0].Status__c, 'Readiness is removed');
        delete as system OrderFulfillmentTestData.items(record.Id);
        insert as system OrderFulfillmentTestData.item(record.Id, entry(1), 5);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        Test.stopTest();

        Assert.areEqual(30, inventoryOf(0).Reserved_Quantity__c, 'Old product stays released');
        Assert.areEqual(5, inventoryOf(1).Reserved_Quantity__c, 'New product is reserved');
        List<Inventory_Reservation__c> reservations = OrderFulfillmentTestData.reservations(record.Id);
        Assert.areEqual(2, reservations.size(), 'Old reservation kept as history plus the new one');
        Assert.areEqual(InventoryReservationService.RELEASED, reservations[0].Status__c, 'Old reservation is released');
        Assert.isNull(reservations[0].Order_Product__c, 'Deleted order product is unlinked');
        Assert.areEqual(InventoryReservationService.ACTIVE, reservations[1].Status__c, 'New reservation is active');
        Assert.areEqual(1, OrderFulfillmentTestData.shipments(record.Id).size(), 'Readiness shipment is reused, not duplicated');
        Assert.areEqual(OrderFulfillmentService.SHIPMENT_READY, OrderFulfillmentTestData.shipments(record.Id)[0].Status__c, 'Ready again');
    }

    @IsTest
    static void restoredOrder_reactivatesSameReservation() {
        Order record = orderOf(0, 10);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        OrderFulfillmentTestData.setStatus(record.Id, 'Draft');

        Test.startTest();
        delete as system new Order(Id = record.Id);
        undelete as system new Order(Id = record.Id);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        Test.stopTest();

        Assert.areEqual(1, OrderFulfillmentTestData.items(record.Id).size(), 'Order products are restored with the order');
        List<Inventory_Reservation__c> reservations = OrderFulfillmentTestData.reservations(record.Id);
        Assert.areEqual(1, reservations.size(), 'The reservation is reactivated, not duplicated');
        Assert.areEqual(InventoryReservationService.ACTIVE, reservations[0].Status__c, 'Reservation is active again');
        Assert.isNull(reservations[0].Released_Date__c, 'Release date is cleared');
        Assert.areEqual(40, inventoryOf(0).Reserved_Quantity__c, 'Stock is reserved once');
    }

    @IsTest
    static void restoredActiveOrders_reserveOnceOrRejectShortfall() {
        Order heldOrder = orderOf(0, 10);
        OrderFulfillmentTestData.setStatus(heldOrder.Id, 'Activated');
        Order shortOrder = orderOf(1, 60);
        List<Order> restored = [SELECT Id, Status, Warehouse__c FROM Order WHERE Id IN (:heldOrder.Id, :shortOrder.Id) WITH SYSTEM_MODE];
        for (Order record : restored) {
            record.Status = 'Activated';
        }

        Test.startTest();
        OrderFulfillmentHandler.reserveRestored(restored);
        Test.stopTest();

        Map<Id, Order> byId = new Map<Id, Order>(restored);
        Assert.isFalse(byId.get(heldOrder.Id).hasErrors(), 'Order with stock is accepted');
        Assert.isTrue(byId.get(shortOrder.Id).hasErrors(), 'Order with a shortfall is rejected');
        Assert.areEqual(40, inventoryOf(0).Reserved_Quantity__c, 'Existing reservation is not duplicated');
        Assert.areEqual(0, inventoryOf(1).Reserved_Quantity__c, 'Nothing is reserved for the rejected order');
        Assert.areEqual(OrderFulfillmentService.FS_READY, OrderFulfillmentTestData.reload(heldOrder.Id).Fulfillment_Status__c, 'Restored order stays ready');
    }

    @IsTest
    static void cancel_unshippedOrder_releasesOnceAndCancelsShipment() {
        Order record = orderOf(0, 10);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');

        Test.startTest();
        OrderFulfillmentTestData.setStatus(record.Id, 'Cancelled');
        update as system new Order(Id = record.Id, Description = 'Updated after cancelling');
        Test.stopTest();

        Assert.areEqual(30, inventoryOf(0).Reserved_Quantity__c, 'Stock is released exactly once');
        Assert.areEqual(InventoryReservationService.RELEASED, OrderFulfillmentTestData.reservations(record.Id)[0].Status__c, 'Reservation released');
        Assert.areEqual(OrderFulfillmentService.FS_CANCELLED, OrderFulfillmentTestData.reload(record.Id).Fulfillment_Status__c, 'Order fulfillment cancelled');
        Assert.areEqual(OrderFulfillmentService.SHIPMENT_CANCELLED, OrderFulfillmentTestData.shipments(record.Id)[0].Status__c, 'Shipment cancelled');
    }

    @IsTest
    static void cancel_draftOrder_createsNoShipment() {
        Order record = orderOf(0, 10);

        Test.startTest();
        OrderFulfillmentTestData.setStatus(record.Id, 'Cancelled');
        Test.stopTest();

        Assert.areEqual(OrderFulfillmentService.FS_CANCELLED, OrderFulfillmentTestData.reload(record.Id).Fulfillment_Status__c, 'Cancelled');
        Assert.isTrue(OrderFulfillmentTestData.shipments(record.Id).isEmpty(), 'No shipment for a cancelled order');
        Assert.isTrue(OrderFulfillmentTestData.reservations(record.Id).isEmpty(), 'Nothing reserved');
    }

    @IsTest
    static void cancelOrRevert_withShippedItems_rejected() {
        Order record = orderOf(0, 10);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        update as system new OrderItem(Id = OrderFulfillmentTestData.items(record.Id)[0].Id, Quantity_Shipped__c = 2);

        Test.startTest();
        String cancelError = failureOf(record.Id, 'Cancelled');
        String revertError = failureOf(record.Id, 'Draft');
        Test.stopTest();

        Assert.isTrue(cancelError.contains(OrderFulfillmentHandler.CANNOT_CANCEL), cancelError);
        Assert.isTrue(revertError.contains(OrderFulfillmentHandler.CANNOT_REVERT), revertError);
        Assert.areEqual(40, inventoryOf(0).Reserved_Quantity__c, 'Nothing released');
    }

    @IsTest
    static void cancel_withDispatchedShipment_rejected() {
        Order record = orderOf(0, 10);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        Shipment__c shipment = OrderFulfillmentTestData.shipments(record.Id)[0];
        update as system new Shipment__c(Id = shipment.Id, Status__c = OrderFulfillmentService.SHIPMENT_DISPATCHED);

        Test.startTest();
        String error = failureOf(record.Id, 'Cancelled');
        Test.stopTest();

        Assert.isTrue(error.contains(OrderFulfillmentHandler.CANNOT_CANCEL), error);
    }

    @IsTest
    static void shippedQuantities_drivePartiallyShippedThenShipped() {
        Order record = OrderFulfillmentTestData.orderWith(accountId(), warehouseId(),
            new List<PricebookEntry>{ entry(0), entry(1) }, new List<Decimal>{ 4, 6 });
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        List<OrderItem> items = OrderFulfillmentTestData.items(record.Id);

        Test.startTest();
        update as system new OrderItem(Id = items[0].Id, Quantity_Shipped__c = items[0].Quantity);
        String partial = OrderFulfillmentTestData.reload(record.Id).Fulfillment_Status__c;
        update as system new OrderItem(Id = items[1].Id, Quantity_Shipped__c = items[1].Quantity);
        Test.stopTest();

        Assert.areEqual(OrderFulfillmentService.FS_PARTIAL, partial, 'Some items shipped');
        Assert.areEqual(OrderFulfillmentService.FS_SHIPPED, OrderFulfillmentTestData.reload(record.Id).Fulfillment_Status__c, 'All items shipped');
    }

    @IsTest
    static void unrelatedChanges_doNoExtraProcessing() {
        Order record = orderOf(0, 10);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        OrderItem item = OrderFulfillmentTestData.items(record.Id)[0];

        Test.startTest();
        Integer dmlBefore = Limits.getDmlStatements();
        update as system new Order(Id = record.Id, Description = 'Unrelated change');
        update as system new OrderItem(Id = item.Id, Description = 'Unrelated change');
        Integer dmlUsed = Limits.getDmlStatements() - dmlBefore;
        Test.stopTest();

        Assert.areEqual(2, dmlUsed, 'Only the two updates themselves should run DML');
        Assert.areEqual(40, inventoryOf(0).Reserved_Quantity__c, 'Reserved stock unchanged');
        Assert.areEqual(1, OrderFulfillmentTestData.reservations(record.Id).size(), 'No new reservations');
    }

    @IsTest
    static void overlappingRequests_neverOversell() {
        Order first = orderOf(3, 70);
        Order second = orderOf(3, 60);

        Test.startTest();
        List<Database.SaveResult> results = Database.update(new List<Order>{
            new Order(Id = first.Id, Status = 'Activated'),
            new Order(Id = second.Id, Status = 'Activated')
        }, false, AccessLevel.SYSTEM_MODE);
        Test.stopTest();

        Integer succeeded = (results[0].isSuccess() ? 1 : 0) + (results[1].isSuccess() ? 1 : 0);
        Assert.areEqual(1, succeeded, 'Only the request that fits the stock can succeed');
        Database.SaveResult failed = results[0].isSuccess() ? results[1] : results[0];
        Assert.isTrue(failed.getErrors()[0].getMessage().contains('Not enough stock'), failed.getErrors()[0].getMessage());
        Inventory__c inventory = inventoryOf(3);
        Assert.isTrue(inventory.Reserved_Quantity__c <= inventory.Total_Quantity__c, 'No overselling');
        Assert.areEqual(results[0].isSuccess() ? 70 : 60, inventory.Reserved_Quantity__c, 'Only the successful order is reserved');
    }

    @IsTest
    static void repeatedReservation_doesNotDuplicate() {
        Order record = orderOf(0, 10);
        OrderFulfillmentTestData.setStatus(record.Id, 'Activated');
        Order activated = [SELECT Id, Warehouse__c FROM Order WHERE Id = :record.Id WITH SYSTEM_MODE];

        Test.startTest();
        Map<Id, String> errors = InventoryReservationService.reserveOrders(new List<Order>{ activated });
        InventoryReservationService.reserveOrders(new List<Order>{ activated });
        Test.stopTest();

        Assert.isTrue(errors.isEmpty(), 'Retry should succeed');
        Assert.areEqual(1, OrderFulfillmentTestData.reservations(record.Id).size(), 'No duplicate reservations');
        Assert.areEqual(40, inventoryOf(0).Reserved_Quantity__c, 'Stock reserved once');
    }

    @IsTest
    static void reservationFailure_isolatedPerOrder() {
        Order good = orderOf(0, 10);
        Order bad = orderOf(2, 1);

        Test.startTest();
        List<Database.SaveResult> results = Database.update(new List<Order>{
            new Order(Id = good.Id, Status = 'Activated'),
            new Order(Id = bad.Id, Status = 'Activated')
        }, false, AccessLevel.SYSTEM_MODE);
        Test.stopTest();

        Assert.isTrue(results[0].isSuccess(), 'Order with stock is activated');
        Assert.isFalse(results[1].isSuccess(), 'Order without inventory is rejected');
        Assert.areEqual(40, inventoryOf(0).Reserved_Quantity__c, 'Only the good order reserved stock');
        Assert.isTrue(OrderFulfillmentTestData.reservations(bad.Id).isEmpty(), 'Rejected order has no reservations');
    }
}
