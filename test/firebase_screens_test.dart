// The real app (Firebase sign-in and data, here on a fake Firestore) through
// its screens, on a 360 dp phone at text size 1.3 in both languages: first
// use with the owner's setup, and a worker signed out when their login is
// turned off.
import 'package:appro/app.dart';
import 'package:appro/data/demo_data.dart';
import 'package:appro/data/firebase/firebase_login.dart';
import 'package:appro/data/firebase/firestore_repository.dart';
import 'package:appro/data/firebase/schema.dart';
import 'package:appro/l10n/app_localizations.dart';
import 'package:appro/logic/links.dart';
import 'package:appro/models/models.dart';
import 'package:appro/ui/admin/admin_shell.dart';
import 'package:appro/ui/login_screen.dart';
import 'package:appro/ui/scope.dart';
import 'package:appro/ui/setup_screen.dart';
import 'package:appro/ui/widgets.dart';
import 'package:appro/ui/worker/worker_home.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_auth_backend.dart';
import 'support/fake_url_launcher.dart';
import 'support/firestore_seed.dart';

final fixedNow = DateTime(2026, 11, 23, 16, 10);

class RealApp {
  RealApp(this.db, this.backend)
    : repo = FirestoreRepository(db, createLogin: backend.createLogin, clock: () => fixedNow, releaseDelay: Duration.zero) {
    login = FirebaseLogin(db: db, backend: backend, repo: repo);
  }

  final FakeFirebaseFirestore db;
  final FakeAuthBackend backend;
  final FirestoreRepository repo;
  late final FirebaseLogin login;
}

Future<RealApp> pumpRealApp(WidgetTester tester, FakeFirebaseFirestore db, FakeAuthBackend backend, AppLanguage lang) async {
  tester.view.physicalSize = const Size(360, 1600) * 3;
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final app = RealApp(db, backend);
  await tester.pumpWidget(ApproRoot(repo: app.repo, auth: app.login, initialLanguage: lang));
  await tester.pump();
  expect(find.byType(StartScreen), findsOneWidget);
  await app.login.start();
  await tester.pumpAndSettle();
  return app;
}

void main() {
  for (final lang in AppLanguage.values) {
    final t = lookupL10n(Locale(lang.code));

    testWidgets('first use (${lang.name}): the owner sets up their login and lands on the home screen', (tester) async {
      final app = await pumpRealApp(tester, FakeFirebaseFirestore(), FakeAuthBackend(), lang);
      expect(find.byType(LoginScreen), findsOneWidget);
      await tester.tap(find.text(t.setupLink));
      await tester.pumpAndSettle();
      expect(find.byType(SetupScreen), findsOneWidget);

      final fields = find.descendant(of: find.byType(SetupScreen), matching: find.byType(TextField));
      await tester.enterText(fields.at(0), 'Abhishek');
      await tester.enterText(fields.at(2), '98765 43210');
      await tester.enterText(fields.at(3), '123456');
      await tester.enterText(fields.at(4), '123465');
      await tester.tap(find.text(t.setupCreate));
      await tester.pumpAndSettle();
      expect(find.text(t.errPinMismatch), findsOneWidget);

      await tester.enterText(fields.at(4), '123456');
      await tester.tap(find.text(t.setupCreate));
      await tester.pumpAndSettle();
      expect(find.byType(SetupScreen), findsNothing);
      expect(find.byType(LoginScreen), findsNothing);
      expect(app.login.currentUser!.isAdmin, isTrue);
      expect(app.login.currentUser!.mobile, '9876543210');
      expect((await app.db.doc(ownerDocPath).get()).exists, isTrue);
    });

    testWidgets('a worker (${lang.name}) is signed out with a notice when the owner turns their login off', (tester) async {
      final db = FakeFirebaseFirestore();
      final backend = FakeAuthBackend();
      await seedFirestore(db, demoRepository(clock: () => fixedNow));
      for (final l in demoLogins) {
        backend.addAccount(loginEmail(l.mobile, l.pin), loginPassword(l.mobile, l.pin), seededUid(l.userId));
      }
      await db.doc('${Col.users}/ramesh').update({'language': lang.code});
      backend.currentUid = seededUid('ramesh');
      final app = await pumpRealApp(tester, db, backend, lang);
      expect(find.byType(WorkerHome), findsOneWidget);
      expect(find.text(t.setupLink), findsNothing);

      await db.doc('${Col.users}/ramesh').update({'active': false});
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text(t.loginEnded), findsOneWidget);
      expect(app.login.currentUser, isNull);
    });

    testWidgets("Google's review login (${lang.name}) opens the sample data and never touches the real records", (tester) async {
      final db = FakeFirebaseFirestore();
      await seedFirestore(db, demoRepository(clock: () => fixedNow));
      final before = db.dump();
      final app = await pumpRealApp(tester, db, FakeAuthBackend(), lang);
      expect(find.byType(LoginScreen), findsOneWidget);

      await signInWith(tester, t, '98000 00001', '111111');
      expect(find.byType(AdminShell), findsOneWidget);
      expect(find.text(t.demoTitle), findsOneWidget);
      expect(AppScope.of(tester.element(find.byType(AdminShell))).demo, isTrue);
      expect(app.login.currentUser, isNull);

      // A change in the sample data stays on this phone.
      final scope = AppScope.of(tester.element(find.byType(AdminShell)));
      await scope.repo.addPurchase(materialId: 'partB', quantity: 300, date: fixedNow);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert).hitTestable().first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.signOut));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text(t.signIn), findsOneWidget);
      expect(find.text(t.demoBody), findsNothing);
      expect(AppScope.of(tester.element(find.byType(LoginScreen))).demo, isFalse);
      expect(db.dump(), before);
    });

    testWidgets('a real account (${lang.name}) with a sample mobile number and PIN still opens the real records', (tester) async {
      final db = FakeFirebaseFirestore();
      final backend = FakeAuthBackend();
      await seedFirestore(db, demoRepository(clock: () => fixedNow));
      final ramesh = demoLogins.firstWhere((l) => l.userId == 'ramesh');
      backend.addAccount(loginEmail(ramesh.mobile, ramesh.pin), loginPassword(ramesh.mobile, ramesh.pin), seededUid('ramesh'));
      final app = await pumpRealApp(tester, db, backend, lang);

      await signInWith(tester, t, ramesh.mobile, ramesh.pin);
      expect(find.byType(WorkerHome), findsOneWidget);
      expect(app.login.currentUser?.id, 'ramesh');
      expect(AppScope.of(tester.element(find.byType(WorkerHome))).demo, isFalse);
    });

    testWidgets('the privacy policy and the account deletion page open in the browser (${lang.name})', (tester) async {
      final launcher = FakeUrlLauncher.install();
      await pumpRealApp(tester, FakeFirebaseFirestore(), FakeAuthBackend(), lang);
      await tester.ensureVisible(find.text(t.privacyPolicy));
      await tester.tap(find.text(t.privacyPolicy));
      await tester.pumpAndSettle();
      expect(launcher.opened, ['$privacyPolicyUrl#${lang.code}']);

      // Once signed in, both are in the header menu.
      await signInWith(tester, t, '9800000001', '111111');
      Future<void> fromMenu(String item) async {
        await tester.tap(find.byIcon(Icons.more_vert).hitTestable().first);
        await tester.pumpAndSettle();
        await tester.tap(find.text(item));
        await tester.pumpAndSettle();
      }

      await fromMenu(t.deleteAccount);
      await fromMenu(t.privacyPolicy);
      expect(launcher.opened, ['$privacyPolicyUrl#${lang.code}', '$deleteAccountUrl#${lang.code}', '$privacyPolicyUrl#${lang.code}']);

      launcher.works = false;
      await fromMenu(t.privacyPolicy);
      expect(find.text(t.linkFailed), findsOneWidget);
    });
  }
}

Future<void> signInWith(WidgetTester tester, L10n t, String mobile, String pin) async {
  final fields = find.descendant(of: find.byType(LoginScreen), matching: find.byType(TextField));
  await tester.enterText(fields.at(0), mobile);
  await tester.enterText(fields.at(1), pin);
  await tester.tap(find.text(t.signIn));
  await tester.pumpAndSettle();
}
