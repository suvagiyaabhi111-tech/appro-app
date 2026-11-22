// Firestore-only behaviour: what each phone loads, old jobs leaving the
// always-loaded set, screens loading their detail, and logins moving when a
// PIN or mobile number changes. The shared behaviour is in
// repository_contract_test.dart.
import 'package:appro/data/demo_data.dart';
import 'package:appro/data/firebase/firestore_repository.dart';
import 'package:appro/data/firebase/schema.dart';
import 'package:appro/data/repository.dart';
import 'package:appro/models/models.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_auth_backend.dart';
import 'support/firestore_seed.dart';

final seededAt = DateTime(2026, 11, 23, 16, 10);

Future<void> pumpEvents() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late FakeAuthBackend accounts;
  final repos = <FirestoreRepository>[];

  setUp(() async {
    db = FakeFirebaseFirestore();
    accounts = FakeAuthBackend();
    await seedFirestore(db, demoRepository(clock: () => seededAt));
  });

  tearDown(() {
    for (final r in repos) {
      r.dispose();
    }
    repos.clear();
  });

  Future<FirestoreRepository> open(String userId, {bool owner = false, DateTime? now}) async {
    final repo = FirestoreRepository(db, createLogin: accounts.createLogin, clock: () => now ?? seededAt, releaseDelay: Duration.zero);
    repos.add(repo);
    repo.attach(userId: userId, owner: owner);
    await pumpEvents();
    return repo;
  }

  Future<Data?> read(String path) async => (await db.doc(path).get()).data();

  test('loading lasts until the first data arrives; signing out forgets everything', () async {
    final repo = FirestoreRepository(db, createLogin: accounts.createLogin, clock: () => seededAt);
    repos.add(repo);
    expect(repo.loading, isFalse);
    repo.attach(userId: 'owner', owner: true);
    expect(repo.loading, isTrue);
    await pumpEvents();
    expect(repo.loading, isFalse);
    expect(repo.materials, hasLength(3));
    repo.detach();
    expect(repo.loading, isFalse);
    expect(repo.materials, isEmpty);
    expect(repo.jobs, isEmpty);
    expect(repo.userById('owner'), isNull);
  });

  test("a worker's phone loads only their own jobs and nothing about money", () async {
    final ramesh = await open('ramesh');
    expect(ramesh.loading, isFalse);
    expect(ramesh.jobs.map((j) => j.id), ['j12', 'j9']);
    expect(ramesh.handIns.map((h) => h.id), unorderedEquals(['h12', 'h9']));
    expect(ramesh.userById('ramesh')!.nameEn, 'Ramesh');
    expect(ramesh.userById('owner'), isNull);
    expect(ramesh.materials, isEmpty);
    expect(ramesh.products, isEmpty);
    expect(ramesh.purchases, isEmpty);
    expect(ramesh.ratesFor('ramesh'), isEmpty);
    expect(ramesh.jobRate('j12'), isNull);
    expect(ramesh.payEntries, isEmpty);
    expect(ramesh.payments, isEmpty);
    expect(ramesh.payOf('ramesh').earnedPaise, 0);
    // Screens of the owner don't load anything extra on a worker's phone.
    ramesh.watch(const WorkerFocus('ramesh'));
    await pumpEvents();
    expect(ramesh.payEntries, isEmpty);
    expect(ramesh.focusLoading(const WorkerFocus('ramesh')), isFalse);
  });

  test('a job saved by the owner reaches the worker, and their hand-in reaches the owner', () async {
    final owner = await open('owner', owner: true);
    final suresh = await open('suresh');
    final job = await owner.issueJob(
      workerId: 'suresh',
      productId: 'S',
      pieces: 40,
      materialsSent: const [],
      ratePaise: 1100,
      date: seededAt,
    );
    await pumpEvents();
    expect(suresh.jobById(job.id)!.pending, 40);
    expect(suresh.jobRate(job.id), isNull);
    final handIn = await suresh.submitHandIn(job.id, good: 39, damaged: 1);
    await pumpEvents();
    expect(owner.handIns.firstWhere((h) => h.id == handIn.id).isWaiting, isTrue);
    expect(await read('${Col.handIns}/${handIn.id}'), {
      'jobId': job.id,
      'workerId': 'suresh',
      'good': 39,
      'damaged': 1,
      'status': 'waiting',
      'enteredBy': 'suresh',
      'createdAt': stamp(seededAt),
      'archived': false,
    });
    expect((await read(countersDocPath))!['lastJobNumber'], 13);
  });

  test('closed jobs older than 30 days leave the always-loaded set and load again when opened', () async {
    // 17 days later, job 8 closed 31 days ago and job 9 closed 28 days ago.
    final later = seededAt.add(const Duration(days: 17));
    final owner = await open('owner', owner: true, now: later);
    expect((await read('${Col.jobs}/j8'))!['archived'], isTrue);
    expect((await read('${Col.handIns}/h8'))!['archived'], isTrue);
    expect((await read('${Col.jobs}/j9'))!['archived'], isFalse);
    expect((await read('${Col.handIns}/h9'))!['archived'], isFalse);
    expect(owner.jobs.map((j) => j.id), ['j12', 'j11', 'j10', 'j9']);
    expect(owner.handIns.map((h) => h.id), isNot(contains('h8')));

    const focus = JobFocus('j8');
    owner.watch(focus);
    expect(owner.focusLoading(focus), isTrue);
    await pumpEvents();
    expect(owner.focusLoading(focus), isFalse);
    expect(owner.jobById('j8')!.goodConfirmed, 150);
    expect(owner.handIns.where((h) => h.jobId == 'j8').map((h) => h.id), ['h8']);
    expect(owner.payEntries.where((e) => e.jobId == 'j8').single.amountPaise, 150 * 1600);
    expect(owner.jobRate('j8'), 1600);

    owner.unwatch(focus);
    await pumpEvents();
    expect(owner.jobById('j8'), isNull);
    expect(owner.jobRate('j8'), isNull);
    expect(owner.payEntries, isEmpty);
  });

  test("a worker's screen loads their whole history while it is open", () async {
    final owner = await open('owner', owner: true, now: seededAt.add(const Duration(days: 17)));
    expect(owner.jobById('j8'), isNull);
    const focus = WorkerFocus('mahesh');
    owner.watch(focus);
    owner.watch(focus);
    await pumpEvents();
    expect(owner.jobs.where((j) => j.workerId == 'mahesh').map((j) => j.id), ['j10', 'j8']);
    expect(owner.payEntries.map((e) => e.id), unorderedEquals(['pe8', 'pe10']));
    expect(owner.payments.map((p) => p.id), ['pay1']);

    // Two screens open: closing one keeps the history.
    owner.unwatch(focus);
    await pumpEvents();
    expect(owner.payments.map((p) => p.id), ['pay1']);
    owner.unwatch(focus);
    await pumpEvents();
    expect(owner.payments, isEmpty);
    expect(owner.jobById('j8'), isNull);
    expect(owner.jobById('j10'), isNotNull);
  });

  test('a new PIN gives the worker a new login and the old one stops counting', () async {
    final owner = await open('owner', owner: true);
    final oldUid = seededUid('ramesh');
    await owner.resetPin('ramesh', '5555');
    await pumpEvents();
    final newUid = accounts.accounts[loginEmail('9800000002', '5555')]!.uid;
    expect(await read('${Col.logins}/$newUid'), {'userId': 'ramesh'});
    expect(await read('${Col.logins}/$oldUid'), isNull);
    expect((await read('${Col.users}/ramesh'))!['authUid'], newUid);

    // A second reset moves it again, from the new account.
    await owner.resetPin('ramesh', '6666');
    await pumpEvents();
    final third = accounts.accounts[loginEmail('9800000002', '6666')]!.uid;
    expect(await read('${Col.logins}/$newUid'), isNull);
    expect(await read('${Col.logins}/$third'), {'userId': 'ramesh'});
    expect(() => owner.resetPin('ramesh', '12'), throwsA(isA<AppException>().having((e) => e.error, 'error', AppError.invalidPin)));
  });

  test('a new mobile number moves the login too; other changes keep it', () async {
    final owner = await open('owner', owner: true);
    await owner.updateWorker('suresh', nameEn: 'Suresh P', nameGu: '', mobile: '9800000003', language: AppLanguage.gu, active: true);
    await pumpEvents();
    expect((await read('${Col.users}/suresh'))!['authUid'], seededUid('suresh'));
    expect(await read('${Col.logins}/${seededUid('suresh')}'), {'userId': 'suresh'});

    await owner.updateWorker(
      'suresh',
      nameEn: 'Suresh P',
      nameGu: '',
      mobile: '9800000033',
      language: AppLanguage.gu,
      active: true,
      newPin: '7777',
    );
    await pumpEvents();
    final newUid = accounts.accounts[loginEmail('9800000033', '7777')]!.uid;
    final user = (await read('${Col.users}/suresh'))!;
    expect((user['mobile'], user['authUid']), ('9800000033', newUid));
    expect(await read('${Col.logins}/${seededUid('suresh')}'), isNull);
    expect(await read('${Col.logins}/$newUid'), {'userId': 'suresh'});
  });

  test('a new worker gets a login, rates and pay totals in one go', () async {
    final owner = await open('owner', owner: true);
    final worker = await owner.addWorker(
      nameEn: 'Dinesh',
      mobile: '9800000009',
      pin: '5678',
      language: AppLanguage.gu,
      ratesPaise: const {'S': 900},
    );
    await pumpEvents();
    final uid = accounts.accounts[loginEmail('9800000009', '5678')]!.uid;
    expect(await read('${Col.logins}/$uid'), {'userId': worker.id});
    expect((await read('${Col.users}/${worker.id}'))!['authUid'], uid);
    expect(await read('${Col.rates}/${worker.id}'), {
      'rates': {'S': 900},
    });
    expect(await read('${Col.payTotals}/${worker.id}'), {'earnedPaise': 0, 'paidPaise': 0});
  });

  test('stock is kept in whole thousandths', () async {
    final owner = await open('owner', owner: true);
    await owner.addPurchase(materialId: 'raw', quantity: 0.125, date: seededAt);
    await owner.addPurchase(materialId: 'raw', quantity: 0.2, date: seededAt);
    await pumpEvents();
    expect((await read('${Col.materials}/raw'))!['stockMilli'], 15325);
    expect(owner.materialById('raw')!.stock, 15.325);
  });
}
