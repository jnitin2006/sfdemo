/**
 * The one trigger for OrderItem. It holds no logic: the trigger framework runs the handlers
 * listed in Trigger_Setting__mdt (for example Order_Item_Reservation).
 */
trigger OrderItemTrigger on OrderItem (after update) {
    Triggers.run(OrderItem.SObjectType);
}
