/**
 * Builds the lists SOQL Studio shows in its dropdowns: objects, fields, child lists, comparisons, and so on.
 *
 * Why it exists: the screen must only offer choices that are real in this org, visible to this person, and
 * allowed by the rules. This class asks ADP_SchemaService for the facts and ADP_SoqlFieldRules for the rules,
 * then packages the answers (with plain wording from ADP_SoqlChoiceLabels) for the screen.
 *
 * !Tested-By: ADP_SchemaOptionsServiceTest
 */
public with sharing class ADP_SchemaOptionsService {

    /** Objects whose names end like this are behind-the-scenes objects people never want to query here. */
    private static final List<String> HIDDEN_OBJECT_ENDINGS = new List<String>{
        '__mdt', '__e', '__x', '__b', '__tag', '__share', '__history', '__feed', 'changeevent', 'share', 'history', 'feed'
    };

    /**
     * Lists the objects the person can read and query.
     * @return Choices (API name and label), in alphabetical order.
     */
    public static List<ADP_SoqlStudioDto.Choice> getObjectChoices() {
        List<ADP_SoqlStudioDto.Choice> choices = new List<ADP_SoqlStudioDto.Choice>();
        for (Schema.SObjectType token : Schema.getGlobalDescribe().values()) {
            Schema.DescribeSObjectResult describe = token.getDescribe(Schema.SObjectDescribeOptions.DEFERRED);
            if (describe.isAccessible() && describe.isQueryable() && !describe.isCustomSetting() && !isHiddenObject(describe.getName())) {
                choices.add(new ADP_SoqlStudioDto.Choice(describe.getName(), describe.getLabel() + ' (' + describe.getName() + ')'));
            }
        }
        choices.sort();
        return choices;
    }

    /**
     * Lists the fields of one object that the person can see, with what each can be used for.
     * @param objectApiName The object.
     * @return The fields, in alphabetical order by label.
     * @throws ADP_SoqlException when the object does not exist or cannot be read.
     */
    public static List<ADP_SoqlStudioDto.FieldOption> getFieldOptions(String objectApiName) {
        Schema.DescribeSObjectResult objectDescribe = ADP_SchemaService.getObject(objectApiName);
        List<ADP_SoqlStudioDto.FieldOption> options = new List<ADP_SoqlStudioDto.FieldOption>();

        // Whether a field type can be filtered is the same for every field of that type, so it is worked out once per type.
        Map<Schema.DisplayType, Boolean> filterableTypes = new Map<Schema.DisplayType, Boolean>();
        for (Schema.SObjectField token : ADP_SchemaService.fieldMap(objectDescribe).values()) {
            Schema.DescribeFieldResult field = token.getDescribe();
            if (!field.isAccessible()) {
                continue;
            }
            ADP_SoqlStudioDto.FieldOption option = new ADP_SoqlStudioDto.FieldOption();
            option.apiName = field.getName();
            option.label = field.getLabel();
            option.fieldType = String.valueOf(field.getType());
            option.canSelect = true;
            option.canFilter = field.isFilterable() && canFilterType(field.getType(), filterableTypes);
            option.canSort = field.isSortable();
            addRelationship(option, field);
            options.add(option);
        }
        options.sort();
        return options;
    }

    /**
     * Lists the child lists of one object (for example Contacts and Opportunities of an Account) that the person can read.
     * @param objectApiName The parent object.
     * @return The child lists, in alphabetical order.
     * @throws ADP_SoqlException when the object does not exist or cannot be read.
     */
    public static List<ADP_SoqlStudioDto.ChildListOption> getChildListOptions(String objectApiName) {
        Schema.DescribeSObjectResult parentObject = ADP_SchemaService.getObject(objectApiName);
        List<ADP_SoqlStudioDto.ChildListOption> options = new List<ADP_SoqlStudioDto.ChildListOption>();

        for (Schema.ChildRelationship child : parentObject.getChildRelationships()) {
            Schema.DescribeSObjectResult childObject = child.getChildSObject().getDescribe(Schema.SObjectDescribeOptions.DEFERRED);
            if (String.isBlank(child.getRelationshipName()) || !childObject.isAccessible() || !childObject.isQueryable()) {
                continue;
            }
            ADP_SoqlStudioDto.ChildListOption option = new ADP_SoqlStudioDto.ChildListOption();
            option.relationshipName = child.getRelationshipName();
            option.childObject = childObject.getName();
            option.label = child.getRelationshipName() + ' (' + childObject.getLabel() + ')';
            options.add(option);
        }
        options.sort();
        return options;
    }

    /**
     * Says what can be done with one chosen field: its type and the special handling that fits it.
     * @param objectApiName The object the field path starts from.
     * @param fieldPath The field, or a parent path such as Owner.Name.
     * @return The field's type and the handling choices.
     * @throws ADP_SoqlException when the field cannot be found.
     */
    public static ADP_SoqlStudioDto.FieldChoices getFieldChoices(String objectApiName, String fieldPath) {
        ADP_SchemaService.FieldInfo info = findField(objectApiName, fieldPath);
        Schema.DisplayType fieldType = info.field.getType();

        ADP_SoqlStudioDto.FieldChoices result = new ADP_SoqlStudioDto.FieldChoices();
        result.fieldType = String.valueOf(fieldType);
        result.label = info.field.getLabel();
        for (ADP_SoqlCriteria.SelectFunction fieldFunction : ADP_SoqlFieldRules.allowedSelectFunctions(fieldType)) {
            result.selectFunctions.add(new ADP_SoqlStudioDto.Choice(fieldFunction.name(), ADP_SoqlChoiceLabels.forSelectFunction(fieldFunction)));
        }
        if (info.field.isFilterable()) {
            for (ADP_SoqlCriteria.FilterFunction fieldFunction : ADP_SoqlFieldRules.allowedFilterFunctions(fieldType)) {
                result.filterFunctions.add(new ADP_SoqlStudioDto.Choice(fieldFunction.name(), ADP_SoqlChoiceLabels.forFilterFunction(fieldFunction)));
            }
        }
        return result;
    }

    /**
     * Says what a filter on one chosen field can look like: comparisons, kinds of value, and picklist values.
     * @param objectApiName The object the field path starts from.
     * @param fieldPath The field, or a parent path such as Owner.Name.
     * @param filterFunctionName The special handling chosen (NONE or empty for none).
     * @return The comparisons, value kinds and picklist values that fit.
     * @throws ADP_SoqlException when the field cannot be found.
     */
    public static ADP_SoqlStudioDto.FilterChoices getFilterChoices(
        String objectApiName, String fieldPath, String filterFunctionName
    ) {
        ADP_SchemaService.FieldInfo info = findField(objectApiName, fieldPath);
        ADP_SoqlCriteria.FilterFunction fieldFunction = toFilterFunction(filterFunctionName);
        ADP_SoqlFieldRules.FilterDataType dataType = ADP_SoqlFieldRules.classify(info.field.getType(), fieldFunction);

        ADP_SoqlStudioDto.FilterChoices result = new ADP_SoqlStudioDto.FilterChoices();
        result.dataType = dataType.name();
        for (ADP_SoqlCriteria.ComparisonOperator comparison : ADP_SoqlFieldRules.allowedComparisons(dataType)) {
            result.comparisons.add(new ADP_SoqlStudioDto.Choice(comparison.name(), ADP_SoqlChoiceLabels.forComparison(comparison)));
        }
        for (ADP_SoqlCriteria.ValueKind valueKind : ADP_SoqlFieldRules.allowedValueKinds(dataType)) {
            result.valueKinds.add(valueKind.name());
        }
        if (dataType == ADP_SoqlFieldRules.FilterDataType.PICKLIST || dataType == ADP_SoqlFieldRules.FilterDataType.MULTI_PICKLIST) {
            result.picklistValues = picklistChoices(info.field, fieldFunction == ADP_SoqlCriteria.FilterFunction.TO_LABEL);
        }
        return result;
    }

    /**
     * Lists the date words Salesforce understands, for the date dropdown.
     * @return The date words, plain ones first, then the ones that need a number.
     */
    public static List<ADP_SoqlStudioDto.DateLiteralChoice> getDateLiteralChoices() {
        List<ADP_SoqlStudioDto.DateLiteralChoice> choices = new List<ADP_SoqlStudioDto.DateLiteralChoice>();
        choices.addAll(dateLiteralChoices(ADP_SoqlConstants.DATE_LITERALS, false));
        choices.addAll(dateLiteralChoices(ADP_SoqlConstants.NUMBERED_DATE_LITERALS, true));
        return choices;
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    /** True when at least one way of filtering fits the field type; the answer is remembered per type. */
    private static Boolean canFilterType(Schema.DisplayType fieldType, Map<Schema.DisplayType, Boolean> remembered) {
        if (!remembered.containsKey(fieldType)) {
            remembered.put(fieldType, !ADP_SoqlFieldRules.allowedFilterFunctions(fieldType).isEmpty());
        }
        return remembered.get(fieldType);
    }

    private static Boolean isHiddenObject(String objectName) {
        String lowered = objectName.toLowerCase();
        for (String ending : HIDDEN_OBJECT_ENDINGS) {
            if (lowered.endsWith(ending)) {
                return true;
            }
        }
        return false;
    }

    /** Notes where a link field leads, so the screen can offer "step into the parent". */
    private static void addRelationship(ADP_SoqlStudioDto.FieldOption option, Schema.DescribeFieldResult field) {
        if (String.isBlank(field.getRelationshipName())) {
            return;
        }
        for (Schema.SObjectType target : field.getReferenceTo()) {
            Schema.DescribeSObjectResult targetObject = target.getDescribe(Schema.SObjectDescribeOptions.DEFERRED);
            if (targetObject.isAccessible()) {
                option.referenceObjects.add(targetObject.getName());
            }
        }
        if (!option.referenceObjects.isEmpty()) {
            option.relationshipName = field.getRelationshipName();
        }
    }

    private static ADP_SchemaService.FieldInfo findField(String objectApiName, String fieldPath) {
        Schema.DescribeSObjectResult startObject = ADP_SchemaService.getObject(objectApiName);
        ADP_SoqlIdentifiers.requireFieldPath(fieldPath, 'field');
        return ADP_SchemaService.resolveField(startObject, fieldPath);
    }

    private static ADP_SoqlCriteria.FilterFunction toFilterFunction(String filterFunctionName) {
        if (String.isBlank(filterFunctionName)) {
            return ADP_SoqlCriteria.FilterFunction.NONE;
        }
        try {
            return ADP_SoqlCriteria.FilterFunction.valueOf(filterFunctionName);
        } catch (Exception error) {
            throw new ADP_SoqlException('That special handling is not one SOQL Studio knows. Pick one from the list.');
        }
    }

    /** Lists the active picklist values; with toLabel the person works with the translated labels. */
    private static List<ADP_SoqlStudioDto.Choice> picklistChoices(Schema.DescribeFieldResult field, Boolean useLabels) {
        List<ADP_SoqlStudioDto.Choice> choices = new List<ADP_SoqlStudioDto.Choice>();
        for (Schema.PicklistEntry entry : field.getPicklistValues()) {
            if (entry.isActive()) {
                choices.add(new ADP_SoqlStudioDto.Choice(useLabels ? entry.getLabel() : entry.getValue(), entry.getLabel()));
            }
        }
        return choices;
    }

    private static List<ADP_SoqlStudioDto.DateLiteralChoice> dateLiteralChoices(Set<String> words, Boolean needsNumber) {
        List<String> sortedWords = new List<String>(words);
        sortedWords.sort();
        List<ADP_SoqlStudioDto.DateLiteralChoice> choices = new List<ADP_SoqlStudioDto.DateLiteralChoice>();
        for (String word : sortedWords) {
            ADP_SoqlStudioDto.DateLiteralChoice choice = new ADP_SoqlStudioDto.DateLiteralChoice();
            choice.value = word;
            choice.label = ADP_SoqlChoiceLabels.humanize(word);
            choice.needsNumber = needsNumber;
            choices.add(choice);
        }
        return choices;
    }
}