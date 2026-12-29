/**
 * Tries a query for real, but asks for only a few records (or just counts them).
 *
 * Why it exists: our own checks cannot know everything Salesforce will accept. Running the
 * query with LIMIT 1 is the final safety net. It also tells us whether the query finds anything
 * right now, which is useful for a gentle warning.
 *
 * The LIMIT is added here only; it is never part of the saved query. Every query runs as the current
 * person, so it also proves they can read the objects and fields involved.
 *
 * !Tested-By: ADP_SoqlDryRunnerTest
 */
public with sharing class ADP_SoqlDryRunner {

    /**
     * Runs the query with a limit of one record.
     * @param soql The finished query, without any LIMIT.
     * @return True when at least one record was found; false when the query is fine but found nothing.
     * @throws ADP_SoqlException when Salesforce refuses to run the query.
     */
    public static Boolean hasRecords(String soql) {
        return !sampleRecords(soql, 1).isEmpty();
    }

    /**
     * Runs the query for real, but asks for only a few records.
     * @param soql The finished query, without any LIMIT.
     * @param sampleSize How many records to ask for (at least 1).
     * @return Up to that many records (empty when the query finds nothing).
     * @throws ADP_SoqlException when Salesforce refuses to run the query.
     */
    public static List<SObject> sampleRecords(String soql, Integer sampleSize) {
        try {
            return Database.query(soql + ' LIMIT ' + Math.max(1, sampleSize), AccessLevel.USER_MODE);
        } catch (Exception error) {
            throw new ADP_SoqlException(
                'Salesforce could not run this query: ' + error.getMessage()
                + ' Check the fields, filters and sort order, then try again.'
            );
        }
    }

    /**
     * Counts the records a "SELECT COUNT() ..." query finds.
     * @param countSoql A count query built by ADP_SoqlGenerator.generateCount().
     * @return The number of records, or null when the count could not be worked out (for example a very large
     *         object that takes too long to count). A missing count never stops a save.
     */
    public static Integer countRecordsOrNull(String countSoql) {
        try {
            return Database.countQueryWithBinds(countSoql, new Map<String, Object>(), AccessLevel.USER_MODE);
        } catch (Exception error) {
            return null;
        }
    }
}