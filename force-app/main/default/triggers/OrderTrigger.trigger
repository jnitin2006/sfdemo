/**
 * The one trigger for Order. It holds no logic: the trigger framework runs the handlers
 * listed in Trigger_Setting__mdt (for example Order_Fulfillment).
 */
trigger OrderTrigger on Order (before insert, before update, after undelete) {
    Triggers.run(Order.SObjectType);
}
