/**
 * Works out what the Preview tab shows: the finished query and a few example records. Counting is a separate step (count), because counting a very large object can be slow.
 *
 * Why it exists: Preview and Check share the same steps as saving (check the recipe, build the query, try it),
 * but they save nothing. Keeping those steps here means the screen and the save button can never disagree
 * about what is valid.
 *
 * !Tested-By: ADP_SoqlPreviewServiceTest
 */
public with sharing class ADP_SoqlPreviewService {

    private static final Integer SAMPLE_SIZE = 5;

    /** What a preview found. */
    public class PreviewResult {
        public String generatedSoql;
        public List<SObject> sampleRecords = new List<SObject>();
        public List<String> warnings = new List<String>();
    }

    /**
     * Checks the recipe, builds the query, and tries it.
     * @param criteria The recipe to preview.
     * @return The query, a few examples, and any warnings.
     * @throws ADP_SoqlException when the recipe fails a check or Salesforce refuses the query.
     */
    public static PreviewResult preview(ADP_SoqlCriteria criteria) {
        ADP_SoqlValidator.validate(criteria);

        PreviewResult result = new PreviewResult();
        result.generatedSoql = ADP_SoqlGenerator.generate(criteria);
        result.sampleRecords = ADP_SoqlDryRunner.sampleRecords(result.generatedSoql, SAMPLE_SIZE);

        if (result.sampleRecords.isEmpty()) {
            result.warnings.add('The query finds no records right now. Check the filters if you expected results.');
        }
        return result;
    }

    /**
     * Counts the records a recipe matches. This is its own step so that nothing else (Check, Save) has to wait for it.
     * @param criteria The recipe to count.
     * @return The number of matching records, or null when it could not be counted (for example the query is too large to count quickly).
     * @throws ADP_SoqlException when the recipe fails a check.
     */
    public static Integer count(ADP_SoqlCriteria criteria) {
        ADP_SoqlValidator.validate(criteria);
        return ADP_SoqlDryRunner.countRecordsOrNull(ADP_SoqlGenerator.generateCount(criteria));
    }
}