/**
 * SOQL Studio's save and switch buttons: the only code allowed to create or change a dataset.
 *
 * Why it exists: saving a dataset must always follow the same steps, in the same order:
 *   1. Make sure the person has the ADP SOQL Designer permission (and normal create/edit access).
 *   2. Refuse to touch a dataset that is switched on (it must be switched off first).
 *   3. Check the recipe against the org (ADP_SoqlValidator), build the query (ADP_SoqlGenerator),
 *      and try it with one record (ADP_SoqlDryRunner). Counting records is NOT part of saving: it is a
 *      separate button (countRecords) because counting a very large object can be slow.
 *   4. Save, with the guard's lock briefly opened (only this class can open it).
 * The checks in step 3 run on EVERY save and on every switch-on, so a dataset can only ever be switched on
 * after its query has just passed. If any step fails, nothing is saved.
 *
 * !Tested-By: ADP_DatasetServiceTest
 */
public with sharing class ADP_DatasetService {

    private static final Integer MAX_NAME_LENGTH = 80;
    private static final String COMPONENT = 'ADP_DatasetService';

    /** Opened only while this class is saving; the trigger guard reads it through isAuthorizedWrite(). */
    private static Boolean writeAuthorized = false;

    /** What the person asked to save. */
    public class SaveRequest {
        /** Leave empty to create a new dataset; set to change an existing one. */
        public Id datasetId;
        public String name;
        public String description;
        /** True to switch the dataset on in the same save. It is only switched on if every check passes. */
        public Boolean isActive = false;
        public ADP_SoqlCriteria criteria;
    }

    /** What happened. Warnings do not stop the save; they are tips for the person. */
    public class SaveResult {
        public Id datasetId;
        public String generatedSoql;
        public List<String> warnings = new List<String>();
    }

    /** The outcome of checking a recipe against the org. */
    private class CheckedQuery {
        String soql;
        Boolean foundRecords;
    }

    /**
     * Tells the trigger guard whether the save in progress comes from this service.
     * @return True only while this class is saving.
     */
    public static Boolean isAuthorizedWrite() {
        return writeAuthorized;
    }

    /**
     * Validates and saves a dataset. Every save runs the full set of checks again.
     * @param request What to save.
     * @return The saved dataset's Id, its query, and any warnings.
     * @throws ADP_SoqlException when the person is not allowed, the dataset is switched on, something fails a check, or the save is refused.
     */
    public static SaveResult save(SaveRequest request) {
        requireDesigner();
        requireCompleteRequest(request);
        ADP_Dataset__c existing = requireObjectAccess(request.datasetId);
        requireSwitchedOff(existing);

        CheckedQuery checked = checkQuery(request.criteria);

        ADP_Dataset__c record = new ADP_Dataset__c(
            Id = request.datasetId,
            Name = request.name,
            Description__c = request.description,
            Is_Active__c = request.isActive == true
        );
        applyQueryDetails(record, request.criteria, checked);
        SaveResult result = persist(record, checked);
        logChange('saved', result.datasetId, record.Is_Active__c);
        return result;
    }

    /**
     * Switches a dataset on. The query is checked again first, so a dataset is only ever switched on
     * right after it has passed.
     * @param datasetId The dataset to switch on.
     * @return The dataset's Id, its query, and any warnings.
     * @throws ADP_SoqlException when the person is not allowed, the dataset is already on, or a check fails.
     */
    public static SaveResult switchOn(Id datasetId) {
        requireDesigner();
        ADP_Dataset__c existing = requireObjectAccess(datasetId);
        requireSwitchedOff(existing);

        ADP_SoqlCriteria criteria = ADP_SoqlCriteria.fromJson(existing.Criteria_JSON__c);
        CheckedQuery checked = checkQuery(criteria);

        ADP_Dataset__c record = new ADP_Dataset__c(Id = datasetId, Is_Active__c = true);
        applyQueryDetails(record, criteria, checked);
        SaveResult result = persist(record, checked);
        logChange('switched on', datasetId, true);
        return result;
    }

    /**
     * Switches a dataset off, so it can be edited again. Switching off needs no query check.
     * @param datasetId The dataset to switch off.
     * @throws ADP_SoqlException when the person is not allowed or the dataset cannot be found.
     */
    public static void switchOff(Id datasetId) {
        requireDesigner();
        ADP_Dataset__c existing = requireObjectAccess(datasetId);
        if (existing.Is_Active__c != true) {
            return;
        }
        submit(new ADP_Dataset__c(Id = datasetId, Is_Active__c = false));
        logChange('switched off', datasetId, false);
    }

    /**
     * Counts the records a saved dataset matches. This is the only place that stores a count: it is
     * remembered only for a switched-off dataset (a switched-on one is frozen) and only for a designer.
     * @param datasetId The dataset to count.
     * @return The number of records, or null when it could not be counted (for example the query is too large to count quickly).
     * @throws ADP_SoqlException when the dataset cannot be found or its saved choices cannot be read.
     */
    public static Integer countRecords(Id datasetId) {
        ADP_Dataset__c existing = ADP_DatasetSelector.selectById(datasetId);
        if (existing == null) {
            throw new ADP_SoqlException(ADP_DatasetConstants.NOT_FOUND_MESSAGE);
        }
        ADP_SoqlCriteria criteria = ADP_SoqlCriteria.fromJson(existing.Criteria_JSON__c);
        Integer recordCount = ADP_SoqlDryRunner.countRecordsOrNull(ADP_SoqlGenerator.generateCount(criteria));

        Boolean mayRemember = recordCount != null
            && existing.Is_Active__c != true
            && FeatureManagement.checkPermission(ADP_DatasetConstants.DESIGNER_PERMISSION)
            && ADP_Dataset__c.SObjectType.getDescribe().isUpdateable();
        if (mayRemember) {
            submit(new ADP_Dataset__c(Id = datasetId, Last_Preview_Count__c = recordCount));
        }
        return recordCount;
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    /**
     * Makes sure the person has the ADP SOQL Designer permission.
     * @throws ADP_SoqlException when the person does not have it.
     */
    public static void requireDesigner() {
        if (!FeatureManagement.checkPermission(ADP_DatasetConstants.DESIGNER_PERMISSION)) {
            throw new ADP_SoqlException(
                'Only people with the ADP SOQL Designer permission can change datasets. Ask an admin to give it to you.'
            );
        }
    }

    private static void requireCompleteRequest(SaveRequest request) {
        if (request == null || String.isBlank(request.name)) {
            throw new ADP_SoqlException('Give the dataset a name before saving.');
        }
        if (request.name.length() > MAX_NAME_LENGTH) {
            throw new ADP_SoqlException('The dataset name can be at most ' + MAX_NAME_LENGTH + ' characters. Shorten it.');
        }
        if (request.criteria == null) {
            throw new ADP_SoqlException('Build the query in SOQL Studio before saving.');
        }
    }

    /**
     * Makes sure the person may create (new) or edit (existing) datasets.
     * @return The existing dataset (null when a new one is being created).
     */
    private static ADP_Dataset__c requireObjectAccess(Id datasetId) {
        Schema.DescribeSObjectResult datasetObject = ADP_Dataset__c.SObjectType.getDescribe();
        if (datasetId == null) {
            if (!datasetObject.isCreateable()) {
                throw new ADP_SoqlException('You do not have permission to create datasets.');
            }
            return null;
        }
        if (!datasetObject.isUpdateable()) {
            throw new ADP_SoqlException('You do not have permission to change datasets.');
        }
        ADP_Dataset__c existing = ADP_DatasetSelector.selectById(datasetId);
        if (existing == null) {
            throw new ADP_SoqlException(ADP_DatasetConstants.NOT_FOUND_MESSAGE);
        }
        return existing;
    }

    /** A switched-on dataset is frozen, so it must be switched off before it can be changed or switched on again. */
    private static void requireSwitchedOff(ADP_Dataset__c existing) {
        if (existing != null && existing.Is_Active__c == true) {
            throw new ADP_SoqlException(
                'This dataset is switched on, so it cannot be changed. Switch it off first, then edit it.'
            );
        }
    }

    /** Runs every check on a recipe: structure, query building and a one-record trial. */
    private static CheckedQuery checkQuery(ADP_SoqlCriteria criteria) {
        ADP_SoqlValidator.validate(criteria);
        CheckedQuery checked = new CheckedQuery();
        checked.soql = ADP_SoqlGenerator.generate(criteria);
        checked.foundRecords = ADP_SoqlDryRunner.hasRecords(checked.soql);
        return checked;
    }

    /**
     * Fills in the query fields. The "last validated" stamp is set here because the checks have just passed.
     * The remembered record count is cleared because the query may have changed; the Count button fills it in again.
     */
    private static void applyQueryDetails(ADP_Dataset__c record, ADP_SoqlCriteria criteria, CheckedQuery checked) {
        record.Object_API_Name__c = criteria.baseObject;
        record.Criteria_JSON__c = criteria.toJson();
        record.Generated_SOQL__c = checked.soql;
        record.Last_Validated_On__c = System.now();
        record.Last_Preview_Count__c = null;
    }

    /** Saves the record and builds the result, including the "no records found" tip. */
    private static SaveResult persist(ADP_Dataset__c record, CheckedQuery checked) {
        SaveResult result = new SaveResult();
        result.generatedSoql = checked.soql;
        result.datasetId = submit(record);
        if (!checked.foundRecords) {
            result.warnings.add(
                'The query finds no records right now. The dataset was saved, but check the filters if you expected results.'
            );
        }
        return result;
    }

    /**
     * Saves the record with the guard's lock opened, and always closes it again afterwards.
     * @return The Id of the saved record.
     */
    private static Id submit(ADP_Dataset__c record) {
        SObjectUnitOfWork unitOfWork = new SObjectUnitOfWork();
        if (record.Id == null) {
            unitOfWork.registerNew(record);
        } else {
            unitOfWork.registerUpdated(record);
        }

        writeAuthorized = true;
        try {
            unitOfWork.submitChanges();
        } catch (SObjectUnitOfWork.UnitOfWorkException error) {
            Logger.forComponent(COMPONENT).error(error, record.Id);
            Logger.flushMessages();
            throw new ADP_SoqlException('The dataset could not be saved. ' + error.getMessage());
        } finally {
            writeAuthorized = false;
        }
        return record.Id;
    }

    /** Leaves a note in the logbook so admins can see who changed what, and when. */
    private static void logChange(String action, Id datasetId, Boolean isNowActive) {
        String state = isNowActive == true ? 'on' : 'off';
        Logger.forComponent(COMPONENT).info(
            'Dataset ' + action + ' by ' + UserInfo.getName() + '. It is now switched ' + state + '.', datasetId
        );
        Logger.flushMessages();
    }
}