/**
 * Describes objects and fields for the CSV import (CRM-TEST-005): which objects the user can import into,
 * which fields can be mapped, and which parent fields a lookup value can be matched against.
 *
 * Only objects and fields the running user can access are returned. Names that later reach dynamic SOQL
 * always come from these describe results, never straight from the screen.
 */
public with sharing class CsvImportSchemaService {

    public static final String ID_FIELD = 'Id';

    private static final Set<Schema.DisplayType> SUPPORTED_TYPES = new Set<Schema.DisplayType>{
        Schema.DisplayType.ID, Schema.DisplayType.REFERENCE, Schema.DisplayType.STRING, Schema.DisplayType.TEXTAREA,
        Schema.DisplayType.EMAIL, Schema.DisplayType.PHONE, Schema.DisplayType.URL, Schema.DisplayType.PICKLIST,
        Schema.DisplayType.MULTIPICKLIST, Schema.DisplayType.COMBOBOX, Schema.DisplayType.ENCRYPTEDSTRING,
        Schema.DisplayType.BOOLEAN, Schema.DisplayType.INTEGER, Schema.DisplayType.LONG, Schema.DisplayType.DOUBLE,
        Schema.DisplayType.CURRENCY, Schema.DisplayType.PERCENT, Schema.DisplayType.DATE, Schema.DisplayType.DATETIME,
        Schema.DisplayType.TIME
    };

    /** Text-like types that can be matched with an IN filter of strings. */
    private static final Set<Schema.DisplayType> TEXT_MATCH_TYPES = new Set<Schema.DisplayType>{
        Schema.DisplayType.ID, Schema.DisplayType.STRING, Schema.DisplayType.EMAIL, Schema.DisplayType.PHONE,
        Schema.DisplayType.URL, Schema.DisplayType.PICKLIST, Schema.DisplayType.COMBOBOX
    };

    /** System objects that are never a sensible import target. */
    private static final List<String> EXCLUDED_SUFFIXES = new List<String>{
        '__mdt', '__share', '__history', '__feed', 'changeevent', '__e', '__b', '__x', '__kav',
        '__viewstat', '__votestat', '__datacategoryselection', '__tag'
    };

    private static Map<String, Schema.SObjectType> globalDescribeCache;
    private static Map<String, Map<String, Schema.DescribeFieldResult>> fieldCache =
        new Map<String, Map<String, Schema.DescribeFieldResult>>();

    /** An object the user can import into. */
    public class ObjectOption implements Comparable {
        @AuraEnabled public String value;
        @AuraEnabled public String label;
        @AuraEnabled public Boolean createable;
        @AuraEnabled public Boolean updateable;
        @AuraEnabled public Boolean deletable;

        ObjectOption(Schema.DescribeSObjectResult describe) {
            value = describe.getName();
            label = describe.getLabel();
            createable = describe.isCreateable();
            updateable = describe.isUpdateable();
            deletable = describe.isDeletable();
        }

        public Integer compareTo(Object other) {
            return label.compareTo(((ObjectOption) other).label);
        }
    }

    /** A field that can be mapped or matched. */
    public class FieldOption implements Comparable {
        @AuraEnabled public String apiName;
        @AuraEnabled public String label;
        @AuraEnabled public String type;
        @AuraEnabled public Boolean createable;
        @AuraEnabled public Boolean updateable;
        @AuraEnabled public Boolean required;
        @AuraEnabled public Boolean externalId;
        @AuraEnabled public Boolean unique;
        @AuraEnabled public Boolean idLookup;
        @AuraEnabled public Boolean textMatchable;
        @AuraEnabled public List<String> referenceTo;
        @AuraEnabled public String relationshipName;

        FieldOption(Schema.DescribeFieldResult field) {
            apiName = field.getName();
            label = field.getLabel();
            type = String.valueOf(field.getType());
            createable = field.isCreateable();
            updateable = field.isUpdateable();
            required = field.isCreateable() && !field.isNillable() && !field.isDefaultedOnCreate()
                && field.getType() != Schema.DisplayType.BOOLEAN;
            externalId = field.isExternalId();
            unique = field.isUnique();
            idLookup = field.isIdLookup();
            textMatchable = isTextMatchable(field);
            relationshipName = field.getRelationshipName();
            referenceTo = new List<String>();
            for (Schema.SObjectType target : field.getReferenceTo()) {
                Schema.DescribeSObjectResult targetDescribe = target.getDescribe(SObjectDescribeOptions.DEFERRED);
                if (targetDescribe.isAccessible()) {
                    referenceTo.add(targetDescribe.getName());
                }
            }
            referenceTo.sort();
        }

        public Integer compareTo(Object other) {
            FieldOption that = (FieldOption) other;
            if (apiName == ID_FIELD || that.apiName == ID_FIELD) {
                return apiName == that.apiName ? 0 : (apiName == ID_FIELD ? -1 : 1);
            }
            return label.compareTo(that.label);
        }
    }

    /**
     * Lists the objects the user can create, edit or delete records in.
     * @return Objects sorted by label.
     */
    public static List<ObjectOption> getObjects() {
        List<ObjectOption> options = new List<ObjectOption>();
        for (Schema.SObjectType token : globalDescribe().values()) {
            Schema.DescribeSObjectResult describe = token.getDescribe(SObjectDescribeOptions.DEFERRED);
            if (isImportable(describe)) {
                options.add(new ObjectOption(describe));
            }
        }
        options.sort();
        return options;
    }

    /**
     * Lists the fields of an object that can be mapped from a CSV column or used to match records.
     * @param objectApiName The object.
     * @return Fields sorted by label, with Id first.
     */
    public static List<FieldOption> getFields(String objectApiName) {
        List<FieldOption> options = new List<FieldOption>();
        for (Schema.DescribeFieldResult field : describeFields(describeObject(objectApiName).getName()).values()) {
            if (isSupported(field) && (field.isCreateable() || field.isUpdateable() || isMatchable(field))) {
                options.add(new FieldOption(field));
            }
        }
        options.sort();
        return options;
    }

    /**
     * Lists the fields of a parent object that a lookup value can be matched against.
     * @param objectApiName The parent object.
     * @return Matchable fields sorted by label, with Id first.
     */
    public static List<FieldOption> getParentMatchFields(String objectApiName) {
        List<FieldOption> options = new List<FieldOption>();
        for (Schema.DescribeFieldResult field : describeFields(describeObject(objectApiName).getName()).values()) {
            if (isTextMatchable(field)) {
                options.add(new FieldOption(field));
            }
        }
        options.sort();
        return options;
    }

    /**
     * Finds an object the user can access.
     * @param objectApiName The object's API name (any letter case).
     * @return Its describe.
     */
    public static Schema.DescribeSObjectResult describeObject(String objectApiName) {
        Schema.SObjectType token = String.isBlank(objectApiName) ? null : globalDescribe().get(objectApiName.trim().toLowerCase());
        Schema.DescribeSObjectResult describe = token == null ? null : token.getDescribe();
        if (describe == null || !describe.isAccessible()) {
            throw new CsvImportException('The object "' + objectApiName + '" was not found or you do not have access to it.');
        }
        return describe;
    }

    /**
     * The fields of an object the user can read, keyed by lower-case API name.
     * @param objectApiName The object's exact API name.
     * @return The accessible fields.
     */
    public static Map<String, Schema.DescribeFieldResult> describeFields(String objectApiName) {
        String key = objectApiName.toLowerCase();
        if (!fieldCache.containsKey(key)) {
            Map<String, Schema.DescribeFieldResult> fields = new Map<String, Schema.DescribeFieldResult>();
            for (Schema.SObjectField token : describeObject(objectApiName).fields.getMap().values()) {
                Schema.DescribeFieldResult field = token.getDescribe();
                if (field.isAccessible()) {
                    fields.put(field.getName().toLowerCase(), field);
                }
            }
            fieldCache.put(key, fields);
        }
        return fieldCache.get(key);
    }

    /**
     * Whether the importer can convert CSV text into this field's type.
     * @param field The field.
     * @return True when supported.
     */
    public static Boolean isSupported(Schema.DescribeFieldResult field) {
        return SUPPORTED_TYPES.contains(field.getType()) && !field.isCalculated();
    }

    /**
     * Whether a field can be searched with a list of text values (used to find parents and existing records).
     * @param field The field.
     * @return True when the field is filterable and text-like.
     */
    public static Boolean isTextMatchable(Schema.DescribeFieldResult field) {
        return field.isFilterable() && TEXT_MATCH_TYPES.contains(field.getType());
    }

    /**
     * Whether a field identifies records well enough to match existing ones.
     * @param field The field.
     * @return True for Id, External ID, unique and ID-lookup fields.
     */
    public static Boolean isMatchable(Schema.DescribeFieldResult field) {
        return field.getName() == ID_FIELD || field.isExternalId() || field.isUnique() || field.isIdLookup();
    }

    private static Boolean isImportable(Schema.DescribeSObjectResult describe) {
        if (!describe.isAccessible() || describe.isCustomSetting() || describe.isDeprecatedAndHidden()) {
            return false;
        }
        if (!describe.isCreateable() && !describe.isUpdateable() && !describe.isDeletable()) {
            return false;
        }
        String name = describe.getName().toLowerCase();
        for (String suffix : EXCLUDED_SUFFIXES) {
            if (name.endsWith(suffix)) {
                return false;
            }
        }
        return true;
    }

    private static Map<String, Schema.SObjectType> globalDescribe() {
        if (globalDescribeCache == null) {
            globalDescribeCache = Schema.getGlobalDescribe();
        }
        return globalDescribeCache;
    }
}
