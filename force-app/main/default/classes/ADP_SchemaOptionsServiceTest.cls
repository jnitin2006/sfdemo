/** Tests for ADP_SchemaOptionsService: the lists shown in SOQL Studio's dropdowns. */
@IsTest
private class ADP_SchemaOptionsServiceTest {

    @IsTest
    static void listsReadableObjectsWithoutBehindTheScenesOnes() {
        List<ADP_SoqlStudioDto.Choice> choices = ADP_SchemaOptionsService.getObjectChoices();
        Set<String> names = new Set<String>();
        for (ADP_SoqlStudioDto.Choice choice : choices) {
            names.add(choice.value);
        }
        Assert.isTrue(names.contains('Account'));
        Assert.isTrue(names.contains('Contact'));
        Assert.isTrue(names.contains('ADP_Dataset__c'));
        Assert.isFalse(names.contains('AccountShare'));
        Assert.isFalse(names.contains('AccountHistory'));
        Assert.isFalse(names.contains('Trigger_Setting__mdt'));

        for (Integer index = 1; index < choices.size(); index++) {
            Assert.isTrue(choices[index - 1].label.toLowerCase() <= choices[index].label.toLowerCase(), 'The list must be alphabetical.');
        }
    }

    @IsTest
    static void listsFieldsWithWhatEachCanBeUsedFor() {
        Map<String, ADP_SoqlStudioDto.FieldOption> byName = fieldsByName('Account');

        ADP_SoqlStudioDto.FieldOption name = byName.get('Name');
        Assert.areEqual('STRING', name.fieldType);
        Assert.isTrue(name.canSelect);
        Assert.isTrue(name.canFilter);
        Assert.isTrue(name.canSort);
        Assert.isNull(name.relationshipName);

        ADP_SoqlStudioDto.FieldOption description = byName.get('Description');
        Assert.isTrue(description.canSelect);
        Assert.isFalse(description.canFilter, 'Long text cannot be filtered.');
        Assert.isFalse(description.canSort, 'Long text cannot be sorted.');

        ADP_SoqlStudioDto.FieldOption owner = byName.get('OwnerId');
        Assert.areEqual('Owner', owner.relationshipName);
        Assert.isTrue(owner.referenceObjects.contains('User'));
    }

    @IsTest
    static void listsChildListsThePersonCanRead() {
        Map<String, ADP_SoqlStudioDto.ChildListOption> byName = new Map<String, ADP_SoqlStudioDto.ChildListOption>();
        for (ADP_SoqlStudioDto.ChildListOption option : ADP_SchemaOptionsService.getChildListOptions('Account')) {
            byName.put(option.relationshipName, option);
        }
        Assert.isTrue(byName.containsKey('Contacts'));
        Assert.areEqual('Contact', byName.get('Contacts').childObject);
        Assert.isTrue(byName.get('Contacts').label.startsWith('Contacts'));
    }

    @IsTest
    static void describesWhatCanBeDoneWithAField() {
        ADP_SoqlStudioDto.FieldChoices picklist = ADP_SchemaOptionsService.getFieldChoices('Account', 'Industry');
        Assert.areEqual('PICKLIST', picklist.fieldType);
        Assert.areEqual('NONE', picklist.selectFunctions[0].value);
        Assert.isTrue(containsValue(picklist.selectFunctions, 'TO_LABEL'));
        Assert.isTrue(containsValue(picklist.filterFunctions, 'TO_LABEL'));
        Assert.isFalse(containsValue(picklist.filterFunctions, 'CALENDAR_YEAR'));

        ADP_SoqlStudioDto.FieldChoices dateTimeChoices = ADP_SchemaOptionsService.getFieldChoices('Account', 'CreatedDate');
        Assert.isTrue(containsValue(dateTimeChoices.filterFunctions, 'CALENDAR_YEAR'));

        ADP_SoqlStudioDto.FieldChoices viaParent = ADP_SchemaOptionsService.getFieldChoices('Contact', 'Account.Name');
        Assert.areEqual('STRING', viaParent.fieldType);
    }

    @IsTest
    static void describesWhatAFilterCanLookLike() {
        ADP_SoqlStudioDto.FilterChoices text = ADP_SchemaOptionsService.getFilterChoices('Account', 'Name', null);
        Assert.areEqual('TEXT', text.dataType);
        Assert.isTrue(containsValue(text.comparisons, 'LIKE_PATTERN'));
        Assert.areEqual(new List<String>{ 'TEXT_VALUE' }, text.valueKinds);
        Assert.isTrue(text.picklistValues.isEmpty());

        ADP_SoqlStudioDto.FilterChoices numeric = ADP_SchemaOptionsService.getFilterChoices('Account', 'NumberOfEmployees', 'NONE');
        Assert.areEqual('NUMERIC', numeric.dataType);
        Assert.isFalse(containsValue(numeric.comparisons, 'LIKE_PATTERN'));
        Assert.isFalse(containsValue(numeric.comparisons, 'IS_BLANK'));

        ADP_SoqlStudioDto.FilterChoices dateByYear = ADP_SchemaOptionsService.getFilterChoices('Account', 'CreatedDate', 'CALENDAR_YEAR');
        Assert.areEqual('NUMERIC', dateByYear.dataType);
        Assert.areEqual(new List<String>{ 'NUMBER_VALUE' }, dateByYear.valueKinds);
    }

    @IsTest
    static void offersRealPicklistValuesAndTranslatedLabels() {
        ADP_SoqlStudioDto.FilterChoices plain = ADP_SchemaOptionsService.getFilterChoices('Account', 'Industry', 'NONE');
        Assert.areEqual('PICKLIST', plain.dataType);
        Assert.isFalse(plain.picklistValues.isEmpty());

        ADP_SoqlStudioDto.FilterChoices translated = ADP_SchemaOptionsService.getFilterChoices('Account', 'Industry', 'TO_LABEL');
        Assert.areEqual(plain.picklistValues.size(), translated.picklistValues.size());
        Assert.areEqual(translated.picklistValues[0].label, translated.picklistValues[0].value, 'With translated labels, the label is what gets compared.');
    }

    @IsTest
    static void rejectsUnknownThingsWithClearMessages() {
        assertRejected('Account', 'No_Such_Field__c', null, 'was not found');
        assertRejected('Account', 'Bad Name', null, 'field is missing or not valid');
        assertRejected('Account', 'Name', 'NOT_A_FUNCTION', 'not one SOQL Studio knows');
        assertRejected('No_Such_Object__c', 'Name', null, 'not found in this org');
    }

    @IsTest
    static void listsDateWordsPlainOnesFirstThenNumberedOnes() {
        List<ADP_SoqlStudioDto.DateLiteralChoice> choices = ADP_SchemaOptionsService.getDateLiteralChoices();
        Integer expected = ADP_SoqlConstants.DATE_LITERALS.size() + ADP_SoqlConstants.NUMBERED_DATE_LITERALS.size();
        Assert.areEqual(expected, choices.size());

        Map<String, ADP_SoqlStudioDto.DateLiteralChoice> byValue = new Map<String, ADP_SoqlStudioDto.DateLiteralChoice>();
        for (ADP_SoqlStudioDto.DateLiteralChoice choice : choices) {
            byValue.put(choice.value, choice);
        }
        Assert.isFalse(byValue.get('TODAY').needsNumber);
        Assert.areEqual('Today', byValue.get('TODAY').label);
        Assert.isTrue(byValue.get('LAST_N_DAYS').needsNumber);
        Assert.areEqual('Last N days', byValue.get('LAST_N_DAYS').label);
        Assert.isFalse(choices[0].needsNumber);
        Assert.isTrue(choices[choices.size() - 1].needsNumber);
    }

    private static Map<String, ADP_SoqlStudioDto.FieldOption> fieldsByName(String objectApiName) {
        Map<String, ADP_SoqlStudioDto.FieldOption> byName = new Map<String, ADP_SoqlStudioDto.FieldOption>();
        for (ADP_SoqlStudioDto.FieldOption option : ADP_SchemaOptionsService.getFieldOptions(objectApiName)) {
            byName.put(option.apiName, option);
        }
        return byName;
    }

    private static Boolean containsValue(List<ADP_SoqlStudioDto.Choice> choices, String value) {
        for (ADP_SoqlStudioDto.Choice choice : choices) {
            if (choice.value == value) {
                return true;
            }
        }
        return false;
    }

    private static void assertRejected(String objectApiName, String fieldPath, String filterFunction, String expectedText) {
        try {
            ADP_SchemaOptionsService.getFilterChoices(objectApiName, fieldPath, filterFunction);
            Assert.fail('Expected a rejection containing: ' + expectedText);
        } catch (ADP_SoqlException error) {
            ADP_SoqlTestData.assertMessageContains(error, expectedText);
        }
    }
}