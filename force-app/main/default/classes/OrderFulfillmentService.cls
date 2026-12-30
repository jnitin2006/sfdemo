/**
 * Order fulfillment status and shipment readiness (CRM-TEST-004).
 *
 * Fulfillment status, in priority order:
 *  - Cancelled               the order status is Cancelled
 *  - Draft                   the order is not activated
 *  - Shipped                 every product is fully shipped (Quantity Shipped = Quantity)
 *  - Partially Shipped       some units are shipped
 *  - Ready for Fulfillment   every product holds an active reservation for its full quantity
 *  - Reservation Incomplete  otherwise
 *
 * Readiness shipment (one per order, Unique_Key__c = Order Id):
 *  - Ready for Fulfillment   created, or set back to Ready
 *  - Draft / Incomplete      a Ready shipment is put On Hold; history is kept
 *  - Cancelled               a shipment that is not Dispatched is Cancelled
 *  - Dispatched shipments are never changed automatically. No shipment is created for cancelled orders.
 *
 * Order status category: an order holds inventory while its status is in the Activated category
 * (OrderStatus.StatusCode) and is not Cancelled. Cancelled is in the Activated category too.
 *
 * Shipments and orders are automation-managed, so this class reads and writes them in system mode.
 *
 * !Tested-By: OrderFulfillmentHandlerTest
 */
public inherited sharing class OrderFulfillmentService {

    public static final String ORDER_CANCELLED = 'Cancelled';
    public static final String CATEGORY_ACTIVATED = 'Activated';

    public static final String FS_DRAFT = 'Draft';
    public static final String FS_READY = 'Ready for Fulfillment';
    public static final String FS_INCOMPLETE = 'Reservation Incomplete';
    public static final String FS_PARTIAL = 'Partially Shipped';
    public static final String FS_SHIPPED = 'Shipped';
    public static final String FS_CANCELLED = 'Cancelled';

    public static final String SHIPMENT_READY = 'Ready';
    public static final String SHIPMENT_ON_HOLD = 'On Hold';
    public static final String SHIPMENT_DISPATCHED = 'Dispatched';
    public static final String SHIPMENT_CANCELLED = 'Cancelled';

    private static Map<String, String> categoryByStatus;

    /** True when an order with this status should hold inventory reservations. */
    public static Boolean holdsInventory(String status) {
        if (status == null || status == ORDER_CANCELLED) {
            return false;
        }
        return statusCategory(status) == CATEGORY_ACTIVATED;
    }

    private static String statusCategory(String status) {
        if (categoryByStatus == null) {
            categoryByStatus = new Map<String, String>();
            for (OrderStatus value : [SELECT ApiName, StatusCode FROM OrderStatus WITH SYSTEM_MODE]) {
                categoryByStatus.put(value.ApiName, value.StatusCode);
            }
        }
        return categoryByStatus.get(status);
    }

    /** The given orders that have shipped units or a dispatched shipment, so they need a return process. */
    public static Set<Id> ordersWithShippedItems(Set<Id> orderIds) {
        Set<Id> result = new Set<Id>();
        if (orderIds.isEmpty()) {
            return result;
        }
        for (OrderItem item : [
            SELECT OrderId FROM OrderItem
            WHERE OrderId IN :orderIds AND Quantity_Shipped__c > 0
            WITH SYSTEM_MODE
        ]) {
            result.add(item.OrderId);
        }
        for (Shipment__c shipment : [
            SELECT Order__c FROM Shipment__c
            WHERE Order__c IN :orderIds AND Status__c = :SHIPMENT_DISPATCHED
            WITH SYSTEM_MODE
        ]) {
            result.add(shipment.Order__c);
        }
        return result;
    }

    /** Works out the fulfillment status of each order from its (possibly unsaved) status and its saved products. */
    public static Map<Id, String> calculate(Map<Id, String> orderStatusById) {
        Map<Id, String> result = new Map<Id, String>();
        if (orderStatusById.isEmpty()) {
            return result;
        }
        Set<Id> orderIds = orderStatusById.keySet();

        Map<Id, Decimal> reservedByItem = new Map<Id, Decimal>();
        for (Inventory_Reservation__c reservation : [
            SELECT Unique_Key__c, Quantity__c FROM Inventory_Reservation__c
            WHERE Order__c IN :orderIds AND Status__c = :InventoryReservationService.ACTIVE
            WITH SYSTEM_MODE
        ]) {
            reservedByItem.put((Id) reservation.Unique_Key__c, reservation.Quantity__c);
        }

        Map<Id, List<OrderItem>> itemsByOrder = new Map<Id, List<OrderItem>>();
        for (OrderItem item : [
            SELECT Id, OrderId, Quantity, Quantity_Shipped__c FROM OrderItem
            WHERE OrderId IN :orderIds
            WITH SYSTEM_MODE
        ]) {
            if (!itemsByOrder.containsKey(item.OrderId)) {
                itemsByOrder.put(item.OrderId, new List<OrderItem>());
            }
            itemsByOrder.get(item.OrderId).add(item);
        }

        for (Id orderId : orderIds) {
            result.put(orderId, statusFor(orderStatusById.get(orderId), itemsByOrder.get(orderId), reservedByItem));
        }
        return result;
    }

    private static String statusFor(String orderStatus, List<OrderItem> items, Map<Id, Decimal> reservedByItem) {
        if (orderStatus == ORDER_CANCELLED) {
            return FS_CANCELLED;
        }
        if (!holdsInventory(orderStatus)) {
            return FS_DRAFT;
        }
        if (items == null || items.isEmpty()) {
            return FS_INCOMPLETE;
        }
        Boolean anyShipped = false;
        Boolean allShipped = true;
        Boolean allReserved = true;
        for (OrderItem item : items) {
            Decimal shipped = InventoryService.nz(item.Quantity_Shipped__c);
            anyShipped = anyShipped || shipped > 0;
            allShipped = allShipped && shipped >= item.Quantity;
            allReserved = allReserved && reservedByItem.get(item.Id) == item.Quantity;
        }
        if (allShipped) {
            return FS_SHIPPED;
        }
        if (anyShipped) {
            return FS_PARTIAL;
        }
        return allReserved ? FS_READY : FS_INCOMPLETE;
    }

    /** Creates, re-opens, holds or cancels each order's readiness shipment to match its fulfillment status. */
    public static void syncShipments(Map<Id, String> fulfillmentById) {
        if (fulfillmentById.isEmpty()) {
            return;
        }
        Set<String> keys = new Set<String>();
        for (Id orderId : fulfillmentById.keySet()) {
            keys.add(String.valueOf(orderId));
        }
        Map<Id, Shipment__c> existingByOrder = new Map<Id, Shipment__c>();
        for (Shipment__c shipment : [
            SELECT Id, Unique_Key__c, Status__c FROM Shipment__c
            WHERE Unique_Key__c IN :keys
            WITH SYSTEM_MODE
            FOR UPDATE
        ]) {
            existingByOrder.put((Id) shipment.Unique_Key__c, shipment);
        }

        List<Shipment__c> toInsert = new List<Shipment__c>();
        List<Shipment__c> toUpdate = new List<Shipment__c>();
        for (Id orderId : fulfillmentById.keySet()) {
            String target = shipmentStatusFor(fulfillmentById.get(orderId));
            Shipment__c existing = existingByOrder.get(orderId);
            if (existing == null) {
                if (target == SHIPMENT_READY) {
                    toInsert.add(new Shipment__c(Order__c = orderId, Unique_Key__c = String.valueOf(orderId), Status__c = SHIPMENT_READY));
                }
            } else if (target != null && existing.Status__c != SHIPMENT_DISPATCHED && existing.Status__c != target
                    && !(target == SHIPMENT_ON_HOLD && existing.Status__c == SHIPMENT_CANCELLED)) {
                toUpdate.add(new Shipment__c(Id = existing.Id, Status__c = target));
            }
        }
        if (!toInsert.isEmpty()) {
            insert as system toInsert;
        }
        if (!toUpdate.isEmpty()) {
            update as system toUpdate;
        }
    }

    private static String shipmentStatusFor(String fulfillmentStatus) {
        if (fulfillmentStatus == FS_READY) {
            return SHIPMENT_READY;
        }
        if (fulfillmentStatus == FS_CANCELLED) {
            return SHIPMENT_CANCELLED;
        }
        if (fulfillmentStatus == FS_DRAFT || fulfillmentStatus == FS_INCOMPLETE) {
            return SHIPMENT_ON_HOLD;
        }
        return null;
    }

    /** Recalculates and saves the fulfillment status (and readiness shipment) of saved orders. */
    public static void refresh(Set<Id> orderIds) {
        if (orderIds.isEmpty()) {
            return;
        }
        Map<Id, Order> orders = new Map<Id, Order>([
            SELECT Id, Status, Fulfillment_Status__c FROM Order WHERE Id IN :orderIds WITH SYSTEM_MODE
        ]);
        Map<Id, String> statusById = new Map<Id, String>();
        for (Order record : orders.values()) {
            statusById.put(record.Id, record.Status);
        }
        Map<Id, String> fulfillment = calculate(statusById);

        List<Order> toUpdate = new List<Order>();
        for (Order record : orders.values()) {
            String status = fulfillment.get(record.Id);
            if (record.Fulfillment_Status__c != status) {
                toUpdate.add(new Order(Id = record.Id, Fulfillment_Status__c = status));
            }
        }
        if (!toUpdate.isEmpty()) {
            update as system toUpdate;
        }
        syncShipments(fulfillment);
    }
}
