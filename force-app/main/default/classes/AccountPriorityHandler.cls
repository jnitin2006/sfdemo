/**
 * Sets Account.Account_Priority__c from Annual Revenue (CRM-TEST001).
 *
 *   Annual Revenue >= 10,000,000  -> High
 *   Annual Revenue >=  1,000,000  -> Medium
 *   any other value (incl. < 0)   -> Low
 *   blank                         -> blank
 *
 * Runs before save, so it changes the records in memory with no SOQL or DML. On update it only
 * recalculates records whose Annual Revenue changed; edits to other fields are left alone.
 * Existing Accounts are not back-filled: they get a priority the next time their revenue changes.
 *
 * It is registered as a normal handler in Trigger_Setting__mdt (record Account_Priority).
 *
 * !Tested-By: AccountPriorityHandlerTest
 */
public with sharing class AccountPriorityHandler implements Triggers.BeforeInsert, Triggers.BeforeUpdate {

    @TestVisible private static final String PRIORITY_HIGH = 'High';
    @TestVisible private static final String PRIORITY_MEDIUM = 'Medium';
    @TestVisible private static final String PRIORITY_LOW = 'Low';
    @TestVisible private static final Decimal HIGH_THRESHOLD = 10000000;
    @TestVisible private static final Decimal MEDIUM_THRESHOLD = 1000000;

    /** Runs before new Accounts are saved: every Account gets a priority. */
    public void beforeInsert(Triggers.Context context) {
        for (SObject record : context.NewList) {
            Account account = (Account) record;
            account.Account_Priority__c = priorityFor(account.AnnualRevenue);
        }
    }

    /** Runs before changed Accounts are saved: only Accounts whose Annual Revenue changed are recalculated. */
    public void beforeUpdate(Triggers.Context context) {
        Map<Id, SObject> oldById = context.OldMap;
        for (SObject record : context.NewList) {
            Account account = (Account) record;
            Account oldAccount = (Account) oldById.get(account.Id);
            if (oldAccount == null || account.AnnualRevenue != oldAccount.AnnualRevenue) {
                account.Account_Priority__c = priorityFor(account.AnnualRevenue);
            }
        }
    }

    /** Returns the priority for an Annual Revenue value, or null when the revenue is blank. */
    @TestVisible
    private static String priorityFor(Decimal annualRevenue) {
        if (annualRevenue == null) {
            return null;
        }
        if (annualRevenue >= HIGH_THRESHOLD) {
            return PRIORITY_HIGH;
        }
        if (annualRevenue >= MEDIUM_THRESHOLD) {
            return PRIORITY_MEDIUM;
        }
        return PRIORITY_LOW;
    }
}
