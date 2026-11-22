import 'package:flutter/widgets.dart';

import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import '../logic/calculations.dart';
import '../logic/format.dart';
import '../models/models.dart';
import 'scope.dart';

/// Small read helpers shared by the screens.
extension RepoViews on AppRepository {
  Map<String, MaterialItem> get materialMap => {for (final m in materials) m.id: m};

  List<Product> get activeProducts => products.where((p) => p.active).toList();

  List<AppUser> get activeWorkers => workers.where((w) => w.active).toList();

  CanMake canMakeProduct(Product product, [Map<String, MaterialItem>? materials]) => canMake(product.recipe, materials ?? materialMap);

  List<Job> openJobsOf(String workerId) => jobs.where((j) => j.workerId == workerId && j.isOpen).toList();

  List<Job> jobsOf(String workerId) => jobs.where((j) => j.workerId == workerId).toList();

  int pendingOf(String workerId) => openJobsOf(workerId).fold(0, (sum, j) => sum + j.pending);

  int get pendingAll => jobs.where((j) => j.isOpen).fold(0, (sum, j) => sum + j.pending);

  List<HandIn> handInsOf(String jobId) => handIns.where((h) => h.jobId == jobId).toList();

  List<HandIn> get waitingHandIns {
    final list = handIns.where((h) => h.isWaiting).toList();
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  int waitingOfWorker(String workerId) => handIns.where((h) => h.workerId == workerId && h.isWaiting).fold(0, (sum, h) => sum + h.total);

  PaySummary payOf(String workerId) => paySummary(workerId, payEntries, payments);

  /// Products whose recipe uses a material.
  List<Product> productsUsing(String materialId) =>
      products.where((p) => p.active && p.recipe.any((l) => l.materialId == materialId && l.amount > 0)).toList();

  String userName(String userId, AppLanguage lang) => userById(userId)?.label(lang) ?? '';
}

/// "Today, 4:10 PM", "Yesterday, 9:00 AM" or "20 Nov".
String whenText(L10n t, DateTime at, DateTime now, AppLanguage lang) {
  if (sameDay(at, now)) return t.todayAt(clockTime(at));
  if (sameDay(at, now.subtract(const Duration(days: 1)))) return t.yesterdayAt(clockTime(at));
  return shortDate(at, lang);
}

/// "Today", "Yesterday" or "20 Nov".
String dayText(L10n t, DateTime at, DateTime now, AppLanguage lang) {
  if (sameDay(at, now)) return t.today;
  if (sameDay(at, now.subtract(const Duration(days: 1)))) return t.yesterday;
  return shortDate(at, lang);
}

/// "10 kg Raw material · 200 pcs Part A"
String materialsText(List<MaterialSent> sent, AppLanguage lang) {
  return sent.map((s) => '${s.label(lang)} ${quantity(s.quantity, s.unit, lang)}').join(' · ');
}

/// Pieces with the unit word: "190 pcs" / "190 નંગ".
String pcsText(BuildContext context, int pieces) => context.t.pcs(count(pieces));
