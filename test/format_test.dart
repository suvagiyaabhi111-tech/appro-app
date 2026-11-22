import 'package:appro/logic/format.dart';
import 'package:appro/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Indian digit grouping', () {
    expect(groupIndian(0), '0');
    expect(groupIndian(999), '999');
    expect(groupIndian(1000), '1,000');
    expect(groupIndian(125000), '1,25,000');
    expect(groupIndian(10000000), '1,00,00,000');
    expect(groupIndian(-125000), '-1,25,000');
  });

  test('rupees from paise', () {
    expect(rupees(125600), '₹1,256');
    expect(rupees(1250), '₹12.50');
    expect(rupees(0), '₹0');
    expect(rupees(12500000), '₹1,25,000');
    expect(rupees(-20000), '−₹200');
  });

  test('typed rupees to paise', () {
    expect(parseRupees('1,256'), 125600);
    expect(parseRupees('₹ 12.5'), 1250);
    expect(parseRupees('12.05'), 1205);
    expect(parseRupees('0'), 0);
    expect(parseRupees(''), isNull);
    expect(parseRupees('12.345'), isNull);
    expect(parseRupees('abc'), isNull);
    expect(rupeesForInput(1250), '12.50');
    expect(rupeesForInput(1200), '12');
  });

  test('numbers without trailing zeros', () {
    expect(trimNumber(10), '10');
    expect(trimNumber(10.5), '10.5');
    expect(trimNumber(8.75), '8.75');
    expect(trimNumber(33.3333), '33.33');
    expect(trimNumber(1500), '1,500');
    expect(trimNumber(-5), '−5');
    expect(trimNumber(-0.001), '0');
    expect(parseDecimal('12.5'), 12.5);
    expect(parseDecimal('1,000'), 1000);
    expect(parseDecimal('.5'), 0.5);
    expect(parseDecimal('1.2.3'), isNull);
    expect(parseCount('120'), 120);
    expect(parseCount('12.5'), isNull);
  });

  test('quantities with units in both languages', () {
    expect(quantity(15, MaterialUnit.kg, AppLanguage.en), '15 kg');
    expect(quantity(400, MaterialUnit.piece, AppLanguage.en), '400 pcs');
    expect(quantity(1, MaterialUnit.piece, AppLanguage.en), '1 pc');
    expect(quantity(17, MaterialUnit.sheet, AppLanguage.en), '17 sheets');
    expect(quantity(1, MaterialUnit.sheet, AppLanguage.en), '1 sheet');
    expect(quantity(400, MaterialUnit.piece, AppLanguage.gu), '400 નંગ');
    expect(quantity(17, MaterialUnit.sheet, AppLanguage.gu), '17 શીટ');
  });

  test('dates in both languages', () {
    final d = DateTime(2026, 11, 23, 16, 10);
    expect(shortDate(d, AppLanguage.en), '23 Nov');
    expect(shortDate(d, AppLanguage.gu), '23 નવે.');
    expect(fullDate(d, AppLanguage.en), '23 Nov 2026');
    expect(weekdayDate(d, AppLanguage.en), 'Mon 23 Nov');
    expect(weekdayDate(d, AppLanguage.gu), 'સોમ, 23 નવે.');
    expect(clockTime(d), '4:10 PM');
    expect(clockTime(DateTime(2026, 1, 1, 0, 5)), '12:05 AM');
    expect(clockTime(DateTime(2026, 1, 1, 12, 0)), '12:00 PM');
  });

  test('mobile numbers', () {
    expect(normaliseMobile('98000 00001'), '9800000001');
    expect(normaliseMobile('+91 98000-00001'), '9800000001');
    expect(normaliseMobile('09800000001'), '9800000001');
    expect(normaliseMobile('12345'), isNull);
    expect(displayMobile('9800000001'), '98000 00001');
    expect(isValidPin('0420'), isTrue);
    expect(isValidPin('42'), isFalse);
  });
}
