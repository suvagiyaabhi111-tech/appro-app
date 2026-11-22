// How the app's records are stored in Firestore. Field names here must match
// firestore.rules and tool/rules-test.
//
// Owner only: materials, purchases, products, rates, jobRates, payEntries,
// payments, payTotals, config/counters.
// Shared: users (a worker reads their own), jobs and handIns (a worker reads
// their own; jobs never hold money), logins (an account reads its own),
// config/owner (anyone may read it, to know whether setup is done).

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/models.dart';

abstract final class Col {
  static const config = 'config';
  static const users = 'users';
  static const logins = 'logins';
  static const materials = 'materials';
  static const purchases = 'purchases';
  static const products = 'products';
  static const jobs = 'jobs';
  static const handIns = 'handIns';
  static const rates = 'rates';
  static const jobRates = 'jobRates';
  static const payEntries = 'payEntries';
  static const payments = 'payments';
  static const payTotals = 'payTotals';
}

/// config/owner: {uid, userId}. config/counters: {lastJobNumber}.
const ownerDocPath = '${Col.config}/owner';
const countersDocPath = '${Col.config}/counters';

typedef Data = Map<String, dynamic>;

// ------------------------------------------------------------------ logins

/// The sign-in account behind a mobile number and PIN. The PIN is part of the
/// account, so a new PIN (or mobile) is a new account; `logins/{uid}` says
/// which accounts still count.
String loginEmail(String mobile, String pin) => '$mobile.$pin@appro.invalid';

String loginPassword(String mobile, String pin) => 'APPRO-$pin-$mobile';

// ------------------------------------------------------------------ values

/// Material quantities are kept as whole thousandths, so adding and taking
/// away stock never drifts (0.1 + 0.2 stays 0.3).
int toMilli(double quantity) => (quantity * 1000).round();

double fromMilli(num milli) => milli / 1000;

/// Dates without a time (a purchase date, a payment date) are stored as
/// "2026-11-23", so they read the same in India and in Australia.
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDayKey(Object? value) {
  if (value is String) {
    final parts = value.split('-');
    if (parts.length == 3) {
      return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
    }
  }
  return _time(value) ?? DateTime(2000);
}

DateTime? _time(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

DateTime _timeOr(Object? value, DateTime fallback) => _time(value) ?? fallback;

Timestamp stamp(DateTime d) => Timestamp.fromDate(d);

int _int(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;

double _double(Object? v, [double fallback = 0]) => v is num ? v.toDouble() : fallback;

String _str(Object? v, [String fallback = '']) => v is String ? v : fallback;

bool _bool(Object? v, [bool fallback = false]) => v is bool ? v : fallback;

T _enum<T extends Enum>(List<T> values, Object? v, T fallback) {
  for (final e in values) {
    if (e.name == v) return e;
  }
  return fallback;
}

/// When a record is read before its time arrived from the server.
final DateTime _unknownTime = DateTime(2000);

// ------------------------------------------------------------------- users

Data userData(AppUser u, {required String authUid}) => {
  'role': u.role.name,
  'nameEn': u.nameEn,
  'nameGu': u.nameGu,
  'mobile': u.mobile,
  'language': u.language.code,
  'active': u.active,
  'createdAt': stamp(u.createdAt),
  'authUid': authUid,
};

AppUser userFrom(String id, Data d) => AppUser(
  id: id,
  role: _enum(UserRole.values, d['role'], UserRole.worker),
  nameEn: _str(d['nameEn']),
  nameGu: _str(d['nameGu']),
  mobile: _str(d['mobile']),
  language: AppLanguage.fromCode(d['language'] as String?),
  active: _bool(d['active'], true),
  createdAt: _timeOr(d['createdAt'], _unknownTime),
);

// --------------------------------------------------------------- materials

Data materialData(MaterialItem m) => {
  'nameEn': m.nameEn,
  'nameGu': m.nameGu,
  'kind': m.kind.name,
  'unit': m.unit.name,
  'stockMilli': toMilli(m.stock),
  'createdAt': stamp(m.createdAt),
};

MaterialItem materialFrom(String id, Data d) => MaterialItem(
  id: id,
  nameEn: _str(d['nameEn']),
  nameGu: _str(d['nameGu']),
  kind: _enum(MaterialKind.values, d['kind'], MaterialKind.raw),
  unit: _enum(MaterialUnit.values, d['unit'], MaterialUnit.kg),
  stock: fromMilli(_int(d['stockMilli'])),
  createdAt: _timeOr(d['createdAt'], _unknownTime),
);

Data purchaseData(Purchase p) => {
  'materialId': p.materialId,
  'quantity': p.quantity,
  'pricePaise': p.pricePaise,
  'vendor': p.vendor,
  'date': dayKey(p.date),
  'opening': p.opening,
  'createdAt': stamp(p.createdAt),
};

Purchase purchaseFrom(String id, Data d) => Purchase(
  id: id,
  materialId: _str(d['materialId']),
  quantity: _double(d['quantity']),
  pricePaise: d['pricePaise'] is num ? (d['pricePaise'] as num).toInt() : null,
  vendor: _str(d['vendor']),
  date: parseDayKey(d['date']),
  opening: _bool(d['opening']),
  createdAt: _timeOr(d['createdAt'], _unknownTime),
);

// ---------------------------------------------------------------- products

Data productData(Product p) => {
  'nameEn': p.nameEn,
  'nameGu': p.nameGu,
  'recipe': [
    for (final l in p.recipe) {'materialId': l.materialId, 'amount': l.amount},
  ],
  'active': p.active,
  'sortOrder': p.sortOrder,
  'createdAt': stamp(p.createdAt),
};

Product productFrom(String id, Data d) => Product(
  id: id,
  nameEn: _str(d['nameEn']),
  nameGu: _str(d['nameGu']),
  recipe: [
    for (final l in (d['recipe'] as List? ?? const []))
      if (l is Map) RecipeLine(materialId: _str(l['materialId']), amount: _double(l['amount'])),
  ],
  active: _bool(d['active'], true),
  sortOrder: _int(d['sortOrder']),
  createdAt: _timeOr(d['createdAt'], _unknownTime),
);

// -------------------------------------------------------------------- jobs

Data jobData(Job j) => {
  'number': j.number,
  'workerId': j.workerId,
  'productId': j.productId,
  'productNameEn': j.productName.nameEn,
  'productNameGu': j.productName.nameGu,
  'pieces': j.pieces,
  'materialsSent': [
    for (final s in j.materialsSent)
      {'materialId': s.materialId, 'nameEn': s.nameEn, 'nameGu': s.nameGu, 'unit': s.unit.name, 'quantity': s.quantity},
  ],
  'issuedAt': stamp(j.issuedAt),
  'status': j.status.name,
  'goodConfirmed': j.goodConfirmed,
  'damagedConfirmed': j.damagedConfirmed,
  'closedAt': j.closedAt == null ? null : stamp(j.closedAt!),
  'closedByHand': j.closedByHand,
  'archived': false,
};

Job jobFrom(String id, Data d) => Job(
  id: id,
  number: _int(d['number']),
  workerId: _str(d['workerId']),
  productId: _str(d['productId']),
  productName: ProductName(_str(d['productNameEn']), _str(d['productNameGu'])),
  pieces: _int(d['pieces']),
  materialsSent: [
    for (final s in (d['materialsSent'] as List? ?? const []))
      if (s is Map)
        MaterialSent(
          materialId: _str(s['materialId']),
          nameEn: _str(s['nameEn']),
          nameGu: _str(s['nameGu']),
          unit: _enum(MaterialUnit.values, s['unit'], MaterialUnit.kg),
          quantity: _double(s['quantity']),
        ),
  ],
  issuedAt: _timeOr(d['issuedAt'], _unknownTime),
  status: _enum(JobStatus.values, d['status'], JobStatus.open),
  goodConfirmed: _int(d['goodConfirmed']),
  damagedConfirmed: _int(d['damagedConfirmed']),
  closedAt: _time(d['closedAt']),
  closedByHand: _bool(d['closedByHand']),
);

/// A hand-in as first written. A worker's hand-in may hold only these fields.
Data newHandInData(HandIn h) => {
  'jobId': h.jobId,
  'workerId': h.workerId,
  'good': h.good,
  'damaged': h.damaged,
  'status': h.status.name,
  'enteredBy': h.enteredBy,
  'createdAt': stamp(h.createdAt),
  'archived': false,
};

/// A hand-in with the owner's decision.
Data decidedHandInData(HandIn h) => {
  ...newHandInData(h),
  'decidedAt': h.decidedAt == null ? null : stamp(h.decidedAt!),
  'goodConfirmed': h.goodConfirmed,
  'damagedConfirmed': h.damagedConfirmed,
};

HandIn handInFrom(String id, Data d) => HandIn(
  id: id,
  jobId: _str(d['jobId']),
  workerId: _str(d['workerId']),
  good: _int(d['good']),
  damaged: _int(d['damaged']),
  status: _enum(HandInStatus.values, d['status'], HandInStatus.waiting),
  enteredBy: _str(d['enteredBy']),
  createdAt: _timeOr(d['createdAt'], DateTime.now()),
  decidedAt: _time(d['decidedAt']),
  goodConfirmed: d['goodConfirmed'] is num ? (d['goodConfirmed'] as num).toInt() : null,
  damagedConfirmed: d['damagedConfirmed'] is num ? (d['damagedConfirmed'] as num).toInt() : null,
);

// --------------------------------------------------------------------- pay

Data payEntryData(PayEntry e) => {
  'workerId': e.workerId,
  'jobId': e.jobId,
  'handInId': e.handInId,
  'jobNumber': e.jobNumber,
  'productNameEn': e.productName.nameEn,
  'productNameGu': e.productName.nameGu,
  'good': e.good,
  'damaged': e.damaged,
  'damagedPaid': e.damagedPaid,
  'ratePaise': e.ratePaise,
  'date': stamp(e.date),
};

PayEntry payEntryFrom(String id, Data d) => PayEntry(
  id: id,
  workerId: _str(d['workerId']),
  jobId: _str(d['jobId']),
  handInId: _str(d['handInId']),
  jobNumber: _int(d['jobNumber']),
  productName: ProductName(_str(d['productNameEn']), _str(d['productNameGu'])),
  good: _int(d['good']),
  damaged: _int(d['damaged']),
  damagedPaid: _bool(d['damagedPaid']),
  ratePaise: _int(d['ratePaise']),
  date: _timeOr(d['date'], _unknownTime),
);

Data paymentData(Payment p) => {
  'workerId': p.workerId,
  'amountPaise': p.amountPaise,
  'date': dayKey(p.date),
  'note': p.note,
  'createdAt': stamp(p.createdAt),
};

Payment paymentFrom(String id, Data d) => Payment(
  id: id,
  workerId: _str(d['workerId']),
  amountPaise: _int(d['amountPaise']),
  date: parseDayKey(d['date']),
  note: _str(d['note']),
  createdAt: _timeOr(d['createdAt'], _unknownTime),
);

/// rates/{workerId}: {rates: {productId: paise}}
Map<String, int> ratesFrom(Data d) {
  final raw = d['rates'];
  if (raw is! Map) return const {};
  return {
    for (final e in raw.entries)
      if (e.key is String && e.value is num) e.key as String: (e.value as num).toInt(),
  };
}

/// payTotals/{workerId}: {earnedPaise, paidPaise}
(int earned, int paid) payTotalsFrom(Data d) => (_int(d['earnedPaise']), _int(d['paidPaise']));
