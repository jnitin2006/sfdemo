/**
 * Safety check for names (objects, fields, relationships) before they go into a query.
 *
 * Why it exists: SOQL Studio picks names from lists, but the saved JSON could still be
 * changed by someone. Only plain names (letters, digits, underscores, dots between
 * parent levels) are ever allowed into a query, so nothing sneaky can be slipped in.
 * This check is about safety only; whether the name really exists is checked later
 * against the org's own metadata.
 *
 * !Tested-By: ADP_SoqlIdentifiersTest
 */
public with sharing class ADP_SoqlIdentifiers {

    /**
     * Checks a single name, such as Account or Industry.
     * @param value The name to check.
     * @param description What the name is, used in the message (for example "object").
     * @return The same name, when it is acceptable.
     * @throws ADP_SoqlException when the name is empty or not a plain name.
     */
    public static String requireName(String value, String description) {
        if (String.isBlank(value) || !Pattern.matches(ADP_SoqlConstants.NAME_PATTERN, value)) {
            throw new ADP_SoqlException(
                'The ' + description + ' is missing or not valid. Pick it again from the list in SOQL Studio.'
            );
        }
        return value;
    }

    /**
     * Checks a field name that may walk through parents, such as Owner.Manager.Name.
     * @param value The field path to check.
     * @param description What the field is for, used in the message (for example "field to show").
     * @return The same path, when it is acceptable.
     * @throws ADP_SoqlException when the path is empty, not plain, or goes too many levels up.
     */
    public static String requireFieldPath(String value, String description) {
        if (String.isBlank(value) || !Pattern.matches(ADP_SoqlConstants.FIELD_PATH_PATTERN, value)) {
            throw new ADP_SoqlException(
                'The ' + description + ' is missing or not valid. Pick it again from the list in SOQL Studio.'
            );
        }
        if (value.countMatches('.') > ADP_SoqlConstants.MAX_PARENT_LEVELS) {
            throw new ADP_SoqlException(
                'The ' + description + ' goes more than ' + ADP_SoqlConstants.MAX_PARENT_LEVELS
                + ' levels up through parent records. Salesforce allows at most '
                + ADP_SoqlConstants.MAX_PARENT_LEVELS + '. Pick a field that is closer.'
            );
        }
        return value;
    }
}