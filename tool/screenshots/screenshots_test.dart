// Renders the main screens with the real fonts, for reviewing the design.
// Not part of the normal test run. From the repository root:
//   flutter test tool/screenshots/screenshots_test.dart --update-goldens
// The pictures land in tool/screenshots/shots/ (ignored by git).
import 'dart:io';

import 'package:appro/app.dart';
import 'package:appro/data/demo_data.dart';
import 'package:appro/data/memory_repository.dart';
import 'package:appro/models/models.dart';
import 'package:appro/ui/admin/issue_job_screen.dart';
import 'package:appro/ui/admin/job_screen.dart';
import 'package:appro/ui/admin/product_screen.dart';
import 'package:appro/ui/admin/purchase_screen.dart';
import 'package:appro/ui/admin/worker_form_screen.dart';
import 'package:appro/ui/admin/worker_screen.dart';
import 'package:appro/ui/worker/hand_in_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  final hind = FontLoader('HindVadodara');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    hind.addFont(rootBundle.load('assets/fonts/HindVadodara-$w.ttf'));
  }
  await hind.load();
  await (FontLoader('Saira')..addFont(rootBundle.load('assets/fonts/Saira-Italic-Variable.ttf'))).load();
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '/root/sdk/flutter';
  final icons = File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync();
  await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.view(icons.buffer)))).load();
}

void main() {
  final now = DateTime(2026, 11, 23, 16, 10);
  late MemoryRepository repo;
  late MemoryAuth auth;

  setUpAll(_loadFonts);

  Future<void> start(WidgetTester tester, {AppLanguage lang = AppLanguage.en, double height = 844}) async {
    tester.view.physicalSize = Size(390 * 2, height * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    repo = demoRepository(clock: () => now);
    auth = MemoryAuth(repo);
    await tester.pumpWidget(ApproApp(repo: repo, auth: auth, demo: true, initialLanguage: lang));
    await tester.runAsync(() async {
      final element = tester.element(find.byType(Scaffold).first);
      await precacheImage(const AssetImage('assets/images/appro_logo.png'), element);
    });
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) async {
    await expectLater(find.byType(ApproApp), matchesGoldenFile('shots/$name.png'));
  }

  Future<void> push(WidgetTester tester, Widget screen) async {
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute(builder: (_) => screen));
    await tester.pumpAndSettle();
  }

  testWidgets('owner screens', (tester) async {
    await start(tester, lang: AppLanguage.gu);
    await shot('01-login-gu');
    await auth.signIn(mobile: '9800000001', pin: '111111');
    await tester.pumpAndSettle();
    await shot('02-owner-home');
    await tester.tap(find.byIcon(Icons.inventory_2_outlined));
    await tester.pumpAndSettle();
    await shot('03-stock');
    await tester.tap(find.byIcon(Icons.category_outlined));
    await tester.pumpAndSettle();
    await shot('04-products');
    await tester.tap(find.byIcon(Icons.groups_outlined));
    await tester.pumpAndSettle();
    await shot('05-workers');
    await push(tester, const ProductScreen(productId: 'M'));
    await shot('06-recipe');
    await push(tester, const IssueJobScreen(workerId: 'ramesh', productId: 'M'));
    await shot('07-issue-job');
    await push(tester, const JobScreen(jobId: 'j12'));
    await shot('08-job-confirm');
    await tester.tap(find.text('Confirm 88 good, 2 damaged'));
    await tester.pumpAndSettle();
    await shot('09-job-confirmed');
    await push(tester, const WorkerScreen(workerId: 'ramesh', showPay: true));
    await shot('10-worker-pay');
    await push(tester, const PurchaseScreen(materialId: 'partB'));
    await tester.enterText(find.byType(TextField).first, '300');
    await tester.pumpAndSettle();
    await shot('11-purchase');
    await push(tester, const WorkerFormScreen());
    await shot('12-add-worker');
    await push(tester, const WorkerScreen(workerId: 'mahesh', showPay: true));
    await tester.tap(find.text('Record payment'));
    await tester.pumpAndSettle();
    await shot('18-record-payment');
  });

  testWidgets('worker screens', (tester) async {
    await start(tester, lang: AppLanguage.gu, height: 900);
    await repo.rejectHandIn('h12');
    await auth.signIn(mobile: '9800000002', pin: '2222');
    await tester.pumpAndSettle();
    await shot('13-worker-home-gu');
    await push(tester, const HandInScreen(jobId: 'j12'));
    await tester.enterText(find.byType(TextField).at(0), '88');
    await tester.enterText(find.byType(TextField).at(1), '2');
    await tester.pumpAndSettle();
    await shot('14-hand-in-gu');
    await tester.tap(find.text('માલિકને મોકલો'));
    await tester.pumpAndSettle();
    await shot('15-hand-in-sent-gu');
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    final waiting = repo.handIns.firstWhere((h) => h.isWaiting);
    await repo.confirmHandIn(waiting.id, good: 88, damaged: 2, payDamaged: false);
    await tester.pumpAndSettle();
    await shot('16-worker-after-gu');
    await repo.setLanguage('ramesh', AppLanguage.en);
    await tester.pumpAndSettle();
    await shot('17-worker-after-en');
  });
}
