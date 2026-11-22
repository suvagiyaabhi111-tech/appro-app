// Renders the Google Play phone screenshots from the sample data, in English
// and Gujarati: a 360 × 640 dp phone at 3×, so 1080 × 1920. Not part of the
// normal test run. From the repository root:
//   flutter test tool/screenshots/play_store_test.dart --update-goldens
//   python3 tool/store_screenshots.py
// The first writes tool/screenshots/play/ (ignored by git); the second saves
// them in store/screenshots/ without transparency, which Play needs.
import 'package:appro/app.dart';
import 'package:appro/data/demo_data.dart';
import 'package:appro/data/memory_repository.dart';
import 'package:appro/models/models.dart';
import 'package:appro/ui/admin/job_screen.dart';
import 'package:appro/ui/admin/product_screen.dart';
import 'package:appro/ui/admin/worker_screen.dart';
import 'package:appro/ui/worker/hand_in_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fonts.dart';

void main() {
  final now = DateTime(2026, 11, 23, 16, 10);

  setUpAll(loadRealFonts);

  for (final lang in AppLanguage.values) {
    testWidgets('Play Store screenshots, ${lang.name}', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final repo = demoRepository(clock: () => now);
      final auth = MemoryAuth(repo);
      // Without the try-out look, so no "Sample data" labels in the pictures.
      await tester.pumpWidget(ApproApp(repo: repo, auth: auth, initialLanguage: lang));
      await tester.runAsync(() async {
        await precacheImage(const AssetImage('assets/images/appro_logo.png'), tester.element(find.byType(Scaffold).first));
      });
      await tester.pumpAndSettle();

      Future<void> shot(String name) async {
        await expectLater(find.byType(ApproApp), matchesGoldenFile('play/${lang.name}/$name.png'));
      }

      Future<void> push(Widget screen) async {
        tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute(builder: (_) => screen));
        await tester.pumpAndSettle();
      }

      // The owner's phone.
      final owner = await auth.signIn(mobile: '9800000001', pin: '111111');
      await repo.setLanguage(owner.id, lang);
      await tester.pumpAndSettle();
      await shot('1-home');
      await tester.tap(find.byIcon(Icons.inventory_2_outlined));
      await tester.pumpAndSettle();
      await shot('2-stock');
      await tester.tap(find.byIcon(Icons.category_outlined));
      await tester.pumpAndSettle();
      await shot('3-products');
      await push(const ProductScreen(productId: 'M'));
      await shot('4-recipe');
      await push(const JobScreen(jobId: 'j12'));
      await shot('5-check-hand-in');
      await push(const WorkerScreen(workerId: 'ramesh', showPay: true));
      await shot('6-worker-pay');

      // A worker's phone: quantities only.
      tester.state<NavigatorState>(find.byType(Navigator).first).popUntil((route) => route.isFirst);
      await auth.signOut();
      await tester.pumpAndSettle();
      final worker = await auth.signIn(mobile: '9800000003', pin: '3333');
      await repo.setLanguage(worker.id, lang);
      await tester.pumpAndSettle();
      await shot('7-worker-home');
      await push(const HandInScreen(jobId: 'j11'));
      await tester.enterText(find.byType(TextField).at(0), '40');
      await tester.enterText(find.byType(TextField).at(1), '1');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await shot('8-hand-in');
    });
  }
}
