import 'package:appro/data/demo_data.dart';
import 'package:appro/data/memory_repository.dart';
import 'package:appro/data/repository.dart';
import 'package:appro/logic/calculations.dart';
import 'package:appro/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

final fixedNow = DateTime(2026, 11, 23, 16, 10);

MemoryRepository demo() => demoRepository(clock: () => fixedNow);

Matcher throwsAppError(AppError error) => throwsA(isA<AppException>().having((e) => e.error, 'error', error));

void main() {
  group('sample data matches the mockups', () {
    test('stock: 15 kg raw material, 400 Part A, no Part B', () {
      final repo = demo();
      expect(repo.materialById('raw')!.stock, 15);
      expect(repo.materialById('partA')!.stock, 400);
      expect(repo.materialById('partB')!.stock, 0);
    });

    test('can make: S 180, M 150, L 120, XL 0 (Part B)', () {
      final repo = demo();
      final mats = {for (final m in repo.materials) m.id: m};
      final results = {for (final p in repo.products) p.id: canMake(p.recipe, mats)};
      expect(results.map((k, v) => MapEntry(k, v.pieces)), {'S': 180, 'M': 150, 'L': 120, 'XL': 0});
      expect(results['XL']!.limitingMaterialId, 'partB');
      expect(results['M']!.limitingMaterialId, 'raw');
    });

    test('190 pieces pending, Ramesh owed ₹200, Mahesh ₹700, Suresh ₹0', () {
      final repo = demo();
      expect(repo.jobs.where((j) => j.isOpen).fold<int>(0, (s, j) => s + j.pending), 190);
      expect(paySummary('ramesh', repo.payEntries, repo.payments).owedPaise, 20000);
      expect(paySummary('mahesh', repo.payEntries, repo.payments).owedPaise, 70000);
      expect(paySummary('suresh', repo.payEntries, repo.payments).owedPaise, 0);
    });

    test('one hand-in waits: Ramesh, 88 good and 2 damaged on job #12', () {
      final repo = demo();
      final waiting = repo.handIns.where((h) => h.isWaiting).toList();
      expect(waiting, hasLength(1));
      expect(waiting.single.good, 88);
      expect(waiting.single.damaged, 2);
      expect(repo.jobById(waiting.single.jobId)!.number, 12);
    });
  });

  group('the job flow from the spec', () {
    test('confirm 88 good + 2 damaged: 10 pending, ₹1,056 earned, owed ₹1,256', () async {
      final repo = demo();
      final entry = await repo.confirmHandIn('h12', good: 88, damaged: 2, payDamaged: false);
      final job = repo.jobById('j12')!;
      expect(job.pending, 10);
      expect(job.goodConfirmed, 88);
      expect(job.damagedConfirmed, 2);
      expect(job.isOpen, isTrue);
      expect(entry!.amountPaise, 105600);
      expect(paySummary('ramesh', repo.payEntries, repo.payments).owedPaise, 125600);
    });

    test('with damaged pieces paid: ₹1,080, owed ₹1,280', () async {
      final repo = demo();
      final entry = await repo.confirmHandIn('h12', good: 88, damaged: 2, payDamaged: true);
      expect(entry!.amountPaise, 108000);
      expect(paySummary('ramesh', repo.payEntries, repo.payments).owedPaise, 128000);
    });

    test('the owner can change the count when confirming', () async {
      final repo = demo();
      await repo.confirmHandIn('h12', good: 87, damaged: 3, payDamaged: false);
      final handIn = repo.handIns.firstWhere((h) => h.id == 'h12');
      expect(handIn.countChanged, isTrue);
      expect(handIn.finalGood, 87);
      expect(repo.jobById('j12')!.pending, 10);
    });

    test('not received: nothing counts, the worker can hand in again', () async {
      final repo = demo();
      await repo.rejectHandIn('h12');
      expect(repo.jobById('j12')!.pending, 100);
      expect(availableToHandIn(repo.jobById('j12')!, repo.handIns), 100);
      await expectLater(repo.rejectHandIn('h12'), throwsAppError(AppError.handInDone));
    });

    test('the last pieces close the job by themselves', () async {
      final repo = demo();
      await repo.confirmHandIn('h12', good: 88, damaged: 2, payDamaged: false);
      final h = await repo.submitHandIn('j12', good: 10, damaged: 0);
      await repo.confirmHandIn(h.id, good: 10, damaged: 0, payDamaged: false);
      final job = repo.jobById('j12')!;
      expect(job.isOpen, isFalse);
      expect(job.closedByHand, isFalse);
      expect(job.pending, 0);
    });

    test('a worker cannot hand in more than is left', () async {
      final repo = demo();
      // 100 pending, 90 already waiting: only 10 more can be handed in.
      await expectLater(
        repo.submitHandIn('j12', good: 11, damaged: 0),
        throwsA(isA<AppException>().having((e) => e.error, 'error', AppError.tooManyPieces).having((e) => e.count, 'count', 10)),
      );
      await expectLater(repo.submitHandIn('j12', good: 0, damaged: 0), throwsAppError(AppError.quantityRequired));
      await repo.submitHandIn('j12', good: 10, damaged: 0);
    });

    test('closing by hand needs no waiting hand-in, then pending is 0', () async {
      final repo = demo();
      await expectLater(repo.closeJob('j12'), throwsAppError(AppError.waitingFirst));
      await repo.confirmHandIn('h12', good: 88, damaged: 2, payDamaged: false);
      await repo.closeJob('j12');
      final job = repo.jobById('j12')!;
      expect(job.isOpen, isFalse);
      expect(job.closedByHand, isTrue);
      expect(job.shortAtClose, 10);
      await expectLater(repo.submitHandIn('j12', good: 1, damaged: 0), throwsAppError(AppError.jobClosed));
    });

    test('pieces brought to the owner count as confirmed straight away', () async {
      final repo = demo();
      final entry = await repo.recordReceived('j11', good: 30, damaged: 0, payDamaged: false);
      expect(repo.jobById('j11')!.pending, 30);
      expect(entry!.amountPaise, 33000);
      final handIn = repo.handIns.firstWhere((h) => h.jobId == 'j11');
      expect(handIn.status, HandInStatus.confirmed);
      expect(handIn.enteredBy, 'owner');
    });
  });

  group('stock follows purchases and jobs', () {
    test('a purchase adds stock and raises can make', () async {
      final repo = demo();
      await repo.addPurchase(materialId: 'partB', quantity: 300, date: fixedNow);
      expect(repo.materialById('partB')!.stock, 300);
      final mats = {for (final m in repo.materials) m.id: m};
      expect(canMake(repo.productById('XL')!.recipe, mats).pieces, 90);
    });

    test('issuing a job takes its material out of stock', () async {
      final repo = demo();
      final product = repo.productById('S')!;
      final mats = {for (final m in repo.materials) m.id: m};
      final sent = materialsForJob(pieces: 60, recipe: product.recipe, materials: mats);
      final job = await repo.issueJob(workerId: 'suresh', productId: 'S', pieces: 60, materialsSent: sent, ratePaise: 1100, date: fixedNow);
      expect(job.number, 13);
      expect(repo.materialById('raw')!.stock, 10);
      expect(repo.materialById('partA')!.stock, 280);
      expect(repo.jobRate(job.id), 1100);
      expect(job.productName.nameGu, 'સાઇઝ S');
    });

    test('deleting a purchase takes it back out of stock', () async {
      final repo = demo();
      await repo.deletePurchase('p-raw-2');
      expect(repo.materialById('raw')!.stock, -15);
    });

    test('a new material with opening stock gets an opening purchase', () async {
      final repo = demo();
      final m = await repo.addMaterial(
        nameEn: 'Steel sheet',
        nameGu: 'સ્ટીલ શીટ',
        kind: MaterialKind.raw,
        unit: MaterialUnit.sheet,
        openingStock: 40,
      );
      expect(m.stock, 40);
      expect(repo.purchases.where((p) => p.materialId == m.id).single.opening, isTrue);
    });
  });

  group('owner records', () {
    test('workers: mobile must be 10 digits and unique, PIN 4 digits', () async {
      final repo = demo();
      await expectLater(
        repo.addWorker(nameEn: 'Dinesh', mobile: '9800000002', pin: '4821', language: AppLanguage.gu),
        throwsAppError(AppError.mobileInUse),
      );
      await expectLater(
        repo.addWorker(nameEn: 'Dinesh', mobile: '12345', pin: '4821', language: AppLanguage.gu),
        throwsAppError(AppError.invalidMobile),
      );
      await expectLater(
        repo.addWorker(nameEn: 'Dinesh', mobile: '9800000005', pin: '48', language: AppLanguage.gu),
        throwsAppError(AppError.invalidPin),
      );
      final w = await repo.addWorker(
        nameEn: 'Dinesh',
        nameGu: 'દિનેશ',
        mobile: '+91 98000 00005',
        pin: '4821',
        language: AppLanguage.gu,
        ratesPaise: {'S': 900, 'M': 1100, 'nope': 500},
      );
      expect(w.mobile, '9800000005');
      expect(repo.ratesFor(w.id), {'S': 900, 'M': 1100});
      expect(repo.pinFor(w.id), '4821');
    });

    test('products: up to 10 switched on', () async {
      final repo = demo();
      for (var i = 0; i < 6; i++) {
        await repo.saveProduct(nameEn: 'Extra $i', recipe: const []);
      }
      await expectLater(repo.saveProduct(nameEn: 'Eleventh', recipe: const []), throwsAppError(AppError.productLimit));
      final off = await repo.saveProduct(nameEn: 'Kept off', recipe: const [], active: false);
      expect(off.active, isFalse);
      await expectLater(
        repo.saveProduct(id: off.id, nameEn: 'Kept off', recipe: const [], active: true),
        throwsAppError(AppError.productLimit),
      );
    });

    test('recipes drop zero amounts, repeats and unknown materials', () async {
      final repo = demo();
      final p = await repo.saveProduct(
        nameEn: 'Size XXL',
        recipe: const [
          RecipeLine(materialId: 'raw', amount: 5),
          RecipeLine(materialId: 'raw', amount: 7),
          RecipeLine(materialId: 'partA', amount: 0),
          RecipeLine(materialId: 'gone', amount: 2),
        ],
      );
      expect(p.recipe.map((l) => '${l.materialId}:${l.amount}'), ['raw:5.0']);
    });

    test('payments lower what is owed; amount must be above 0', () async {
      final repo = demo();
      await repo.recordPayment('ramesh', amountPaise: 20000, date: fixedNow);
      expect(paySummary('ramesh', repo.payEntries, repo.payments).owedPaise, 0);
      await expectLater(repo.recordPayment('ramesh', amountPaise: 0, date: fixedNow), throwsAppError(AppError.amountRequired));
    });
  });

  group('signing in', () {
    test('mobile + PIN, wrong PIN refused, login off refused', () async {
      final repo = demo();
      final auth = MemoryAuth(repo);
      await expectLater(auth.signIn(mobile: '9800000002', pin: '9999'), throwsAppError(AppError.wrongLogin));
      final user = await auth.signIn(mobile: '98000 00002', pin: '2222');
      expect(user.id, 'ramesh');
      expect(auth.currentUser!.nameGu, 'રમેશ');
      await auth.signOut();
      expect(auth.currentUser, isNull);

      final ramesh = repo.userById('ramesh')!;
      await repo.updateWorker(
        'ramesh',
        nameEn: ramesh.nameEn,
        nameGu: ramesh.nameGu,
        mobile: ramesh.mobile,
        language: ramesh.language,
        active: false,
      );
      await expectLater(auth.signIn(mobile: '9800000002', pin: '2222'), throwsAppError(AppError.loginOff));
    });
  });
}
