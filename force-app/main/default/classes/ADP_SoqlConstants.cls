/**
 * Fixed values shared by all of SOQL Studio's query-building classes.
 *
 * Why it exists: keeping limits, name patterns and the list of allowed date words in
 * one place means no class has to repeat them (and nobody has to hunt for them).
 */
public with sharing class ADP_SoqlConstants {

    /** Not meant to be created; this class only holds values. */
    private ADP_SoqlConstants() {
    }

    // ---------------------------------------------------------------------------
    // Limits (Salesforce's own limits, plus one safety limit of ours)
    // ---------------------------------------------------------------------------

    /** Salesforce allows going at most 5 relationships "up" from a record (Account.Owner.Manager...). */
    public static final Integer MAX_PARENT_LEVELS = 5;

    /** Salesforce allows at most 20 child queries inside one query. */
    public static final Integer MAX_CHILD_QUERIES = 20;

    /** Our own safety limit on how deeply filter groups may sit inside each other. */
    public static final Integer MAX_FILTER_NESTING = 10;

    // ---------------------------------------------------------------------------
    // Messages used by more than one class
    // ---------------------------------------------------------------------------

    /** Shown when a filter row has no field or no comparison yet. */
    public static final String UNFINISHED_FILTER_MESSAGE = 'A filter is unfinished. Complete it or remove it.';

    // ---------------------------------------------------------------------------
    // Text patterns (only plain letters, digits and underscores are ever accepted as names)
    // ---------------------------------------------------------------------------

    /** A single object, field or relationship name, such as Account or Custom_Field__c. */
    public static final String NAME_PATTERN = '[A-Za-z][A-Za-z0-9_]*';

    /** A field name that may walk through parents, such as Owner.Manager.Name. */
    public static final String FIELD_PATH_PATTERN = NAME_PATTERN + '(\\.' + NAME_PATTERN + ')*';

    /** A calendar date written as 2026-11-16. */
    public static final String DATE_PATTERN = '\\d{4}-\\d{2}-\\d{2}';

    /** A date and time written as 2026-11-16T10:30:00Z (time zone required). */
    public static final String DATETIME_PATTERN =
        '\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\.\\d{1,3})?(Z|[+-]\\d{2}:\\d{2})';

    // ---------------------------------------------------------------------------
    // Date words Salesforce understands (the date picker offers exactly these)
    // ---------------------------------------------------------------------------

    /** Date words that stand alone, such as TODAY or LAST_MONTH. */
    public static final Set<String> DATE_LITERALS = new Set<String>{
        'YESTERDAY', 'TODAY', 'TOMORROW',
        'LAST_WEEK', 'THIS_WEEK', 'NEXT_WEEK',
        'LAST_MONTH', 'THIS_MONTH', 'NEXT_MONTH',
        'LAST_90_DAYS', 'NEXT_90_DAYS',
        'LAST_QUARTER', 'THIS_QUARTER', 'NEXT_QUARTER',
        'LAST_YEAR', 'THIS_YEAR', 'NEXT_YEAR',
        'LAST_FISCAL_QUARTER', 'THIS_FISCAL_QUARTER', 'NEXT_FISCAL_QUARTER',
        'LAST_FISCAL_YEAR', 'THIS_FISCAL_YEAR', 'NEXT_FISCAL_YEAR'
    };

    /** Date words that need a number after them, such as LAST_N_DAYS:30. */
    public static final Set<String> NUMBERED_DATE_LITERALS = new Set<String>{
        'LAST_N_DAYS', 'NEXT_N_DAYS', 'N_DAYS_AGO',
        'LAST_N_WEEKS', 'NEXT_N_WEEKS', 'N_WEEKS_AGO',
        'LAST_N_MONTHS', 'NEXT_N_MONTHS', 'N_MONTHS_AGO',
        'LAST_N_QUARTERS', 'NEXT_N_QUARTERS', 'N_QUARTERS_AGO',
        'LAST_N_YEARS', 'NEXT_N_YEARS', 'N_YEARS_AGO',
        'LAST_N_FISCAL_QUARTERS', 'NEXT_N_FISCAL_QUARTERS', 'N_FISCAL_QUARTERS_AGO',
        'LAST_N_FISCAL_YEARS', 'NEXT_N_FISCAL_YEARS', 'N_FISCAL_YEARS_AGO'
    };
}