/**
 * The one trigger for Case. It holds no logic: it hands over to the trigger framework,
 * which runs the handlers listed in Trigger_Setting__mdt (for example Case_SLA).
 */
trigger CaseTrigger on Case (before insert, before update) {
    Triggers.run(Case.SObjectType);
}
