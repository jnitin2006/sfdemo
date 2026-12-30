/**
 * Adjusts inventory reservations and order fulfillment when order products change (CRM-TEST-004).
 * Registered in Trigger_Setting__mdt (record Order_Item_Reservation).
 *
 *  - Quantity increased:  the extra units are reserved after a stock check; a shortfall rejects the change.
 *  - Quantity decreased:  the surplus units are released.
 *  - Quantity Shipped changed, or quantity changed: the order's fulfillment status and readiness shipment
 *    are recalculated.
 *  - Other changes:       nothing happens.
 *
 * Only order products with an active reservation are resized, which in practice means products on
 * Activated orders (the platform blocks adding or removing products there, but allows quantity changes).
 * Product changes are not possible on an order product: the supported process is to move the order back
 * to Draft (which releases its stock), delete the product, add the new one and activate again.
 *
 * Recursion: resizing compares the new quantity with what is already reserved, so running again changes
 * nothing. The order update it makes does not change Order.Status, so the order handler does no work.
 *
 * !Tested-By: OrderFulfillmentHandlerTest
 */
public with sharing class OrderItemReservationHandler implements Triggers.AfterUpdate {

    /** Runs after order products are saved. */
    public void afterUpdate(Triggers.Context context) {
        List<OrderItem> resized = new List<OrderItem>();
        Set<Id> orderIds = new Set<Id>();
        for (SObject record : context.NewList) {
            OrderItem item = (OrderItem) record;
            OrderItem previous = (OrderItem) context.OldMap.get(item.Id);
            Boolean quantityChanged = item.Quantity != previous.Quantity;
            if (quantityChanged) {
                resized.add(item);
            }
            if (quantityChanged || item.Quantity_Shipped__c != previous.Quantity_Shipped__c) {
                orderIds.add(item.OrderId);
            }
        }
        if (orderIds.isEmpty()) {
            return;
        }

        Map<Id, String> errors = InventoryReservationService.adjustItems(resized);
        for (Id itemId : errors.keySet()) {
            OrderItem failed = (OrderItem) context.NewMap.get(itemId);
            failed.addError(errors.get(itemId));
            orderIds.remove(failed.OrderId);
        }
        OrderFulfillmentService.refresh(orderIds);
    }
}
