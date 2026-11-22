// The same behaviour checks for both kinds of data: in memory (the try-out
// build) and Firestore (the real app, on a fake Firestore). Both start from
// the sample data.
import 'package:appro/data/demo_data.dart';
import 'package:appro/data/firebase/firestore_repository.dart';
import 'package:appro/data/memory_repository.dart';
import 'package:appro/data/repository.dart';
import 'package:appro/logic/calculations.dart';
import 'package:appro/models/models.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_auth_backend.dart';
import 'support/firestore_seed.dart';

final fixedNow = DateTime(2026, 11, 23, 16, 10);

Matcher throwsAppError(AppError error) => throwsA(isA<AppException>().having((e) => e.error, 'error', error));

/// Lets queued snapshot events run.
Future<void> pumpEvents() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

abstract class Harness {
  /// Signed in as the owner.
  AppRepository get owner;

  /// Signed in as a worker. In memory this is the same data as [owner].
  Future<AppRepository> worker(String workerId);

  /// Lets changes reach every listener.
  Future<void> settle();

  void close();
}

class MemoryHarness implements Harness {
  final MemoryRepository repo = demoRepository(clock: () => fixedNow);

  @override
  AppRepository get owner => repo;

  @override
  Future<AppRepository> worker(String workerId) async => repo;

  @override
  Future<void> settle() async {}

  @override
  void close() => repo.dispose();
}

class FirestoreHarness implements Harness {
  FirestoreHarness._(this.db);

  final FakeFirebaseFirestore db;
  final accounts = FakeAuthBackend();
  late final FirestoreRepository _owner;
  final Map<String, FirestoreRepository> _workers = {};

  static Future<FirestoreHarness> create() async {
    final h = FirestoreHarness._(FakeFirebaseFirestore());
    await seedFirestore(h.db, demoRepository(clock: () => fixedNow));
    h._owner = h._repo()..attach(userId: 'owner', owner: true);
    await h.settle();
    return h;
  }

  FirestoreRepository _repo() =>
      FirestoreRepository(db, createLogin: accounts.createLogin, clock: () => fixedNow, releaseDelay: Duration.zero);

  @override
  FirestoreRepository get owner => _owner;

  @override
  Future<FirestoreRepository> worker(String workerId) async {
    final existing = _workers[workerId];
    if (existing != null) return existing;
    final repo = _workers[workerId] = _repo()..attach(userId: workerId, owner: false);
    await settle();
    return repo;
  }

  @override
  Future<void> settle() => pumpEvents();

  @override
  void close() {
    _owner.dispose();
    for (final w in _workers.values) {
      w.dispose();
    }
  }
}

void main() {
  final kinds = <String, Future<Harness> Function()>{'memory': () async => MemoryHarness(), 'firestore': FirestoreHarness.create};

  kinds.forEach((kind, make) {
    group('$kind:', () {
      late Harness h;
      late AppRepository repo;

      setUp(() async {
        h = await make();
        repo = h.owner;
      });
      tearDown(() => h.close());

      Future<T> run<T>(Future<T> Function() action) async {
        final result = await action();
        await h.settle();
        return result;
      }

      test('sample data: stock, can make, pending, owed, one hand-in waiting', () {
        expect(repo.loading, isFalse);
        expect(repo.materialById('raw')!.stock, 15);
        expect(repo.materialById('partA')!.stock, 400);
        expect(repo.materialById('partB')!.stock, 0);
        final mats = {for (final m in repo.materials) m.id: m};
        expect({for (final p in repo.products) p.id: canMake(p.recipe, mats).pieces}, {'S': 180, 'M': 150, 'L': 120, 'XL': 0});
        expect(repo.jobs.where((j) => j.isOpen).fold<int>(0, (s, j) => s + j.pending), 190);
        expect(repo.payOf('ramesh').owedPaise, 20000);
        expect(repo.payOf('mahesh').owedPaise, 70000);
        expect(repo.payOf('suresh').owedPaise, 0);
        expect(repo.workers.map((w) => w.id), ['mahesh', 'ramesh', 'suresh']);
        final waiting = repo.handIns.where((h) => h.isWaiting).toList();
        expect(waiting.single.id, 'h12');
        expect(repo.ratesFor('ramesh')['M'], 1200);
      });

      test('confirm 88 good + 2 damaged: 10 pending, ₹1,056 earned, owed ₹1,256', () async {
        repo.watch(const JobFocus('j12'));
        await h.settle();
        expect(repo.jobRate('j12'), 1200);
        final entry = await run(() => repo.confirmHandIn('h12', good: 88, damaged: 2, payDamaged: false));
        final job = repo.jobById('j12')!;
        expect(job.pending, 10);
        expect(job.goodConfirmed, 88);
        expect(job.damagedConfirmed, 2);
        expect(job.isOpen, isTrue);
        expect(entry!.amountPaise, 105600);
        expect(repo.payOf('ramesh').owedPaise, 125600);
        expect(repo.payOf('ramesh').earnedPaise, 225600);
        expect(repo.payEntries.where((e) => e.jobId == 'j12').single.amountPaise, 105600);
        expect(repo.handIns.firstWhere((x) => x.id == 'h12').status, HandInStatus.confirmed);
        repo.unwatch(const JobFocus('j12'));
      });

      test('damaged pieces paid when ticked: ₹1,080', () async {
        final entry = await run(() => repo.confirmHandIn('h12', good: 88, damaged: 2, payDamaged: true));
        expect(entry!.amountPaise, 108000);
        expect(repo.payOf('ramesh').owedPaise, 128000);
      });

      test('the owner can change the count when confirming', () async {
        await run(() => repo.confirmHandIn('h12', good: 87, damaged: 3, payDamaged: false));
        final handIn = repo.handIns.firstWhere((x) => x.id == 'h12');
        expect(handIn.countChanged, isTrue);
        expect(handIn.finalGood, 87);
        expect(repo.jobById('j12')!.pending, 10);
      });

      test('a hand-in can be confirmed only once', () async {
        await run(() => repo.confirmHandIn('h12', good: 88, damaged: 2, payDamaged: false));
        expect(() => repo.confirmHandIn('h12', good: 88, damaged: 2, payDamaged: false), throwsAppError(AppError.handInDone));
      });

      test('not received: nothing counts and the worker can hand in again', () async {
        await run(() => repo.rejectHandIn('h12'));
        expect(repo.jobById('j12')!.pending, 100);
        final ramesh = await h.worker('ramesh');
        expect(availableToHandIn(ramesh.jobById('j12')!, ramesh.handIns), 100);
        final handIn = await run(() => ramesh.submitHandIn('j12', good: 50, damaged: 0));
        expect(repo.handIns.where((x) => x.isWaiting).map((x) => x.id), [handIn.id]);
      });

      test('the worker hands in, the owner confirms, the job closes by itself', () async {
        await run(() => repo.confirmHandIn('h12', good: 88, damaged: 2, payDamaged: false));
        final ramesh = await h.worker('ramesh');
        await h.settle();
        expect(availableToHandIn(ramesh.jobById('j12')!, ramesh.handIns), 10);
        expect(() => ramesh.submitHandIn('j12', good: 11, damaged: 0), throwsA(isA<AppException>().having((e) => e.count, 'count', 10)));
        final handIn = await run(() => ramesh.submitHandIn('j12', good: 10, damaged: 0));
        expect(handIn.workerId, 'ramesh');
        expect(ramesh.handIns.firstWhere((x) => x.id == handIn.id).isWaiting, isTrue);
        expect(availableToHandIn(ramesh.jobById('j12')!, ramesh.handIns), 0);

        await run(() => repo.confirmHandIn(handIn.id, good: 10, damaged: 0, payDamaged: false));
        final job = repo.jobById('j12')!;
        expect(job.isOpen, isFalse);
        expect(job.pending, 0);
        expect(job.closedByHand, isFalse);
        expect(ramesh.jobById('j12')!.isOpen, isFalse);
        expect(repo.payOf('ramesh').owedPaise, 20000 + 105600 + 12000);
      });

      test('closing by hand waits for the waiting hand-in, then pending is 0', () async {
        expect(() => repo.closeJob('j12'), throwsAppError(AppError.waitingFirst));
        await run(() => repo.rejectHandIn('h12'));
        await run(() => repo.closeJob('j12'));
        final job = repo.jobById('j12')!;
        expect(job.isOpen, isFalse);
        expect(job.pending, 0);
        expect(job.closedByHand, isTrue);
        expect(job.shortAtClose, 100);
        expect(() => repo.closeJob('j12'), throwsAppError(AppError.jobClosed));
      });

      test('pieces brought to the owner count as confirmed at once', () async {
        final entry = await run(() => repo.recordReceived('j11', good: 20, damaged: 1, payDamaged: false));
        expect(repo.jobById('j11')!.pending, 39);
        expect(entry!.amountPaise, 20 * 1100);
        expect(repo.payOf('suresh').owedPaise, 22000);
        expect(() => repo.recordReceived('j11', good: 40, damaged: 0, payDamaged: false), throwsAppError(AppError.tooManyPieces));
      });

      test('a purchase adds stock; deleting it takes it back out', () async {
        final purchase = await run(
          () => repo.addPurchase(materialId: 'partB', quantity: 300, pricePaise: 150000, vendor: ' Gupta Parts ', date: fixedNow),
        );
        expect(repo.materialById('partB')!.stock, 300);
        final mats = {for (final m in repo.materials) m.id: m};
        expect(canMake(repo.productById('XL')!.recipe, mats).pieces, 90);
        final saved = repo.purchases.firstWhere((p) => p.id == purchase.id);
        expect(saved.vendor, 'Gupta Parts');
        expect(saved.pricePaise, 150000);
        expect(saved.date, DateTime(2026, 11, 23));
        await run(() => repo.deletePurchase(purchase.id));
        expect(repo.materialById('partB')!.stock, 0);
        expect(() => repo.deletePurchase(purchase.id), throwsAppError(AppError.notFound));
      });

      test('decimal stock adds up exactly', () async {
        await run(() => repo.addPurchase(materialId: 'raw', quantity: 0.1, date: fixedNow));
        await run(() => repo.addPurchase(materialId: 'raw', quantity: 0.2, date: fixedNow));
        expect(repo.materialById('raw')!.stock, 15.3);
      });

      test('issuing a job: next number, material out of stock, the job keeps its rate', () async {
        final product = repo.productById('M')!;
        final sent = materialsForJob(pieces: 100, recipe: product.recipe, materials: {for (final m in repo.materials) m.id: m});
        final job = await run(
          () => repo.issueJob(workerId: 'suresh', productId: 'M', pieces: 100, materialsSent: sent, ratePaise: 1300, date: fixedNow),
        );
        expect(job.number, 13);
        expect(job.issuedAt, fixedNow);
        expect(repo.jobById(job.id)!.pending, 100);
        expect(repo.materialById('raw')!.stock, 5);
        expect(repo.materialById('partA')!.stock, 200);
        repo.watch(JobFocus(job.id));
        await h.settle();
        expect(repo.jobRate(job.id), 1300);
        final next = await run(
          () => repo.issueJob(
            workerId: 'suresh',
            productId: 'S',
            pieces: 10,
            materialsSent: const [],
            ratePaise: 0,
            date: DateTime(2026, 11, 20),
          ),
        );
        expect(next.number, 14);
        expect(next.issuedAt, DateTime(2026, 11, 20, 9));
        repo.unwatch(JobFocus(job.id));
      });

      test('a new material with opening stock', () async {
        final material = await run(
          () => repo.addMaterial(
            nameEn: ' Brass sheet ',
            nameGu: 'પિત્તળ શીટ',
            kind: MaterialKind.raw,
            unit: MaterialUnit.sheet,
            openingStock: 12.5,
          ),
        );
        expect(repo.materialById(material.id)!.stock, 12.5);
        expect(repo.materialById(material.id)!.nameEn, 'Brass sheet');
        expect(repo.purchases.where((p) => p.materialId == material.id).single.opening, isTrue);
        await run(() => repo.updateMaterial(material.id, nameEn: 'Brass', nameGu: '', kind: MaterialKind.vendor));
        expect(repo.materialById(material.id)!.kind, MaterialKind.vendor);
        expect(() => repo.addMaterial(nameEn: ' ', kind: MaterialKind.raw, unit: MaterialUnit.kg), throwsAppError(AppError.nameRequired));
      });

      test('products: recipes are cleaned, at most 10 switched on', () async {
        final product = await run(
          () => repo.saveProduct(
            nameEn: 'Size XXL',
            recipe: const [
              RecipeLine(materialId: 'raw', amount: 5),
              RecipeLine(materialId: 'raw', amount: 7),
              RecipeLine(materialId: 'partA', amount: 0),
              RecipeLine(materialId: 'nothing', amount: 2),
            ],
          ),
        );
        expect(repo.productById(product.id)!.recipe.map((l) => (l.materialId, l.amount)), [('raw', 5.0)]);
        expect(repo.productById(product.id)!.sortOrder, 4);
        for (var i = 0; i < 5; i++) {
          await run(() => repo.saveProduct(nameEn: 'Extra $i', recipe: const []));
        }
        expect(repo.products.where((p) => p.active), hasLength(10));
        expect(() => repo.saveProduct(nameEn: 'One too many', recipe: const []), throwsAppError(AppError.productLimit));
        await run(() => repo.saveProduct(id: product.id, nameEn: 'Size XXL', recipe: const [], active: false));
        await run(() => repo.saveProduct(nameEn: 'Now it fits', recipe: const []));
        expect(repo.products.where((p) => p.active), hasLength(10));
      });

      test('workers: name, unique 10-digit mobile, 4-digit PIN, rates', () async {
        expect(
          () => repo.addWorker(nameEn: 'Dinesh', mobile: '98000 00002', pin: '1234', language: AppLanguage.gu),
          throwsAppError(AppError.mobileInUse),
        );
        expect(
          () => repo.addWorker(nameEn: 'Dinesh', mobile: '12345', pin: '1234', language: AppLanguage.gu),
          throwsAppError(AppError.invalidMobile),
        );
        expect(
          () => repo.addWorker(nameEn: 'Dinesh', mobile: '9800000009', pin: '12', language: AppLanguage.gu),
          throwsAppError(AppError.invalidPin),
        );
        final worker = await run(
          () => repo.addWorker(
            nameEn: 'Dinesh',
            nameGu: 'દિનેશ',
            mobile: '+91 98000 00009',
            pin: '5678',
            language: AppLanguage.gu,
            ratesPaise: const {'S': 900, 'nothing': 500, 'M': 0},
          ),
        );
        expect(repo.userById(worker.id)!.mobile, '9800000009');
        expect(repo.workers.map((w) => w.nameEn), contains('Dinesh'));
        expect(repo.ratesFor(worker.id), {'S': 900});
        expect(repo.payOf(worker.id).owedPaise, 0);
        await run(() => repo.setRates(worker.id, const {'S': 950, 'L': 1500}));
        expect(repo.ratesFor(worker.id), {'S': 950, 'L': 1500});
      });

      test('a new mobile number needs a new PIN', () async {
        expect(
          () =>
              repo.updateWorker('suresh', nameEn: 'Suresh', nameGu: 'સુરેશ', mobile: '9800000010', language: AppLanguage.gu, active: true),
          throwsAppError(AppError.invalidPin),
        );
        await run(
          () => repo.updateWorker(
            'suresh',
            nameEn: 'Suresh P',
            nameGu: 'સુરેશ',
            mobile: '9800000010',
            language: AppLanguage.en,
            active: false,
            newPin: '4321',
          ),
        );
        final suresh = repo.userById('suresh')!;
        expect((suresh.nameEn, suresh.mobile, suresh.language, suresh.active), ('Suresh P', '9800000010', AppLanguage.en, false));
        await run(
          () => repo.updateWorker('suresh', nameEn: 'Suresh', nameGu: '', mobile: '98000 00010', language: AppLanguage.gu, active: true),
        );
        expect(repo.userById('suresh')!.active, isTrue);
      });

      test('payments lower what is owed; the amount must be above 0', () async {
        await run(() => repo.recordPayment('mahesh', amountPaise: 50000, date: fixedNow, note: ' cash '));
        expect(repo.payOf('mahesh').owedPaise, 20000);
        expect(() => repo.recordPayment('mahesh', amountPaise: 0, date: fixedNow), throwsAppError(AppError.amountRequired));
        repo.watch(const WorkerFocus('mahesh'));
        await h.settle();
        expect(repo.payments.where((p) => p.workerId == 'mahesh').map((p) => p.note), containsAll(['cash']));
        expect(repo.payments.where((p) => p.workerId == 'mahesh'), hasLength(2));
        repo.unwatch(const WorkerFocus('mahesh'));
      });

      test('a worker changes their own language', () async {
        final ramesh = await h.worker('ramesh');
        await run(() => ramesh.setLanguage('ramesh', AppLanguage.en));
        expect(ramesh.userById('ramesh')!.language, AppLanguage.en);
        expect(repo.userById('ramesh')!.language, AppLanguage.en);
      });
    });
  });
}
