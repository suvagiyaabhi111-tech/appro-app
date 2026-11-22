import '../models/models.dart';

/// Groups digits the Indian way: 1,25,000.
String groupIndian(int value) {
  final negative = value < 0;
  final digits = value.abs().toString();
  if (digits.length <= 3) return negative ? '-$digits' : digits;
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  final grouped = '${parts.join(',')},$last3';
  return negative ? '-$grouped' : grouped;
}

/// A count of pieces, grouped the Indian way.
String count(int value) => groupIndian(value);

/// Rupees from paise: ₹1,256 or ₹12.50. Negative amounts show as −₹200.
String rupees(int paise) {
  final negative = paise < 0;
  final abs = paise.abs();
  final whole = abs ~/ 100;
  final fraction = abs % 100;
  final text = fraction == 0 ? groupIndian(whole) : '${groupIndian(whole)}.${fraction.toString().padLeft(2, '0')}';
  return negative ? '−₹$text' : '₹$text';
}

/// Rupees typed by a person ("1,256", "12.5", "₹ 40") to paise.
/// Returns null when the text isn't a valid amount.
int? parseRupees(String text) {
  final cleaned = text.replaceAll(RegExp(r'[₹,\s]'), '');
  if (cleaned.isEmpty) return null;
  final match = RegExp(r'^(\d+)(?:\.(\d{0,2}))?$').firstMatch(cleaned);
  if (match == null) return null;
  final whole = int.parse(match.group(1)!);
  final fractionText = (match.group(2) ?? '').padRight(2, '0');
  final fraction = fractionText.isEmpty ? 0 : int.parse(fractionText);
  return whole * 100 + fraction;
}

/// Rupees for an input field: 12 or 12.50, without the ₹ sign or grouping.
String rupeesForInput(int paise) {
  final whole = paise ~/ 100;
  final fraction = paise % 100;
  return fraction == 0 ? '$whole' : '$whole.${fraction.toString().padLeft(2, '0')}';
}

/// A decimal number without trailing zeros: 10, 10.5, 8.75. Whole parts are
/// grouped the Indian way.
String trimNumber(double value, {int decimals = 2}) {
  final negative = value < 0;
  final fixed = value.abs().toStringAsFixed(decimals);
  final dot = fixed.indexOf('.');
  final whole = int.parse(dot < 0 ? fixed : fixed.substring(0, dot));
  var fraction = dot < 0 ? '' : fixed.substring(dot + 1);
  while (fraction.endsWith('0')) {
    fraction = fraction.substring(0, fraction.length - 1);
  }
  final text = fraction.isEmpty ? groupIndian(whole) : '${groupIndian(whole)}.$fraction';
  if (negative && text != '0') return '−$text';
  return text;
}

/// A number typed by a person ("12.5", "1,000") as a double, or null.
double? parseDecimal(String text) {
  final cleaned = text.replaceAll(RegExp(r'[,\s]'), '');
  if (cleaned.isEmpty) return null;
  if (!RegExp(r'^\d+(\.\d*)?$|^\.\d+$').hasMatch(cleaned)) return null;
  return double.tryParse(cleaned);
}

/// A whole number typed by a person, or null.
int? parseCount(String text) {
  final cleaned = text.replaceAll(RegExp(r'[,\s]'), '');
  if (cleaned.isEmpty || !RegExp(r'^\d+$').hasMatch(cleaned)) return null;
  return int.tryParse(cleaned);
}

/// Unit word after a number.
String unitWord(MaterialUnit unit, double quantity, AppLanguage lang) {
  final one = (quantity - 1).abs() < 1e-9;
  if (lang == AppLanguage.gu) {
    switch (unit) {
      case MaterialUnit.kg:
        return 'kg';
      case MaterialUnit.sheet:
        return 'શીટ';
      case MaterialUnit.piece:
        return 'નંગ';
    }
  }
  switch (unit) {
    case MaterialUnit.kg:
      return 'kg';
    case MaterialUnit.sheet:
      return one ? 'sheet' : 'sheets';
    case MaterialUnit.piece:
      return one ? 'pc' : 'pcs';
  }
}

/// A unit name for "Pieces from 1 ___".
String unitSingular(MaterialUnit unit, AppLanguage lang) => unitWord(unit, 1, lang);

/// A quantity with its unit: 15 kg, 400 pcs, 17 sheets, 400 નંગ.
String quantity(double value, MaterialUnit unit, AppLanguage lang) {
  return '${trimNumber(value)} ${unitWord(unit, value, lang)}';
}

const _monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsGu = ['જાન્યુ.', 'ફેબ્રુ.', 'માર્ચ', 'એપ્રિલ', 'મે', 'જૂન', 'જુલાઈ', 'ઑગસ્ટ', 'સપ્ટે.', 'ઑક્ટો.', 'નવે.', 'ડિસે.'];
const _weekdaysEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _weekdaysGu = ['સોમ', 'મંગળ', 'બુધ', 'ગુરુ', 'શુક્ર', 'શનિ', 'રવિ'];

/// 20 Nov / 20 નવે.
String shortDate(DateTime date, AppLanguage lang) {
  final months = lang == AppLanguage.gu ? _monthsGu : _monthsEn;
  return '${date.day} ${months[date.month - 1]}';
}

/// 20 Nov 2026 / 20 નવે. 2026
String fullDate(DateTime date, AppLanguage lang) => '${shortDate(date, lang)} ${date.year}';

/// Mon 23 Nov / સોમ, 23 નવે.
String weekdayDate(DateTime date, AppLanguage lang) {
  if (lang == AppLanguage.gu) return '${_weekdaysGu[date.weekday - 1]}, ${shortDate(date, lang)}';
  return '${_weekdaysEn[date.weekday - 1]} ${shortDate(date, lang)}';
}

/// 4:10 PM
String clockTime(DateTime date) {
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${date.hour < 12 ? 'AM' : 'PM'}';
}

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Only the 10 digits of an Indian mobile number, or null when it isn't one.
/// Accepts +91, 0 prefixes, spaces and dashes.
String? normaliseMobile(String text) {
  var digits = text.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 12 && digits.startsWith('91')) digits = digits.substring(2);
  if (digits.length == 11 && digits.startsWith('0')) digits = digits.substring(1);
  if (digits.length != 10) return null;
  return digits;
}

/// 98765 43210
String displayMobile(String mobile) {
  if (mobile.length != 10) return mobile;
  return '${mobile.substring(0, 5)} ${mobile.substring(5)}';
}

/// Workers sign in with a 4-digit PIN. The owner's login can see pay, so it
/// uses 6 digits.
const int workerPinLength = 4;
const int ownerPinLength = 6;

bool isValidPin(String pin, {int length = workerPinLength}) => pin.length == length && RegExp(r'^\d+$').hasMatch(pin);

/// A PIN typed on the sign-in screen: a worker's or the owner's.
bool isValidLoginPin(String pin) => isValidPin(pin) || isValidPin(pin, length: ownerPinLength);
