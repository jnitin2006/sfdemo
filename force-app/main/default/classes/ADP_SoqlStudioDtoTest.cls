/** Tests for ADP_SoqlStudioDto: dropdown lists sort the way people expect. */
@IsTest
private class ADP_SoqlStudioDtoTest {

    @IsTest
    static void choicesSortByLabelIgnoringLetterCase() {
        List<ADP_SoqlStudioDto.Choice> choices = new List<ADP_SoqlStudioDto.Choice>{
            new ADP_SoqlStudioDto.Choice('b', 'banana'),
            new ADP_SoqlStudioDto.Choice('a2', 'Apple'),
            new ADP_SoqlStudioDto.Choice('a1', 'apple')
        };
        choices.sort();
        Assert.areEqual('a1', choices[0].value, 'Equal labels fall back to the value.');
        Assert.areEqual('a2', choices[1].value);
        Assert.areEqual('b', choices[2].value);
    }

    @IsTest
    static void fieldAndChildListOptionsSortByLabel() {
        ADP_SoqlStudioDto.FieldOption second = new ADP_SoqlStudioDto.FieldOption();
        second.apiName = 'B__c';
        second.label = 'Beta';
        ADP_SoqlStudioDto.FieldOption first = new ADP_SoqlStudioDto.FieldOption();
        first.apiName = 'A__c';
        first.label = 'alpha';
        ADP_SoqlStudioDto.FieldOption same = new ADP_SoqlStudioDto.FieldOption();
        same.apiName = 'Z__c';
        same.label = 'Alpha';
        List<ADP_SoqlStudioDto.FieldOption> fields = new List<ADP_SoqlStudioDto.FieldOption>{ second, same, first };
        fields.sort();
        Assert.areEqual('A__c', fields[0].apiName);
        Assert.areEqual('Z__c', fields[1].apiName);
        Assert.areEqual('B__c', fields[2].apiName);

        ADP_SoqlStudioDto.ChildListOption listB = new ADP_SoqlStudioDto.ChildListOption();
        listB.label = 'Opportunities';
        ADP_SoqlStudioDto.ChildListOption listA = new ADP_SoqlStudioDto.ChildListOption();
        listA.label = 'contacts';
        List<ADP_SoqlStudioDto.ChildListOption> lists = new List<ADP_SoqlStudioDto.ChildListOption>{ listB, listA };
        lists.sort();
        Assert.areEqual('contacts', lists[0].label);
    }
}