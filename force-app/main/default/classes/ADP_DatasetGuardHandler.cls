/**
 * The lock on ADP_Dataset__c: protects datasets from being changed anywhere except SOQL Studio.
 *
 * Why it exists: field-level security makes the query fields read-only, but admins and tools can still
 * get around it. This guard runs on every save and delete and enforces these rules:
 *   1. The query details and the "Is Active" switch can only be changed by SOQL Studio's service
 *      AND a person with the ADP SOQL Designer permission.
 *   2. A dataset that is switched on is frozen. The only change allowed is switching it off.
 *   3. A dataset can only be switched on in the same save that has just passed all checks
 *      (the "last validated" stamp must be refreshed), and its saved details must add up.
 *   4. A dataset that is switched on cannot be deleted.
 *
 * It is registered as a normal handler in Trigger_Setting__mdt (record ADP_Dataset_Guard).
 *
 * !Tested-By: ADP_DatasetGuardHandlerTest
 */
public with sharing class ADP_DatasetGuardHandler implements Triggers.BeforeInsert, Triggers.BeforeUpdate, Triggers.BeforeDelete {

    private static final String NOT_ALLOWED_MESSAGE =
        'The query details and the active switch of a dataset can only be changed in SOQL Studio, by a person with the ADP SOQL Designer permission.';
    private static final String ACTIVE_LOCKED_MESSAGE =
        'This dataset is switched on, so it cannot be changed. Switch it off first, then edit it in SOQL Studio.';
    private static final String ACTIVE_DELETE_MESSAGE =
        'This dataset is switched on, so it cannot be deleted. Switch it off first, then delete it.';
    private static final String NOT_CHECKED_MESSAGE =
        'A dataset can only be switched on right after it passes its checks. Switch it on in SOQL Studio.';

    /** Runs before new datasets are saved. */
    public void beforeInsert(Triggers.Context context) {
        guard(context);
    }

    /** Runs before changed datasets are saved. */
    public void beforeUpdate(Triggers.Context context) {
        guard(context);
    }

    /** Runs before datasets are deleted: a switched-on dataset cannot be deleted. */
    public void beforeDelete(Triggers.Context context) {
        for (SObject record : context.OldList) {
            if (((ADP_Dataset__c) record).Is_Active__c == true) {
                record.addError(ACTIVE_DELETE_MESSAGE);
            }
        }
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    private void guard(Triggers.Context context) {
        Boolean changeIsAllowed = ADP_DatasetService.isAuthorizedWrite()
            && FeatureManagement.checkPermission(ADP_DatasetConstants.DESIGNER_PERMISSION);

        for (SObject record : context.NewList) {
            ADP_Dataset__c dataset = (ADP_Dataset__c) record;
            ADP_Dataset__c before = context.isInsert() ? null : (ADP_Dataset__c) context.getPrior(dataset);
            String problem = before != null && before.Is_Active__c == true
                ? findProblemForSwitchedOn(context, dataset, changeIsAllowed)
                : findProblemForSwitchedOff(context, dataset, changeIsAllowed);
            if (problem != null) {
                dataset.addError(problem);
            }
        }
    }

    /** A switched-on dataset is frozen: the only allowed change is switching it off, through SOQL Studio's service. */
    private String findProblemForSwitchedOn(Triggers.Context context, ADP_Dataset__c dataset, Boolean changeIsAllowed) {
        Boolean onlySwitchingOff = dataset.Is_Active__c == false
            && !context.isAnyFieldChanged(dataset, ADP_DatasetConstants.LOCKED_WHILE_ACTIVE);
        if (!onlySwitchingOff) {
            return ACTIVE_LOCKED_MESSAGE;
        }
        return changeIsAllowed ? null : NOT_ALLOWED_MESSAGE;
    }

    /** Rules for a new dataset or one that is currently switched off. */
    private String findProblemForSwitchedOff(Triggers.Context context, ADP_Dataset__c dataset, Boolean changeIsAllowed) {
        Boolean switchedOn = dataset.Is_Active__c == true;
        Boolean protectedChanged = hasProtectedChange(context, dataset);

        if ((protectedChanged || switchedOn) && !changeIsAllowed) {
            return NOT_ALLOWED_MESSAGE;
        }
        if (switchedOn && !wasJustValidated(context, dataset)) {
            return NOT_CHECKED_MESSAGE;
        }
        if (protectedChanged || switchedOn) {
            return ADP_DatasetConsistencyChecker.findProblem(dataset);
        }
        return null;
    }

    /** True when the "last validated" stamp was set or refreshed in this very save. */
    private Boolean wasJustValidated(Triggers.Context context, ADP_Dataset__c dataset) {
        if (context.isInsert()) {
            return dataset.Last_Validated_On__c != null;
        }
        return context.isFieldChanged(dataset, ADP_Dataset__c.Last_Validated_On__c);
    }

    /** True when any protected field was set (new record) or changed (existing record). */
    private Boolean hasProtectedChange(Triggers.Context context, ADP_Dataset__c dataset) {
        if (context.isInsert()) {
            for (Schema.SObjectField field : ADP_DatasetConstants.PROTECTED_FIELDS) {
                if (dataset.get(field) != null) {
                    return true;
                }
            }
            return false;
        }
        return context.isAnyFieldChanged(dataset, ADP_DatasetConstants.PROTECTED_FIELDS);
    }
}