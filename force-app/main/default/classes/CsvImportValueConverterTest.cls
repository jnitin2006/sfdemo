@IsTest
private class CsvImportValueConverterTest {

    private static final CsvImportValueConverter ISO = new CsvImportValueConverter(null);

    private static Schema.DescribeFieldResult field(Schema.SObjectField token) {
        return token.getDescribe();
    }

    private static void assertInvalid(CsvImportValueConverter converter, String value, Schema.SObjectField token) {
        try {
            converter.convert(value, field(token));
            Assert.fail('Expected "' + value + '" to be rejected for ' + token);
        } catch (CsvImportException expected) {
            Assert.isTrue(expected.getMessage().startsWith(field(token).getLabel()), 'The message should name the field: ' + expected.getMessage());
        }
    }

    @IsTest
    static void blankCellsBecomeNull() {
        Assert.isNull(ISO.convert('   ', field(Account.Name)));
        Assert.isNull(ISO.convert(null, field(Account.AnnualRevenue)));
    }

    @IsTest
    static void convertsBooleans() {
        Assert.areEqual(true, ISO.convert('Yes', field(Contact.HasOptedOutOfEmail)));
        Assert.areEqual(false, ISO.convert('0', field(Contact.HasOptedOutOfEmail)));
        assertInvalid(ISO, 'maybe', Contact.HasOptedOutOfEmail);
    }

    @IsTest
    static void convertsNumbers() {
        Assert.areEqual(1200, ISO.convert('1,200', field(Account.NumberOfEmployees)));
        Assert.areEqual(1000.50, ISO.convert('$1,000.50', field(Account.AnnualRevenue)));
        Assert.areEqual(25, ISO.convert('25%', field(Opportunity.Probability)));
        assertInvalid(ISO, '1.5', Account.NumberOfEmployees);
        assertInvalid(ISO, 'lots', Account.AnnualRevenue);
    }

    @IsTest
    static void convertsDatesInEveryFormat() {
        Date expected = Date.newInstance(2026, 1, 31);
        Assert.areEqual(expected, ISO.convert('2026-01-31', field(Contact.Birthdate)));
        Assert.areEqual(expected, ISO.convert('2026-01-31T00:00:00Z', field(Contact.Birthdate)), 'A time after an ISO date is ignored');
        Assert.areEqual(expected, new CsvImportValueConverter(CsvImportValueConverter.FORMAT_US).convert('01/31/2026', field(Contact.Birthdate)));
        Assert.areEqual(expected, new CsvImportValueConverter(CsvImportValueConverter.FORMAT_EU).convert('31/01/2026', field(Contact.Birthdate)));
        Assert.areEqual(expected, new CsvImportValueConverter(CsvImportValueConverter.FORMAT_EU_DOT).convert('31.01.2026', field(Contact.Birthdate)));
    }

    @IsTest
    static void rejectsImpossibleDates() {
        assertInvalid(ISO, '2026-02-30', Contact.Birthdate);
        assertInvalid(ISO, '26-01-31', Contact.Birthdate);
        assertInvalid(ISO, '2026-01', Contact.Birthdate);
        assertInvalid(ISO, '2026-xx-31', Contact.Birthdate);
    }

    @IsTest
    static void convertsDatetimes() {
        Assert.areEqual(Datetime.newInstanceGmt(2026, 1, 31, 9, 30, 0), ISO.convert('2026-01-31T09:30:00Z', field(Event.ActivityDateTime)));
        Assert.areEqual(Datetime.newInstance(2026, 1, 31, 13, 45, 0), ISO.convert('2026-01-31 13:45', field(Event.ActivityDateTime)));
        Assert.areEqual(Datetime.newInstance(2026, 1, 31, 0, 0, 0), ISO.convert('2026-01-31', field(Event.ActivityDateTime)));
        assertInvalid(ISO, '2026-01-31Tlate', Event.ActivityDateTime);
        assertInvalid(ISO, '2026-01-31 25:00', Event.ActivityDateTime);
    }

    @IsTest
    static void convertsTimes() {
        Schema.DescribeFieldResult mondayStart = field(BusinessHours.MondayStartTime);
        Assert.areEqual(Time.newInstance(13, 45, 0, 0), ISO.convert('13:45', mondayStart));
        Assert.areEqual(Time.newInstance(13, 45, 30, 500), ISO.convert('13:45:30.5', mondayStart));
        assertInvalid(ISO, '24:00', BusinessHours.MondayStartTime);
        assertInvalid(ISO, '1:2:3:4', BusinessHours.MondayStartTime);
        assertInvalid(ISO, 'noon:00', BusinessHours.MondayStartTime);
    }

    @IsTest
    static void convertsIdsForTheRightObject() {
        Id accountId = CsvImportTestData.fakeId(Account.SObjectType);
        Assert.areEqual(accountId, ISO.convert(accountId, field(Contact.AccountId)));
        assertInvalid(ISO, CsvImportTestData.fakeId(Contact.SObjectType), Contact.AccountId);
        assertInvalid(ISO, 'not-an-id', Contact.AccountId);
    }

    @IsTest
    static void checksTextLength() {
        Assert.areEqual('Acme', ISO.convert(' Acme ', field(Account.Name)));
        assertInvalid(ISO, 'x'.repeat(256), Account.Name);
    }

    @IsTest
    static void rejectsUnknownDateFormat() {
        try {
            new CsvImportValueConverter('yyyy/dd/MM');
            Assert.fail('Expected an unsupported date format to be rejected');
        } catch (CsvImportException expected) {
            Assert.isTrue(expected.getMessage().contains('yyyy/dd/MM'), expected.getMessage());
        }
    }
}
