/**
 * The doorway between the SOQL Studio screen and the Apex code behind it.
 *
 * Why it exists: Lightning components can only talk to Apex through methods like these. Each method is a thin
 * hand-over: it passes the request to the class that does the real work and turns any problem into a message the
 * screen can show as it is. There is no business logic here.
 *
 * !Tested-By: ADP_SoqlStudioControllerTest
 */
public with sharing class ADP_SoqlStudioController {

    /**
     * Lists the objects the person can read and query.
     * @return Object choices for the FROM dropdown.
     */
    @AuraEnabled(cacheable=true)
    public static List<ADP_SoqlStudioDto.Choice> getObjectChoices() {
        try {
            return ADP_SchemaOptionsService.getObjectChoices();
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Lists the fields of an object.
     * @param objectApiName The object.
     * @return The fields and what each can be used for.
     */
    @AuraEnabled(cacheable=true)
    public static List<ADP_SoqlStudioDto.FieldOption> getFieldOptions(String objectApiName) {
        try {
            return ADP_SchemaOptionsService.getFieldOptions(objectApiName);
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Lists the child lists of an object.
     * @param objectApiName The parent object.
     * @return The child lists.
     */
    @AuraEnabled(cacheable=true)
    public static List<ADP_SoqlStudioDto.ChildListOption> getChildListOptions(String objectApiName) {
        try {
            return ADP_SchemaOptionsService.getChildListOptions(objectApiName);
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Says what can be done with one field: its type and the special handling that fits it.
     * @param objectApiName The object the field path starts from.
     * @param fieldPath The field, or a parent path such as Owner.Name.
     * @return The field's type and handling choices.
     */
    @AuraEnabled(cacheable=true)
    public static ADP_SoqlStudioDto.FieldChoices getFieldChoices(String objectApiName, String fieldPath) {
        try {
            return ADP_SchemaOptionsService.getFieldChoices(objectApiName, fieldPath);
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Says what a filter on one field can look like.
     * @param objectApiName The object the field path starts from.
     * @param fieldPath The field, or a parent path such as Owner.Name.
     * @param filterFunction The special handling chosen (empty for none).
     * @return The comparisons, kinds of value, and picklist values that fit.
     */
    @AuraEnabled(cacheable=true)
    public static ADP_SoqlStudioDto.FilterChoices getFilterChoices(String objectApiName, String fieldPath, String filterFunction) {
        try {
            return ADP_SchemaOptionsService.getFilterChoices(objectApiName, fieldPath, filterFunction);
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Lists the date words Salesforce understands.
     * @return The date words for the date dropdown.
     */
    @AuraEnabled(cacheable=true)
    public static List<ADP_SoqlStudioDto.DateLiteralChoice> getDateLiteralChoices() {
        try {
            return ADP_SchemaOptionsService.getDateLiteralChoices();
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Loads a saved dataset so it can be edited.
     * @param datasetId The dataset's Id.
     * @return The dataset's details.
     */
    @AuraEnabled
    public static ADP_SoqlStudioDto.DatasetDetails loadDataset(Id datasetId) {
        try {
            ADP_Dataset__c dataset = ADP_DatasetSelector.selectById(datasetId);
            if (dataset == null) {
                throw new ADP_SoqlException(ADP_DatasetConstants.NOT_FOUND_MESSAGE);
            }
            ADP_SoqlStudioDto.DatasetDetails details = new ADP_SoqlStudioDto.DatasetDetails();
            details.datasetId = dataset.Id;
            details.name = dataset.Name;
            details.description = dataset.Description__c;
            details.isActive = dataset.Is_Active__c;
            details.criteriaJson = dataset.Criteria_JSON__c;
            details.lastValidatedOn = dataset.Last_Validated_On__c;
            details.lastPreviewCount = dataset.Last_Preview_Count__c;
            return details;
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Checks the query and shows what it would find, without saving anything.
     * @param criteriaJson The recipe, as JSON.
     * @return The finished query, a few example records, and any warnings.
     */
    @AuraEnabled
    public static ADP_SoqlStudioDto.PreviewResult previewQuery(String criteriaJson) {
        try {
            ADP_SoqlPreviewService.PreviewResult preview = ADP_SoqlPreviewService.preview(ADP_SoqlCriteria.fromJson(criteriaJson));

            ADP_SoqlStudioDto.PreviewResult result = new ADP_SoqlStudioDto.PreviewResult();
            result.generatedSoql = preview.generatedSoql;
            result.sampleJson = JSON.serialize(preview.sampleRecords);
            result.warnings = preview.warnings;
            return result;
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Writes out the query as it stands so the screen can show it live while it is being built.
     * It runs the structure checks but not the test run against the database, so it is quick and costs nothing.
     * An unfinished query is not an error: the reason comes back as text for the screen to show.
     * @param criteriaJson The recipe, as JSON.
     * @return The query text, or the reason it cannot be written yet.
     */
    @AuraEnabled
    public static ADP_SoqlStudioDto.LiveQuery liveQuery(String criteriaJson) {
        ADP_SoqlStudioDto.LiveQuery result = new ADP_SoqlStudioDto.LiveQuery();
        try {
            ADP_SoqlCriteria criteria = ADP_SoqlCriteria.fromJson(criteriaJson);
            ADP_SoqlValidator.validate(criteria);
            result.soql = ADP_SoqlGenerator.generate(criteria);
        } catch (ADP_SoqlException error) {
            result.problem = error.getMessage();
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
        return result;
    }

    /**
     * Counts the records the recipe matches. Its own button, because counting a very large object can be slow.
     * @param criteriaJson The recipe, as JSON.
     * @return The number of records, or null when it could not be counted.
     */
    @AuraEnabled
    public static Integer countQuery(String criteriaJson) {
        try {
            return ADP_SoqlPreviewService.count(ADP_SoqlCriteria.fromJson(criteriaJson));
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Counts the records a saved dataset matches. For a switched-off dataset (and a designer) the number is also remembered.
     * @param datasetId The dataset to count.
     * @return The number of records, or null when it could not be counted.
     */
    @AuraEnabled
    public static Integer countDataset(Id datasetId) {
        try {
            return ADP_DatasetService.countRecords(datasetId);
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Saves a dataset (new or existing). Every check runs again before anything is saved.
     * Plain values are passed one by one (not as one wrapper object), which is the most dependable way to hand data over from the screen.
     * @param datasetId The dataset to change, or empty to create a new one.
     * @param name The dataset name.
     * @param description What the dataset is for.
     * @param isActive True to switch the dataset on as part of this save.
     * @param criteriaJson The recipe, as JSON.
     * @return The saved dataset's Id, its query, and any warnings.
     */
    @AuraEnabled
    public static ADP_SoqlStudioDto.SaveResult saveDataset(
        Id datasetId, String name, String description, Boolean isActive, String criteriaJson
    ) {
        try {
            ADP_DatasetService.SaveRequest serviceRequest = new ADP_DatasetService.SaveRequest();
            serviceRequest.datasetId = datasetId;
            serviceRequest.name = name;
            serviceRequest.description = description;
            serviceRequest.isActive = isActive == true;
            serviceRequest.criteria = ADP_SoqlCriteria.fromJson(criteriaJson);

            return toDto(ADP_DatasetService.save(serviceRequest));
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Switches a dataset on after checking its query again.
     * @param datasetId The dataset to switch on.
     * @return The dataset's Id, its query, and any warnings.
     */
    @AuraEnabled
    public static ADP_SoqlStudioDto.SaveResult activateDataset(Id datasetId) {
        try {
            return toDto(ADP_DatasetService.switchOn(datasetId));
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    /**
     * Switches a dataset off so it can be edited again.
     * @param datasetId The dataset to switch off.
     */
    @AuraEnabled
    public static void deactivateDataset(Id datasetId) {
        try {
            ADP_DatasetService.switchOff(datasetId);
        } catch (Exception error) {
            throw ADP_AuraErrors.wrap(error, 'ADP_SoqlStudioController');
        }
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    /** Copies a service result into the shape the screen reads. */
    private static ADP_SoqlStudioDto.SaveResult toDto(ADP_DatasetService.SaveResult saved) {
        ADP_SoqlStudioDto.SaveResult result = new ADP_SoqlStudioDto.SaveResult();
        result.datasetId = saved.datasetId;
        result.generatedSoql = saved.generatedSoql;
        result.warnings = saved.warnings;
        return result;
    }
}