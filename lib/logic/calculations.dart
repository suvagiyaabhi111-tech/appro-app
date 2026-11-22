import 'dart:math' as math;

import '../models/models.dart';

/// Allowance for floating point noise, so 1.5 kg × 10 counts as 15 pieces
/// and not 14.999999.
const double _eps = 1e-9;

/// The most products the owner keeps switched on at once.
const int maxActiveProducts = 10;

/// Pieces that [stock] of a material allows, for one recipe line.
/// Returns null when the line doesn't limit anything (amount 0 or less).
int? piecesAllowed({required double stock, required RecipeMode mode, required double amount}) {
  if (amount <= 0) return null;
  if (stock <= 0) return 0;
  final raw = mode == RecipeMode.piecesPerUnit ? stock * amount : stock / amount;
  return (raw + _eps).floor();
}

/// Result of [canMake]: how many pieces today's stock allows, and which
/// material runs out first.
class CanMake {
  const CanMake({required this.pieces, this.limitingMaterialId, this.hasRecipe = true});

  const CanMake.noRecipe() : pieces = 0, limitingMaterialId = null, hasRecipe = false;

  final int pieces;
  final String? limitingMaterialId;

  /// False when the product has no usable recipe line yet.
  final bool hasRecipe;
}

/// How many pieces of [recipe] the stock allows, if only this product were
/// made: the smallest result across its materials.
CanMake canMake(List<RecipeLine> recipe, Map<String, MaterialItem> materials) {
  int? best;
  String? limiting;
  for (final line in recipe) {
    final material = materials[line.materialId];
    if (material == null) continue;
    final allowed = piecesAllowed(stock: material.stock, mode: material.recipeMode, amount: line.amount);
    if (allowed == null) continue;
    if (best == null || allowed < best) {
      best = allowed;
      limiting = material.id;
    }
  }
  if (best == null) return const CanMake.noRecipe();
  return CanMake(pieces: best, limitingMaterialId: limiting);
}

/// Rounds a quantity of material up to what can be handed over: kg to the
/// nearest 10 grams, sheets and counted parts to whole units.
double roundUpForUnit(double value, MaterialUnit unit) {
  if (value <= 0) return 0;
  switch (unit) {
    case MaterialUnit.kg:
      return (value * 100 - _eps).ceil() / 100;
    case MaterialUnit.sheet:
    case MaterialUnit.piece:
      return (value - _eps).ceilToDouble();
  }
}

/// Material needed to make [pieces] by one recipe line, rounded up.
double materialNeeded({required int pieces, required MaterialUnit unit, required double amount}) {
  if (pieces <= 0 || amount <= 0) return 0;
  final mode = unit == MaterialUnit.piece ? RecipeMode.unitsPerPiece : RecipeMode.piecesPerUnit;
  final raw = mode == RecipeMode.piecesPerUnit ? pieces / amount : pieces * amount;
  return roundUpForUnit(raw, unit);
}

/// The material to send for a job of [pieces], worked out from [recipe].
List<MaterialSent> materialsForJob({required int pieces, required List<RecipeLine> recipe, required Map<String, MaterialItem> materials}) {
  final result = <MaterialSent>[];
  for (final line in recipe) {
    final material = materials[line.materialId];
    if (material == null || line.amount <= 0) continue;
    result.add(
      MaterialSent(
        materialId: material.id,
        nameEn: material.nameEn,
        nameGu: material.nameGu,
        unit: material.unit,
        quantity: materialNeeded(pieces: pieces, unit: material.unit, amount: line.amount),
      ),
    );
  }
  return result;
}

/// Pay for a confirmed hand-in, in paise.
int payForHandIn({required int good, required int damaged, required bool payDamaged, required int ratePaise}) {
  final pieces = good + (payDamaged ? damaged : 0);
  return pieces * math.max(0, ratePaise);
}

/// Totals of one worker's pay, in paise.
class PaySummary {
  const PaySummary({required this.earnedPaise, required this.paidPaise});

  final int earnedPaise;
  final int paidPaise;

  int get owedPaise => earnedPaise - paidPaise;
}

PaySummary paySummary(String workerId, Iterable<PayEntry> entries, Iterable<Payment> payments) {
  var earned = 0;
  var paid = 0;
  for (final e in entries) {
    if (e.workerId == workerId) earned += e.amountPaise;
  }
  for (final p in payments) {
    if (p.workerId == workerId) paid += p.amountPaise;
  }
  return PaySummary(earnedPaise: earned, paidPaise: paid);
}

/// Pieces a worker has handed in that wait for the owner's OK, for one job.
int waitingPieces(String jobId, Iterable<HandIn> handIns) {
  var total = 0;
  for (final h in handIns) {
    if (h.jobId == jobId && h.isWaiting) total += h.total;
  }
  return total;
}

/// Pieces a worker can still hand in for [job]: pending minus what already
/// waits for the owner.
int availableToHandIn(Job job, Iterable<HandIn> handIns) {
  final left = job.pending - waitingPieces(job.id, handIns);
  return left < 0 ? 0 : left;
}
