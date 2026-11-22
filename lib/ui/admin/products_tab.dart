import 'package:flutter/material.dart';

import '../../logic/calculations.dart';
import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../view_helpers.dart';
import '../widgets.dart';
import 'admin_shell.dart';
import 'product_screen.dart';

/// Final products (mostly sizes) and how many each can make from stock.
class ProductsTab extends StatelessWidget {
  const ProductsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final repo = context.repo;
    final materials = repo.materialMap;
    final active = repo.products.where((p) => p.active).toList();
    final off = repo.products.where((p) => !p.active).toList();

    return Scaffold(
      appBar: AppHeader(
        title: t.productsTitle,
        subtitle: t.productsCount('${active.length}', '$maxActiveProducts'),
        actions: ownerHeaderActions(context),
      ),
      body: ListView(
        padding: pagePadding,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Text(t.productsHint, style: const TextStyle(fontSize: 15, color: AppColors.muted)),
          ),
          for (final p in active) ...[const SizedBox(height: 10), _ProductCard(product: p, materials: materials)],
          if (active.isEmpty) ...[const SizedBox(height: 10), EmptyNote(t.noProductsYet)],
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () {
              if (active.length >= maxActiveProducts) {
                showMessage(context, t.errProductLimit('$maxActiveProducts'));
                return;
              }
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProductScreen()));
            },
            icon: const Icon(Icons.add),
            label: Text(t.addProduct),
          ),
          if (off.isNotEmpty) ...[
            SectionTitle(t.offProducts),
            for (final p in off) ...[_ProductCard(product: p, materials: materials), const SizedBox(height: 10)],
          ],
        ],
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.materials});

  final Product product;
  final Map<String, MaterialItem> materials;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final result = canMake(product.recipe, materials);
    final limiting = result.limitingMaterialId == null ? null : materials[result.limitingMaterialId];
    final names = product.nameGu.isNotEmpty && product.nameGu != product.nameEn ? '${product.nameEn} · ${product.nameGu}' : product.nameEn;
    String sub;
    if (!result.hasRecipe) {
      sub = t.noRecipe;
    } else if (limiting != null && limiting.stock <= 0) {
      sub = t.runsOutFirst(t.noneLeft(limiting.label(lang)));
    } else {
      sub = t.runsOutFirst(limiting?.label(lang) ?? '');
    }
    return AppCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProductScreen(productId: product.id))),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(names, style: Theme.of(context).textTheme.titleSmall)),
                    if (!product.active) ...[const SizedBox(width: 8), StatusChip(t.productOff)],
                  ],
                ),
                Text(sub, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                result.hasRecipe ? count(result.pieces) : '—',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: result.hasRecipe && result.pieces == 0 ? AppColors.red : AppColors.rust,
                  height: 1.1,
                ),
              ),
              Text(t.canMakeShort, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
            ],
          ),
          const Icon(Icons.chevron_right, color: AppColors.muted),
        ],
      ),
    );
  }
}
