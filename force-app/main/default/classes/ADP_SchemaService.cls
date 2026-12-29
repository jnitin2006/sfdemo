/**
 * Looks up facts about the org's objects, fields and relationships.
 *
 * Why it exists: the checks and (later) SOQL Studio's pick-lists all need to ask "does this
 * object exist, can this person see it, does this field exist, where does this relationship
 * lead?". This class is the one place that asks Salesforce, and it remembers the answers for the
 * rest of the transaction because these look-ups are slow.
 *
 * Everything returned here already respects what the current user is allowed to see.
 *
 * !Tested-By: ADP_SchemaServiceTest
 */
public with sharing class ADP_SchemaService {

    /** A field that was found, together with the object it really lives on. */
    public class FieldInfo {
        public String fieldPath;
        public Schema.DescribeFieldResult field;
        public Schema.DescribeSObjectResult owningObject;
    }

    private static final Map<String, Schema.DescribeSObjectResult> OBJECT_CACHE =
        new Map<String, Schema.DescribeSObjectResult>();
    private static final Map<String, Map<String, Schema.SObjectField>> FIELD_MAP_CACHE =
        new Map<String, Map<String, Schema.SObjectField>>();
    private static final Map<String, Map<String, Schema.DescribeFieldResult>> RELATIONSHIP_CACHE =
        new Map<String, Map<String, Schema.DescribeFieldResult>>();

    /**
     * Finds an object the current user can see and query.
     * @param objectName The API name, such as Account.
     * @return The object's description.
     * @throws ADP_SoqlException when the object does not exist or the user cannot query it.
     */
    public static Schema.DescribeSObjectResult getObject(String objectName) {
        if (String.isBlank(objectName)) {
            throw new ADP_SoqlException('Pick an object first.');
        }
        String cacheKey = objectName.toLowerCase();
        Schema.DescribeSObjectResult found = OBJECT_CACHE.get(cacheKey);
        if (found == null) {
            try {
                found = Schema.describeSObjects(new List<String>{ objectName })[0];
            } catch (Exception error) {
                throw new ADP_SoqlException(
                    'The object ' + objectName + ' was not found in this org. Pick it again from the list.'
                );
            }
            OBJECT_CACHE.put(cacheKey, found);
        }
        if (!found.isAccessible() || !found.isQueryable()) {
            throw new ADP_SoqlException(
                'You do not have access to read the object ' + objectName + ', or it cannot be queried. Pick another object.'
            );
        }
        return found;
    }

    /**
     * Finds a field, walking through parent records if the path has dots (for example Owner.Name).
     * When a relationship can point to several kinds of record (such as Case Owner), each kind is tried in turn.
     * @param startObject The object the path starts from.
     * @param fieldPath The field or parent path.
     * @return The field and the object it lives on.
     * @throws ADP_SoqlException when any part of the path does not exist or is not visible to the user.
     */
    public static FieldInfo resolveField(Schema.DescribeSObjectResult startObject, String fieldPath) {
        FieldInfo found = resolveSegments(startObject, fieldPath.split('\\.'), 0, fieldPath);
        if (found == null) {
            throw new ADP_SoqlException(
                'The field ' + fieldPath + ' was not found on ' + startObject.getName()
                + ', or you do not have access to it. Pick it again from the list.'
            );
        }
        return found;
    }

    /**
     * Finds the child object behind a child list (for example Contacts on Account leads to Contact).
     * @param parentObject The parent object.
     * @param relationshipName The child list name as Salesforce calls it.
     * @return The child object's description.
     * @throws ADP_SoqlException when the child list does not exist or the child object cannot be read.
     */
    public static Schema.DescribeSObjectResult getChildObject(
        Schema.DescribeSObjectResult parentObject, String relationshipName
    ) {
        for (Schema.ChildRelationship child : parentObject.getChildRelationships()) {
            if (String.isNotBlank(child.getRelationshipName())
                && child.getRelationshipName().equalsIgnoreCase(relationshipName)) {
                return getObject(child.getChildSObject().getDescribe().getName());
            }
        }
        throw new ADP_SoqlException(
            'The child list ' + relationshipName + ' does not exist on ' + parentObject.getName() + '. Pick it again from the list.'
        );
    }

    // ---------------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------------

    /** Follows the path one piece at a time; returns null when it cannot be followed. */
    private static FieldInfo resolveSegments(
        Schema.DescribeSObjectResult current, List<String> segments, Integer index, String fullPath
    ) {
        String segment = segments[index];

        if (index == segments.size() - 1) {
            Schema.SObjectField token = fieldMap(current).get(segment.toLowerCase());
            if (token == null) {
                return null;
            }
            Schema.DescribeFieldResult describe = token.getDescribe();
            if (!describe.isAccessible()) {
                return null;
            }
            FieldInfo info = new FieldInfo();
            info.fieldPath = fullPath;
            info.field = describe;
            info.owningObject = current;
            return info;
        }

        Schema.DescribeFieldResult relationship = relationshipFields(current).get(segment.toLowerCase());
        if (relationship == null) {
            return null;
        }
        for (Schema.SObjectType target : relationship.getReferenceTo()) {
            Schema.DescribeSObjectResult targetObject = target.getDescribe();
            if (!targetObject.isAccessible()) {
                continue;
            }
            FieldInfo found = resolveSegments(targetObject, segments, index + 1, fullPath);
            if (found != null) {
                return found;
            }
        }
        return null;
    }

    /**
     * Gets the fields of an object, remembered for the rest of the transaction.
     * @param objectDescribe The object.
     * @return Field name (lower case) to field.
     */
    public static Map<String, Schema.SObjectField> fieldMap(Schema.DescribeSObjectResult objectDescribe) {
        String cacheKey = objectDescribe.getName().toLowerCase();
        Map<String, Schema.SObjectField> fields = FIELD_MAP_CACHE.get(cacheKey);
        if (fields == null) {
            fields = objectDescribe.fields.getMap();
            FIELD_MAP_CACHE.put(cacheKey, fields);
        }
        return fields;
    }

    /** Builds (once per object) a list of relationship name to the field that holds the link. */
    private static Map<String, Schema.DescribeFieldResult> relationshipFields(Schema.DescribeSObjectResult objectDescribe) {
        String cacheKey = objectDescribe.getName().toLowerCase();
        Map<String, Schema.DescribeFieldResult> relationships = RELATIONSHIP_CACHE.get(cacheKey);
        if (relationships == null) {
            relationships = new Map<String, Schema.DescribeFieldResult>();
            for (Schema.SObjectField token : fieldMap(objectDescribe).values()) {
                Schema.DescribeFieldResult describe = token.getDescribe();
                if (String.isNotBlank(describe.getRelationshipName())) {
                    relationships.put(describe.getRelationshipName().toLowerCase(), describe);
                }
            }
            RELATIONSHIP_CACHE.put(cacheKey, relationships);
        }
        return relationships;
    }
}