/**
 * Turns the text of a CSV cell into the value a field expects (CRM-TEST-005).
 *
 * Supported: text, picklists (multi-select values separated by semicolons), true/false, whole and decimal numbers
 * (thousands commas, currency symbols and a trailing % are ignored), dates, date-times and times.
 * Dates follow the format chosen on screen; date-times also accept ISO 8601 (for example 2026-01-31T09:30:00Z).
 * Date-times without a time zone are read in the running user's time zone.
 * Anything that cannot be converted raises a CsvImportException that names the field and the value.
 */
public with sharing class CsvImportValueConverter {

    public static final String FORMAT_ISO = 'yyyy-MM-dd';
    public static final String FORMAT_US = 'MM/dd/yyyy';
    public static final String FORMAT_EU = 'dd/MM/yyyy';
    public static final String FORMAT_EU_DOT = 'dd.MM.yyyy';

    private static final Set<String> FORMATS = new Set<String>{ FORMAT_ISO, FORMAT_US, FORMAT_EU, FORMAT_EU_DOT };
    private static final Set<String> TRUE_VALUES = new Set<String>{ 'true', 'yes', 'y', '1' };
    private static final Set<String> FALSE_VALUES = new Set<String>{ 'false', 'no', 'n', '0' };
    private static final Integer ISO_DATE_LENGTH = 10;
    private static final Integer SHOWN_VALUE_LENGTH = 60;

    private final String dateFormat;

    /**
     * @param dateFormat One of the FORMAT_ constants; blank means ISO (yyyy-MM-dd).
     */
    public CsvImportValueConverter(String dateFormat) {
        this.dateFormat = String.isBlank(dateFormat) ? FORMAT_ISO : dateFormat;
        if (!FORMATS.contains(this.dateFormat)) {
            throw new CsvImportException('The date format "' + dateFormat + '" is not supported.');
        }
    }

    /**
     * Converts one cell.
     * @param raw The cell text.
     * @param field The field it goes into.
     * @return The converted value, or null for a blank cell.
     */
    public Object convert(String raw, Schema.DescribeFieldResult field) {
        String value = raw == null ? '' : raw.trim();
        if (value == '') {
            return null;
        }
        switch on field.getType() {
            when BOOLEAN {
                return toBoolean(value, field);
            }
            when INTEGER {
                return toDecimal(value, field).intValue();
            }
            when LONG {
                return toDecimal(value, field).longValue();
            }
            when DOUBLE, CURRENCY, PERCENT {
                return toDecimal(value, field);
            }
            when DATE {
                return toDate(value, field);
            }
            when DATETIME {
                return toDatetime(value, field);
            }
            when TIME {
                return toTime(value, field);
            }
            when ID, REFERENCE {
                return toId(value, field);
            }
            when else {
                Integer maxLength = field.getLength();
                if (maxLength != null && maxLength > 0 && value.length() > maxLength) {
                    throw new CsvImportException(field.getLabel() + ' can hold at most ' + maxLength + ' characters, but the value has ' + value.length() + '.');
                }
                return value;
            }
        }
    }

    private Boolean toBoolean(String value, Schema.DescribeFieldResult field) {
        String lower = value.toLowerCase();
        if (TRUE_VALUES.contains(lower)) {
            return true;
        }
        if (FALSE_VALUES.contains(lower)) {
            return false;
        }
        throw invalid(field, value, 'true/false (or yes/no, 1/0)');
    }

    private Decimal toDecimal(String value, Schema.DescribeFieldResult field) {
        String cleaned = value.replace(',', '').replace(' ', '').removeEnd('%').replaceAll('^[$€£¥]', '');
        try {
            Decimal result = Decimal.valueOf(cleaned);
            Boolean wholeNumber = field.getType() == Schema.DisplayType.INTEGER || field.getType() == Schema.DisplayType.LONG;
            if (wholeNumber && result != result.round(System.RoundingMode.DOWN)) {
                throw invalid(field, value, 'a whole number');
            }
            return result;
        } catch (TypeException notANumber) {
            throw invalid(field, value, 'a number');
        }
    }

    private Date toDate(String value, Schema.DescribeFieldResult field) {
        String datePart = dateFormat == FORMAT_ISO && value.length() > ISO_DATE_LENGTH ? value.left(ISO_DATE_LENGTH) : value;
        Date result = parseDate(datePart);
        if (result == null) {
            throw invalid(field, value, 'a date in ' + dateFormat + ' format');
        }
        return result;
    }

    private Datetime toDatetime(String value, Schema.DescribeFieldResult field) {
        if (value.contains('T')) {
            try {
                return (Datetime) JSON.deserialize('"' + value.replace('"', '') + '"', Datetime.class);
            } catch (Exception notIso) {
                throw invalid(field, value, 'an ISO 8601 date-time');
            }
        }
        List<String> parts = value.split(' ', 2);
        Date datePart = parseDate(parts[0]);
        Time timePart = parts.size() > 1 ? parseTime(parts[1].trim()) : Time.newInstance(0, 0, 0, 0);
        if (datePart == null || timePart == null) {
            throw invalid(field, value, 'a date-time like ' + dateFormat + ' HH:mm:ss');
        }
        return Datetime.newInstance(datePart, timePart);
    }

    private Time toTime(String value, Schema.DescribeFieldResult field) {
        Time result = parseTime(value);
        if (result == null) {
            throw invalid(field, value, 'a time like HH:mm or HH:mm:ss');
        }
        return result;
    }

    private Id toId(String value, Schema.DescribeFieldResult field) {
        Id result;
        try {
            result = Id.valueOf(value);
        } catch (Exception notAnId) {
            throw invalid(field, value, 'a record Id');
        }
        if (field.getType() == Schema.DisplayType.REFERENCE && !field.getReferenceTo().contains(result.getSObjectType())) {
            throw invalid(field, value, 'the Id of a record it can point to');
        }
        return result;
    }

    /** Returns null when the text is not a real date in the chosen format. */
    private Date parseDate(String value) {
        List<String> parts = value.split('[-/.]');
        if (parts.size() != 3) {
            return null;
        }
        Integer year, month, day;
        try {
            if (dateFormat == FORMAT_ISO) {
                year = Integer.valueOf(parts[0]);
                month = Integer.valueOf(parts[1]);
                day = Integer.valueOf(parts[2]);
            } else if (dateFormat == FORMAT_US) {
                month = Integer.valueOf(parts[0]);
                day = Integer.valueOf(parts[1]);
                year = Integer.valueOf(parts[2]);
            } else {
                day = Integer.valueOf(parts[0]);
                month = Integer.valueOf(parts[1]);
                year = Integer.valueOf(parts[2]);
            }
        } catch (TypeException notNumbers) {
            return null;
        }
        if (year < 1000 || month < 1 || month > 12 || day < 1 || day > Date.daysInMonth(year, month)) {
            return null;
        }
        return Date.newInstance(year, month, day);
    }

    /** Returns null when the text is not a valid 24-hour time (HH:mm, HH:mm:ss or HH:mm:ss.SSS). */
    private static Time parseTime(String value) {
        List<String> parts = value.split(':');
        if (parts.size() < 2 || parts.size() > 3) {
            return null;
        }
        try {
            Integer hours = Integer.valueOf(parts[0]);
            Integer minutes = Integer.valueOf(parts[1]);
            Integer seconds = 0;
            Integer millis = 0;
            if (parts.size() == 3) {
                List<String> secondParts = parts[2].split('\\.');
                seconds = Integer.valueOf(secondParts[0]);
                millis = secondParts.size() > 1 ? Integer.valueOf(secondParts[1].left(3).rightPad(3, '0')) : 0;
            }
            if (hours < 0 || hours > 23 || minutes < 0 || minutes > 59 || seconds < 0 || seconds > 59) {
                return null;
            }
            return Time.newInstance(hours, minutes, seconds, millis);
        } catch (TypeException notNumbers) {
            return null;
        }
    }

    private static CsvImportException invalid(Schema.DescribeFieldResult field, String value, String expected) {
        return new CsvImportException(field.getLabel() + ': "' + value.abbreviate(SHOWN_VALUE_LENGTH) + '" is not ' + expected + '.');
    }
}
