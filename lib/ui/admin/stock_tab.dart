import 'package:flutter/material.dart';

import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../view_helpers.dart';
import '../widgets.dart';
import 'admin_shell.dart';
import 'material_screen.dart';
import 'purchase_screen.dart';

/// Materials in stock and recent purchases.
class StockTab extends StatelessWidget {
  const StockTab({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final materials = repo.materials;
    final purchases = repo.purchases.take(20).toList();
    final now = repo.now();

    return Scaffold(
      appBar: AppHeader(title: t.stockTitle, subtitle: t.materialsCount('${materials.length}'), actions: ownerHeaderActions(context)),
      body: ListView(
        padding: pagePadding,
        children: [
          SectionTitle(t.materialsHeading),
          if (materials.isEmpty)
            EmptyNote(t.noMaterials)
          else
            CardList(
              children: [
                for (final m in materials)
                  Builder(
                    builder: (context) {
                      final usedBy = repo.productsUsing(m.id);
                      final kind = m.kind == MaterialKind.raw ? t.kindRaw : t.kindVendor;
                      final used = usedBy.isEmpty ? t.notUsed : t.usedIn(usedBy.map((p) => p.label(lang)).join(', '));
                      Widget? warning;
                      if (m.stock < 0) {
                        warning = NoteBox(text: t.belowZeroWarn, tone: NoteTone.warning);
                      } else if (m.stock <= 0 && usedBy.isNotEmpty) {
                        warning = NoteBox(text: t.outOfStockWarn(usedBy.map((p) => p.label(lang)).join(', ')), tone: NoteTone.warning);
                      }
                      return ListRow(
                        title: m.label(lang),
                        subtitle: '$kind · $used',
                        value: quantity(m.stock, m.unit, lang),
                        valueColor: m.stock <= 0 ? AppColors.red : null,
                        below: warning,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MaterialScreen(materialId: m.id))),
                      );
                    },
                  ),
              ],
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MaterialScreen())),
            icon: const Icon(Icons.add),
            label: Text(t.addMaterial),
          ),
          SectionTitle(t.recentPurchases),
          if (purchases.isEmpty)
            EmptyNote(t.noPurchases)
          else
            CardList(
              children: [
                for (final p in purchases)
                  Builder(
                    builder: (context) {
                      final m = repo.materialById(p.materialId);
                      if (m == null) return const SizedBox.shrink();
                      final details = [
                        dayText(t, p.date, now, lang),
                        if (p.opening) t.openingStock,
                        if (p.vendor.isNotEmpty) p.vendor,
                        if (p.pricePaise != null) rupees(p.pricePaise!),
                      ].join(' · ');
                      return ListRow(
                        title: m.label(lang),
                        subtitle: details,
                        value: '+${quantity(p.quantity, m.unit, lang)}',
                        valueColor: AppColors.green,
                        onTap: () => showPurchaseSheet(context, p),
                      );
                    },
                  ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        children: [
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PurchaseScreen())),
            icon: const Icon(Icons.add),
            label: Text(t.addPurchase),
          ),
        ],
      ),
    );
  }
}

/// Details of one purchase, with a way to delete a wrong one.
Future<void> showPurchaseSheet(BuildContext context, Purchase purchase) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      final t = sheetContext.t;
      final lang = sheetContext.lang;
      final repo = sheetContext.repo;
      final m = repo.materialById(purchase.materialId);
      if (m == null) return const SizedBox.shrink();
      Widget row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 15)),
            ),
            Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ],
        ),
      );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t.purchaseDetails, style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 12),
              row(t.whatBought, m.label(lang)),
              row(t.howMany, quantity(purchase.quantity, m.unit, lang)),
              row(t.dateLabel, fullDate(purchase.date, lang)),
              if (purchase.opening) row(t.typeLabel, t.openingStock),
              if (purchase.vendor.isNotEmpty) row(t.vendorLabel, purchase.vendor),
              if (purchase.pricePaise != null) row(t.priceLabel, rupees(purchase.pricePaise!)),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.red,
                  side: const BorderSide(color: AppColors.red, width: 2),
                ),
                icon: const Icon(Icons.delete_outline),
                label: Text(t.deletePurchase),
                onPressed: () async {
                  final after = m.stock - purchase.quantity;
                  final yes = await confirmDialog(
                    sheetContext,
                    title: t.deletePurchaseQ,
                    body: t.stockChange(m.label(lang), quantity(m.stock, m.unit, lang), quantity(after, m.unit, lang)),
                    yes: t.delete,
                    danger: true,
                  );
                  if (!yes || !sheetContext.mounted) return;
                  final navigator = Navigator.of(sheetContext);
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await runAction(sheetContext, () => repo.deletePurchase(purchase.id));
                  if (ok) {
                    navigator.pop();
                    messenger.showSnackBar(SnackBar(content: Text(t.purchaseDeleted)));
                  }
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
