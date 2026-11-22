import 'package:appro/app.dart';
import 'package:appro/data/demo_data.dart';
import 'package:appro/data/memory_repository.dart';
import 'package:appro/models/models.dart';
import 'package:appro/ui/admin/issue_job_screen.dart';
import 'package:appro/ui/admin/job_screen.dart';
import 'package:appro/ui/admin/material_screen.dart';
import 'package:appro/ui/admin/product_screen.dart';
import 'package:appro/ui/admin/purchase_screen.dart';
import 'package:appro/ui/admin/worker_form_screen.dart';
import 'package:appro/ui/admin/worker_screen.dart';
import 'package:appro/ui/setup_screen.dart';
import 'package:appro/ui/worker/hand_in_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final fixedNow = DateTime(2026, 11, 23, 16, 10);

class Harness {
  Harness(this.repo, this.auth);

  final MemoryRepository repo;
  final MemoryAuth auth;
}

Future<Harness> pumpApp(
  WidgetTester tester, {
  AppLanguage lang = AppLanguage.en,
  Size size = const Size(360, 690),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final repo = demoRepository(clock: () => fixedNow);
  final auth = MemoryAuth(repo);
  await tester.pumpWidget(ApproApp(repo: repo, auth: auth, demo: true, initialLanguage: lang));
  await tester.pumpAndSettle();
  return Harness(repo, auth);
}

Future<void> signIn(WidgetTester tester, Harness h, String mobile, String pin, {AppLanguage? lang}) async {
  final user = await h.auth.signIn(mobile: mobile, pin: pin);
  if (lang != null) await h.repo.setLanguage(user.id, lang);
  await tester.pumpAndSettle();
}

/// Opens the ⋮ menu (privacy policy, delete account, sign out) and closes it.
Future<void> openHeaderMenu(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.more_vert).hitTestable().first);
  await tester.pumpAndSettle();
  expect(find.byType(PopupMenuItem<String>), findsNWidgets(3));
  tester.state<NavigatorState>(find.byType(Navigator).first).pop();
  await tester.pumpAndSettle();
}

Future<void> open(WidgetTester tester, Widget screen) async {
  tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute(builder: (_) => screen));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sign in as the owner with mobile and PIN', (tester) async {
    final h = await pumpApp(tester);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '9800000001');
    await tester.enterText(find.byType(TextField).at(1), '1112');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Mobile number or PIN is wrong.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(1), '111111');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(h.auth.currentUser?.id, 'owner');
    expect(find.text('NEEDS YOUR OK'), findsOneWidget);
    expect(find.text('Ramesh handed in 90 pcs'), findsOneWidget);
    expect(find.text('190 pcs pending'), findsOneWidget);
  });

  testWidgets('the sign-in screen starts in Gujarati and switches to English', (tester) async {
    await pumpApp(tester, lang: AppLanguage.gu);
    expect(find.text('લૉગિન કરો'), findsOneWidget);
    expect(find.text('માલ અને કામનો હિસાબ'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('STOCK AND JOB TRACKER'), findsOneWidget);
  });

  testWidgets('owner confirms 88 good + 2 damaged: 10 pending, owed ₹1,256', (tester) async {
    final h = await pumpApp(tester, size: const Size(360, 1400));
    await signIn(tester, h, '9800000001', '111111');
    await tester.tap(find.text('Ramesh handed in 90 pcs'));
    await tester.pumpAndSettle();

    expect(find.text('Pay for the 2 damaged pieces too'), findsOneWidget);
    expect(find.text('88 good × ₹12'), findsOneWidget);
    expect(find.text('₹1,056'), findsOneWidget);

    await tester.tap(find.text('Confirm 88 good, 2 damaged'));
    await tester.pumpAndSettle();

    expect(find.text('Confirmed: 88 good, 2 damaged'), findsOneWidget);
    expect(find.textContaining("Ramesh's app now shows 10 pending."), findsOneWidget);
    expect(find.textContaining('Ramesh is now owed ₹1,256.'), findsOneWidget);
    expect(h.repo.jobById('j12')!.pending, 10);
  });

  testWidgets('owner can pay damaged pieces with the tick box', (tester) async {
    final h = await pumpApp(tester, size: const Size(360, 1400));
    await signIn(tester, h, '9800000001', '111111');
    await open(tester, const JobScreen(jobId: 'j12'));
    await tester.tap(find.text('Pay for the 2 damaged pieces too'));
    await tester.pumpAndSettle();
    expect(find.text('90 pcs × ₹12'), findsOneWidget);
    expect(find.text('₹1,080'), findsOneWidget);
    await tester.tap(find.text('Confirm 88 good, 2 damaged'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ramesh is now owed ₹1,280.'), findsOneWidget);
  });

  testWidgets('worker hands in finished pieces in Gujarati', (tester) async {
    final h = await pumpApp(tester, size: const Size(360, 1400));
    await h.repo.rejectHandIn('h12');
    await signIn(tester, h, '9800000002', '2222');

    expect(find.text('નમસ્તે, રમેશ'), findsOneWidget);
    expect(find.text('તમારી પાસે બાકી'), findsOneWidget);
    expect(find.text('તૈયાર નંગ જમા કરો'), findsOneWidget);
    // Workers never see money.
    expect(find.textContaining('₹'), findsNothing);

    await tester.tap(find.text('તૈયાર નંગ જમા કરો'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('બધા 100'));
    await tester.pumpAndSettle();
    expect(find.text('જમા પછી બાકી રહેશે: 0 નંગ'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '88');
    await tester.pumpAndSettle();
    expect(find.text('જમા પછી બાકી રહેશે: 12 નંગ'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), '2');
    await tester.pumpAndSettle();
    expect(find.text('જમા પછી બાકી રહેશે: 10 નંગ'), findsOneWidget);
    expect(find.text('બધા 98'), findsOneWidget);

    await tester.tap(find.text('માલિકને મોકલો'));
    await tester.pumpAndSettle();
    expect(find.text('90 નંગ મોકલ્યા'), findsOneWidget);
    expect(find.text('88 સારા · 2 ખરાબ'), findsOneWidget);
    final waiting = h.repo.handIns.where((x) => x.isWaiting).single;
    expect(waiting.good, 88);
    expect(waiting.damaged, 2);

    await tester.tap(find.text('મારા કામ પર પાછા જાઓ'));
    await tester.pumpAndSettle();
    expect(find.text('માલિકની મંજૂરી બાકી'), findsWidgets);
  });

  testWidgets('worker switches to English from the header', (tester) async {
    final h = await pumpApp(tester, size: const Size(360, 1400));
    await signIn(tester, h, '9800000002', '2222');
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Ramesh'), findsOneWidget);
    expect(h.repo.userById('ramesh')!.language, AppLanguage.en);
  });

  testWidgets('owner issues a job: stock drops and the worker sees it', (tester) async {
    final h = await pumpApp(tester, size: const Size(360, 1600));
    await signIn(tester, h, '9800000001', '111111');
    await open(tester, const IssueJobScreen(workerId: 'suresh', productId: 'S'));
    expect(find.text('Issue 100 pcs to Suresh'), findsOneWidget);
    expect(find.text('100 pcs = ₹1,100 for this job'), findsOneWidget);
    await tester.tap(find.text('Issue 100 pcs to Suresh'));
    await tester.pumpAndSettle();
    expect(h.repo.jobs.first.number, 13);
    expect(h.repo.materialById('raw')!.stock, closeTo(6.66, 0.001));
    expect(h.repo.materialById('partA')!.stock, 200);
    expect(h.repo.jobRate(h.repo.jobs.first.id), 1100);
  });

  testWidgets('owner adds a purchase and Size XL can be made again', (tester) async {
    final h = await pumpApp(tester, size: const Size(360, 1400));
    await signIn(tester, h, '9800000001', '111111');
    await open(tester, const PurchaseScreen(materialId: 'partB'));
    await tester.enterText(find.byType(TextField).first, '300');
    await tester.pumpAndSettle();
    expect(find.text('Size XL you can make'), findsOneWidget);
    await tester.tap(find.text('Save purchase'));
    await tester.pumpAndSettle();
    expect(h.repo.materialById('partB')!.stock, 300);
  });

  group('every screen fits a small phone', () {
    for (final lang in AppLanguage.values) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('${lang.name}, text ×$scale', (tester) async {
          final h = await pumpApp(tester, lang: lang, size: const Size(360, 2400), textScale: scale);
          // Sign-in screen with sample logins, and the owner's first-use setup.
          expect(find.byType(TextField), findsNWidgets(2));
          await open(tester, const SetupScreen());
          tester.state<NavigatorState>(find.byType(Navigator).first).pop();
          await tester.pumpAndSettle();

          await signIn(tester, h, '9800000001', '111111', lang: lang);
          await openHeaderMenu(tester);
          for (final tab in [Icons.inventory_2_outlined, Icons.category_outlined, Icons.groups_outlined, Icons.home_outlined]) {
            await tester.tap(find.byIcon(tab));
            await tester.pumpAndSettle();
          }
          final screens = <Widget>[
            const PurchaseScreen(),
            const MaterialScreen(),
            const MaterialScreen(materialId: 'raw'),
            const ProductScreen(),
            const ProductScreen(productId: 'XL'),
            const IssueJobScreen(),
            const JobScreen(jobId: 'j12'),
            const JobScreen(jobId: 'j9'),
            const WorkerFormScreen(),
            const WorkerFormScreen(workerId: 'ramesh'),
            const WorkerScreen(workerId: 'ramesh'),
            const WorkerScreen(workerId: 'ramesh', showPay: true),
          ];
          for (final screen in screens) {
            await open(tester, screen);
            tester.state<NavigatorState>(find.byType(Navigator).first).pop();
            await tester.pumpAndSettle();
          }

          await h.auth.signOut();
          await tester.pumpAndSettle();
          await signIn(tester, h, '9800000003', '3333', lang: lang);
          await openHeaderMenu(tester);
          await open(tester, const HandInScreen(jobId: 'j11'));
        });
      }
    }
  });
}
