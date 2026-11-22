// Signing in with mobile number + PIN on Firebase, with a fake Firestore and
// fake sign-in accounts. Each "phone" has its own sign-in and data.
import 'package:appro/data/demo_data.dart';
import 'package:appro/data/firebase/firebase_login.dart';
import 'package:appro/data/firebase/firestore_repository.dart';
import 'package:appro/data/firebase/schema.dart';
import 'package:appro/data/repository.dart';
import 'package:appro/models/models.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

import 'support/fake_auth_backend.dart';
import 'support/firestore_seed.dart';

final seededAt = DateTime(2026, 11, 23, 16, 10);

Matcher throwsAppError(AppError error) => throwsA(isA<AppException>().having((e) => e.error, 'error', error));

Future<void> pumpEvents() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class Phone {
  Phone(FakeFirebaseFirestore db, this.backend)
    : repo = FirestoreRepository(db, createLogin: backend.createLogin, clock: () => seededAt, releaseDelay: Duration.zero) {
    login = FirebaseLogin(db: db, backend: backend, repo: repo);
  }

  final FakeAuthBackend backend;
  final FirestoreRepository repo;
  late final FirebaseLogin login;

  void dispose() {
    login.dispose();
    repo.dispose();
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late FakeAuthBackend accounts;
  final phones = <Phone>[];

  Phone phone() {
    final p = Phone(db, accounts.phone());
    phones.add(p);
    return p;
  }

  setUp(() {
    db = FakeFirebaseFirestore();
    accounts = FakeAuthBackend();
  });

  tearDown(() {
    for (final p in phones) {
      p.dispose();
    }
    phones.clear();
  });

  Future<void> seed() async {
    await seedFirestore(db, demoRepository(clock: () => seededAt));
    for (final l in demoLogins) {
      accounts.addAccount(loginEmail(l.mobile, l.pin), loginPassword(l.mobile, l.pin), seededUid(l.userId));
    }
  }

  group('first use', () {
    test('with no owner yet the app offers setup, and setup signs the owner in', () async {
      final p = phone();
      expect(p.login.starting, isTrue);
      await p.login.start();
      expect(p.login.starting, isFalse);
      expect(p.login.needsOwnerSetup, isTrue);
      expect(p.login.currentUser, isNull);

      expect(
        () => p.login.setUpOwner(nameEn: 'Abhishek', mobile: '98765 43210', pin: '1234', language: AppLanguage.en),
        throwsAppError(AppError.invalidPin),
      );
      expect(
        () => p.login.setUpOwner(nameEn: ' ', mobile: '98765 43210', pin: '123456', language: AppLanguage.en),
        throwsAppError(AppError.nameRequired),
      );
      expect(
        () => p.login.setUpOwner(nameEn: 'Abhishek', mobile: '12345', pin: '123456', language: AppLanguage.en),
        throwsAppError(AppError.invalidMobile),
      );

      final owner = await p.login.setUpOwner(
        nameEn: ' Abhishek ',
        nameGu: 'અભિષેક',
        mobile: '+91 98765 43210',
        pin: '123456',
        language: AppLanguage.gu,
      );
      expect(owner.isAdmin, isTrue);
      expect((owner.nameEn, owner.nameGu, owner.mobile, owner.language), ('Abhishek', 'અભિષેક', '9876543210', AppLanguage.gu));
      expect(p.login.needsOwnerSetup, isFalse);
      expect(p.login.currentUser!.id, owner.id);
      final uid = p.backend.currentUid!;
      expect((await db.doc(ownerDocPath).get()).data(), {'uid': uid, 'userId': owner.id});
      expect((await db.doc(countersDocPath).get()).data(), {'lastJobNumber': 0});
      expect((await db.doc('${Col.logins}/$uid').get()).data(), {'userId': owner.id});

      await pumpEvents();
      expect(p.repo.loading, isFalse);
      expect(p.repo.userById(owner.id)!.isAdmin, isTrue);
      expect(p.repo.workers, isEmpty);
      expect(p.login.currentUser!.nameGu, 'અભિષેક');
    });

    test('the owner can be set up only once', () async {
      final first = phone();
      await first.login.start();
      await first.login.setUpOwner(nameEn: 'Abhishek', mobile: '9876543210', pin: '123456', language: AppLanguage.en);

      final second = phone();
      await second.login.start();
      expect(second.login.needsOwnerSetup, isFalse);
      expect(
        () => second.login.setUpOwner(nameEn: 'Someone', mobile: '9876500000', pin: '654321', language: AppLanguage.en),
        throwsAppError(AppError.setupDone),
      );
      expect(second.backend.currentUid, isNull);
    });

    test('the owner signs in again with the 6-digit PIN and can add a worker who then signs in', () async {
      final first = phone();
      await first.login.start();
      final owner = await first.login.setUpOwner(nameEn: 'Abhishek', mobile: '9876543210', pin: '123456', language: AppLanguage.en);
      await pumpEvents();
      final worker = await first.repo.addWorker(nameEn: 'Ramesh', mobile: '9800000002', pin: '2222', language: AppLanguage.gu);
      expect(first.backend.currentUid, isNotNull, reason: 'adding a worker keeps the owner signed in');
      await first.login.signOut();
      expect(first.login.currentUser, isNull);
      expect(first.repo.userById(owner.id), isNull);

      final again = await first.login.signIn(mobile: '98765 43210', pin: '123456');
      expect(again.id, owner.id);

      final other = phone();
      await other.login.start();
      final signedIn = await other.login.signIn(mobile: '9800000002', pin: '2222');
      expect(signedIn.id, worker.id);
      expect(signedIn.isAdmin, isFalse);
    });
  });

  group('signing in', () {
    setUp(seed);

    test('the owner and workers sign in with their mobile number and PIN', () async {
      final p = phone();
      await p.login.start();
      expect(p.login.needsOwnerSetup, isFalse);
      expect(p.login.currentUser, isNull);

      final owner = await p.login.signIn(mobile: '98000 00001', pin: '111111');
      expect(owner.id, 'owner');
      expect(owner.isAdmin, isTrue);
      await pumpEvents();
      expect(p.repo.workers, hasLength(3));
      await p.login.signOut();
      expect(p.backend.currentUid, isNull);
      expect(p.repo.workers, isEmpty);

      final ramesh = await p.login.signIn(mobile: '9800000002', pin: '2222');
      expect(ramesh.id, 'ramesh');
      await pumpEvents();
      expect(p.repo.jobs.map((j) => j.id), ['j12', 'j9']);
      expect(p.repo.workers.map((w) => w.id), ['ramesh']);
    });

    test('a wrong or badly typed PIN is refused', () async {
      final p = phone();
      await p.login.start();
      expect(() => p.login.signIn(mobile: '9800000002', pin: '2223'), throwsAppError(AppError.wrongLogin));
      expect(() => p.login.signIn(mobile: '9800000002', pin: '22'), throwsAppError(AppError.invalidPin));
      expect(() => p.login.signIn(mobile: '9800000002', pin: '22222'), throwsAppError(AppError.invalidPin));
      expect(() => p.login.signIn(mobile: '98000', pin: '2222'), throwsAppError(AppError.invalidMobile));
      expect(() => p.login.signIn(mobile: '9800000001', pin: '1111'), throwsAppError(AppError.wrongLogin));
      await pumpEvents();
      expect(p.login.currentUser, isNull);
    });

    test('a login that is turned off cannot sign in', () async {
      await db.doc('${Col.users}/suresh').update({'active': false});
      final p = phone();
      await p.login.start();
      expect(() => p.login.signIn(mobile: '9800000003', pin: '3333'), throwsAppError(AppError.loginOff));
      await pumpEvents();
      expect(p.backend.currentUid, isNull);
      expect(p.login.currentUser, isNull);
    });

    test('the phone remembers who signed in last time', () async {
      final p = phone();
      p.backend.currentUid = seededUid('mahesh');
      await p.login.start();
      expect(p.login.currentUser!.id, 'mahesh');
      expect(p.login.starting, isFalse);
    });

    test('a remembered login that no longer counts is signed out', () async {
      await db.doc('${Col.logins}/${seededUid('mahesh')}').delete();
      final p = phone();
      p.backend.currentUid = seededUid('mahesh');
      await p.login.start();
      expect(p.login.currentUser, isNull);
      expect(p.backend.currentUid, isNull);
    });

    test('after a new PIN the old PIN stops working and the new one works', () async {
      final ownerPhone = phone();
      await ownerPhone.login.start();
      await ownerPhone.login.signIn(mobile: '9800000001', pin: '111111');
      await pumpEvents();
      await ownerPhone.repo.resetPin('ramesh', '5555');

      final rameshPhone = phone();
      await rameshPhone.login.start();
      expect(() => rameshPhone.login.signIn(mobile: '9800000002', pin: '2222'), throwsAppError(AppError.wrongLogin));
      await pumpEvents();
      expect(rameshPhone.backend.currentUid, isNull);
      final ramesh = await rameshPhone.login.signIn(mobile: '9800000002', pin: '5555');
      expect(ramesh.id, 'ramesh');
    });

    test('a phone signed in is signed out with a notice when the owner turns the login off', () async {
      final ownerPhone = phone();
      await ownerPhone.login.start();
      await ownerPhone.login.signIn(mobile: '9800000001', pin: '111111');
      final rameshPhone = phone();
      await rameshPhone.login.start();
      await rameshPhone.login.signIn(mobile: '9800000002', pin: '2222');
      await pumpEvents();
      expect(rameshPhone.login.loginEnded, isFalse);

      await ownerPhone.repo.updateWorker(
        'ramesh',
        nameEn: 'Ramesh',
        nameGu: 'રમેશ',
        mobile: '9800000002',
        language: AppLanguage.gu,
        active: false,
      );
      await pumpEvents();
      expect(rameshPhone.login.currentUser, isNull);
      expect(rameshPhone.login.loginEnded, isTrue);
      expect(rameshPhone.backend.currentUid, isNull);
      expect(rameshPhone.repo.jobs, isEmpty);

      // Turned back on, the worker signs in again and the notice goes.
      await ownerPhone.repo.updateWorker(
        'ramesh',
        nameEn: 'Ramesh',
        nameGu: 'રમેશ',
        mobile: '9800000002',
        language: AppLanguage.gu,
        active: true,
      );
      await rameshPhone.login.signIn(mobile: '9800000002', pin: '2222');
      expect(rameshPhone.login.loginEnded, isFalse);
    });
  });
  group('before the rules are published', () {
    // Firebase's starting rules refuse everything. Here only the reads and
    // writes the app makes first are refused, which is what the app sees.
    final refused = FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');

    test('setup is offered and explains that the rules must be pasted first', () async {
      whenCalling(Invocation.method(#get, null)).on(db.doc(ownerDocPath)).thenThrow(refused);
      whenCalling(Invocation.method(#set, null)).on(db.doc(ownerDocPath)).thenThrow(refused);
      final p = phone();
      await p.login.start();
      expect(p.login.needsOwnerSetup, isTrue);
      expect(
        () => p.login.setUpOwner(nameEn: 'Abhishek', mobile: '9876543210', pin: '123456', language: AppLanguage.en),
        throwsAppError(AppError.databaseLocked),
      );
      await pumpEvents();
      expect(p.backend.currentUid, isNull);
      expect(p.login.needsOwnerSetup, isTrue);
    });

    test('signing in explains it too', () async {
      await seed();
      whenCalling(Invocation.method(#get, null)).on(db.doc('${Col.logins}/${seededUid('owner')}')).thenThrow(refused);
      final p = phone();
      await p.login.start();
      expect(() => p.login.signIn(mobile: '9800000001', pin: '111111'), throwsAppError(AppError.databaseLocked));
    });

    test('someone setting up at the same moment as the owner is told the owner exists', () async {
      final first = phone();
      await first.login.start();
      final second = phone();
      await second.login.start();
      expect(second.login.needsOwnerSetup, isTrue);
      // The first phone finishes while the second is making its account, so
      // the rules refuse the second phone's batch.
      second.backend.beforeCreate = () async {
        await first.login.setUpOwner(nameEn: 'Abhishek', mobile: '9876543210', pin: '123456', language: AppLanguage.en);
        whenCalling(Invocation.method(#set, null)).on(db.doc(ownerDocPath)).thenThrow(refused);
      };
      await expectLater(
        second.login.setUpOwner(nameEn: 'Someone', mobile: '9876500000', pin: '654321', language: AppLanguage.en),
        throwsAppError(AppError.setupDone),
      );
      expect(second.login.needsOwnerSetup, isFalse);
      expect(second.backend.currentUid, isNull);
      expect(first.login.currentUser!.nameEn, 'Abhishek');
    });
  });
}
