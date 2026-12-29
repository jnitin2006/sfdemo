/**
 * The shapes of data passed between SOQL Studio's screen and its Apex code.
 *
 * Why it exists: the screen only understands plain data. Keeping these shapes in one place (and nowhere
 * else) means the controller and the options service agree on exactly what each answer looks like.
 * This class only holds data; it makes no decisions.
 */
public with sharing class ADP_SoqlStudioDto {

    /** A dropdown choice: what is stored (value) and what the person reads (label). */
    public class Choice implements Comparable {
        @AuraEnabled public String value;
        @AuraEnabled public String label;

        public Choice(String value, String label) {
            this.value = value;
            this.label = label;
        }

        /** Sorts choices by their label, ignoring letter case, so lists read alphabetically. */
        public Integer compareTo(Object other) {
            Choice otherChoice = (Choice) other;
            Integer byLabel = label.toLowerCase().compareTo(otherChoice.label.toLowerCase());
            return byLabel != 0 ? byLabel : value.compareTo(otherChoice.value);
        }
    }

    /** One field of an object, with what it can be used for. */
    public class FieldOption implements Comparable {
        @AuraEnabled public String apiName;
        @AuraEnabled public String label;
        @AuraEnabled public String fieldType;
        /** Set when the field is a link to other records; the name used to step into the parent (for example Owner). */
        @AuraEnabled public String relationshipName;
        /** The kinds of record the link can point to (more than one means "it can be one of several"). */
        @AuraEnabled public List<String> referenceObjects = new List<String>();
        @AuraEnabled public Boolean canSelect = false;
        @AuraEnabled public Boolean canFilter = false;
        @AuraEnabled public Boolean canSort = false;

        /** Sorts fields by their label, ignoring letter case, so lists read alphabetically. */
        public Integer compareTo(Object other) {
            FieldOption otherOption = (FieldOption) other;
            Integer byLabel = label.toLowerCase().compareTo(otherOption.label.toLowerCase());
            return byLabel != 0 ? byLabel : apiName.compareTo(otherOption.apiName);
        }
    }

    /** One child list of an object (for example Contacts of an Account). */
    public class ChildListOption implements Comparable {
        @AuraEnabled public String relationshipName;
        @AuraEnabled public String childObject;
        @AuraEnabled public String label;

        /** Sorts child lists by their label, ignoring letter case, so lists read alphabetically. */
        public Integer compareTo(Object other) {
            ChildListOption otherOption = (ChildListOption) other;
            return label.toLowerCase().compareTo(otherOption.label.toLowerCase());
        }
    }

    /** What can be done with one chosen field. */
    public class FieldChoices {
        @AuraEnabled public String fieldType;
        @AuraEnabled public String label;
        @AuraEnabled public List<Choice> selectFunctions = new List<Choice>();
        @AuraEnabled public List<Choice> filterFunctions = new List<Choice>();
    }

    /** What a filter on one chosen field (with its special handling) can look like. */
    public class FilterChoices {
        /** The family of the field, for example TEXT or DATE_TIME (see ADP_SoqlFieldRules.FilterDataType). */
        @AuraEnabled public String dataType;
        @AuraEnabled public List<Choice> comparisons = new List<Choice>();
        /** The kinds of value that fit, for example TEXT_VALUE or DATE_LITERAL. */
        @AuraEnabled public List<String> valueKinds = new List<String>();
        @AuraEnabled public List<Choice> picklistValues = new List<Choice>();
    }

    /** A date word Salesforce understands, such as Today or Last N days. */
    public class DateLiteralChoice {
        @AuraEnabled public String value;
        @AuraEnabled public String label;
        /** True when the word needs a number after it (for example Last N days needs the N). */
        @AuraEnabled public Boolean needsNumber = false;
    }

    /** What the Preview tab shows (the count is a separate button). */
    public class PreviewResult {
        @AuraEnabled public String generatedSoql;
        /** A few example records, as JSON text. */
        @AuraEnabled public String sampleJson;
        @AuraEnabled public List<String> warnings = new List<String>();
    }

    /** The query as written so far, shown beside the builder while it is being built. */
    public class LiveQuery {
        /** The finished query text; empty while the query is not complete yet. */
        @AuraEnabled public String soql;
        /** What still needs fixing, in plain words; empty when the query is complete. */
        @AuraEnabled public String problem;
    }

    /** A saved dataset, as the screen needs it. */
    public class DatasetDetails {
        @AuraEnabled public Id datasetId;
        @AuraEnabled public String name;
        @AuraEnabled public String description;
        @AuraEnabled public Boolean isActive;
        @AuraEnabled public String criteriaJson;
        @AuraEnabled public Datetime lastValidatedOn;
        @AuraEnabled public Decimal lastPreviewCount;
    }

    /** What happened when saving. */
    public class SaveResult {
        @AuraEnabled public Id datasetId;
        @AuraEnabled public String generatedSoql;
        @AuraEnabled public List<String> warnings = new List<String>();
    }
}