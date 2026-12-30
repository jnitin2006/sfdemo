/**
 * Keeps inventory reservations, fulfillment status and the readiness shipment in step with the order
 * status (CRM-TEST-004). Registered in Trigger_Setting__mdt (record Order_Fulfillment).
 *
 *  - Created:                       Fulfillment Status starts as Draft (or Cancelled).
 *  - Starts holding inventory:      (Draft to Activated, or Cancelled to Activated) every product is reserved.
 *                                   If any product lacks inventory or stock, the order gets an error and
 *                                   nothing is reserved for it. Other orders in the same save carry on.
 *  - Stops holding inventory:       (Activated to Cancelled, or back to Draft) every active reservation is
 *                                   released once. Rejected when units were shipped or a shipment was
 *                                   dispatched, because that needs a return process.
 *  - Status unchanged:              nothing happens, so unrelated edits cost nothing.
 *  - Restored (undelete):           restored orders that hold inventory are re-validated and reserved again;
 *                                   the restore is rejected if stock is short. (The platform only lets Draft
 *                                   orders be deleted, so this is a safety net.)
 *
 * Recursion: the handler acts only on real status transitions and every service call is idempotent
 * (reservations are compared with what is already reserved), so a repeated trigger run changes nothing.
 * No transaction-wide flag is needed.
 *
 * !Tested-By: OrderFulfillmentHandlerTest
 */
public with sharing class OrderFulfillmentHandler implements Triggers.BeforeInsert, Triggers.BeforeUpdate, Triggers.AfterUndelete {

    @TestVisible
    private static final String CANNOT_CANCEL = 'This order has shipped items, so it can\'t be cancelled. Use the return process instead.';
    @TestVisible
    private static final String CANNOT_REVERT = 'This order has shipped items, so it can\'t be moved back to Draft.';

    /** Runs before new orders are saved. */
    public void beforeInsert(Triggers.Context context) {
        for (SObject record : context.NewList) {
            Order newOrder = (Order) record;
            newOrder.Fulfillment_Status__c = newOrder.Status == OrderFulfillmentService.ORDER_CANCELLED
                ? OrderFulfillmentService.FS_CANCELLED
                : OrderFulfillmentService.FS_DRAFT;
        }
    }

    /** Runs before changed orders are saved. Only status changes matter. */
    public void beforeUpdate(Triggers.Context context) {
        Map<Id, Order> changed = new Map<Id, Order>();
        List<Order> toReserve = new List<Order>();
        Set<Id> toRelease = new Set<Id>();

        for (SObject record : context.NewList) {
            Order newOrder = (Order) record;
            Order oldOrder = (Order) context.OldMap.get(newOrder.Id);
            if (newOrder.Status == oldOrder.Status) {
                continue;
            }
            changed.put(newOrder.Id, newOrder);
            Boolean held = OrderFulfillmentService.holdsInventory(oldOrder.Status);
            Boolean holds = OrderFulfillmentService.holdsInventory(newOrder.Status);
            if (holds && !held) {
                toReserve.add(newOrder);
            } else if (held && !holds) {
                toRelease.add(newOrder.Id);
            }
        }
        if (changed.isEmpty()) {
            return;
        }

        for (Id orderId : OrderFulfillmentService.ordersWithShippedItems(toRelease)) {
            Order blocked = changed.remove(orderId);
            toRelease.remove(orderId);
            blocked.addError(blocked.Status == OrderFulfillmentService.ORDER_CANCELLED ? CANNOT_CANCEL : CANNOT_REVERT);
        }

        Map<Id, String> errors = InventoryReservationService.reserveOrders(toReserve);
        for (Id orderId : errors.keySet()) {
            changed.remove(orderId).addError(errors.get(orderId));
        }
        InventoryReservationService.releaseOrders(toRelease);

        Map<Id, String> statusById = new Map<Id, String>();
        for (Order record : changed.values()) {
            statusById.put(record.Id, record.Status);
        }
        Map<Id, String> fulfillment = OrderFulfillmentService.calculate(statusById);
        for (Order record : changed.values()) {
            record.Fulfillment_Status__c = fulfillment.get(record.Id);
        }
        OrderFulfillmentService.syncShipments(fulfillment);
    }

    /** Runs after orders are restored from the Recycle Bin. */
    public void afterUndelete(Triggers.Context context) {
        reserveRestored((List<Order>) context.NewList);
    }

    /**
     * Revalidates and reserves restored orders that hold inventory; rejects them on a shortfall.
     * The platform restores orders as Draft today, so this mainly guards future status behaviour.
     */
    @TestVisible
    private static void reserveRestored(List<Order> restoredOrders) {
        List<Order> toReserve = new List<Order>();
        for (Order restored : restoredOrders) {
            if (OrderFulfillmentService.holdsInventory(restored.Status)) {
                toReserve.add(restored);
            }
        }
        if (toReserve.isEmpty()) {
            return;
        }
        Map<Id, String> errors = InventoryReservationService.reserveOrders(toReserve);
        Set<Id> reserved = new Set<Id>();
        for (Order restored : toReserve) {
            if (errors.containsKey(restored.Id)) {
                restored.addError(errors.get(restored.Id));
            } else {
                reserved.add(restored.Id);
            }
        }
        OrderFulfillmentService.refresh(reserved);
    }
}
