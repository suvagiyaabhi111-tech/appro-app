import 'package:appro/data/firebase/schema.dart';
import 'package:appro/data/memory_repository.dart';
import 'package:appro/models/models.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// The sign-in account id used for a seeded user.
String seededUid(String userId) => 'auth-$userId';

/// Writes everything in [demo] to [db] the way the app stores it, with one
/// sign-in account per user ([seededUid]).
Future<void> seedFirestore(FirebaseFirestore db, MemoryRepository demo) async {
  final batch = db.batch();
  final owner = demo.admin!;
  batch.set(db.doc(ownerDocPath), {'uid': seededUid(owner.id), 'userId': owner.id});
  final lastJob = demo.jobs.isEmpty ? 0 : demo.jobs.map((j) => j.number).reduce((a, b) => a > b ? a : b);
  batch.set(db.doc(countersDocPath), {'lastJobNumber': lastJob});
  for (final u in [owner, ...demo.workers]) {
    batch.set(db.doc('${Col.users}/${u.id}'), userData(u, authUid: seededUid(u.id)));
    batch.set(db.doc('${Col.logins}/${seededUid(u.id)}'), {'userId': u.id});
  }
  for (final w in demo.workers) {
    batch.set(db.doc('${Col.rates}/${w.id}'), {'rates': demo.ratesFor(w.id)});
    final pay = demo.payOf(w.id);
    batch.set(db.doc('${Col.payTotals}/${w.id}'), {'earnedPaise': pay.earnedPaise, 'paidPaise': pay.paidPaise});
  }
  for (final m in demo.materials) {
    batch.set(db.doc('${Col.materials}/${m.id}'), materialData(m));
  }
  for (final p in demo.purchases) {
    batch.set(db.doc('${Col.purchases}/${p.id}'), purchaseData(p));
  }
  for (final p in demo.products) {
    batch.set(db.doc('${Col.products}/${p.id}'), productData(p));
  }
  for (final j in demo.jobs) {
    batch.set(db.doc('${Col.jobs}/${j.id}'), jobData(j));
    final rate = demo.jobRate(j.id);
    if (rate != null) batch.set(db.doc('${Col.jobRates}/${j.id}'), {'workerId': j.workerId, 'jobNumber': j.number, 'ratePaise': rate});
  }
  for (final h in demo.handIns) {
    batch.set(db.doc('${Col.handIns}/${h.id}'), h.status == HandInStatus.waiting ? newHandInData(h) : decidedHandInData(h));
  }
  for (final e in demo.payEntries) {
    batch.set(db.doc('${Col.payEntries}/${e.id}'), payEntryData(e));
  }
  for (final p in demo.payments) {
    batch.set(db.doc('${Col.payments}/${p.id}'), paymentData(p));
  }
  await batch.commit();
}
