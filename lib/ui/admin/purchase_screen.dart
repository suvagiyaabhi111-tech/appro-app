import 'package:flutter/material.dart';

import '../../logic/calculations.dart';
import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../view_helpers.dart';
import '../widgets.dart';
import 'material_screen.dart';

/// Records raw material or parts bought. Stock goes up by the quantity.
class PurchaseScreen extends StatefulWidget {
  const PurchaseScreen({super.key, this.materialId});

  final String? materialId;

  @override
  State<PurchaseScreen> createState() => _PurchaseScreenState();
}

class _PurchaseScreenState extends State<PurchaseScreen> {
  String? _materialId;
  final _quantity = TextEditingController();
  final _vendor = TextEditingController();
  final _price = TextEditingController();
  DateTime? _date;

  @override
  void initState() {
    super.initState();
    _materialId = widget.materialId;
  }

  @override
  void dispose() {
    _quantity.dispose();
    _vendor.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final materials = repo.materials;
    final date = _date ?? dateOnly(repo.now());

    if (materials.isEmpty) {
      return Scaffold(
        appBar: AppHeader(title: t.purchaseTitle),
        body: ListView(
          padding: pagePadding,
          children: [
            const SizedBox(height: 12),
            EmptyNote(t.needMaterialFirst),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const MaterialScreen())),
              icon: const Icon(Icons.add),
              label: Text(t.addMaterial),
            ),
          ],
        ),
      );
    }

    final material = repo.materialById(_materialId ?? '') ?? materials.first;
    final qty = material.unit == MaterialUnit.piece ? parseCount(_quantity.text)?.toDouble() : parseDecimal(_quantity.text);
    final quantityOk = qty != null && qty > 0;

    // What changes after saving.
    final matsNow = repo.materialMap;
    final matsAfter = {...matsNow, material.id: material.copyWith(stock: material.stock + (qty ?? 0))};
    final productChanges = <(String, int, int)>[];
    for (final p in repo.productsUsing(material.id)) {
      final before = canMake(p.recipe, matsNow).pieces;
      final after = canMake(p.recipe, matsAfter).pieces;
      if (after != before) productChanges.add((p.label(lang), before, after));
    }

    return Scaffold(
      appBar: AppHeader(title: t.purchaseTitle),
      body: ListView(
        padding: pagePadding,
        children: [
          const SizedBox(height: 12),
          FieldLabel(t.whatBought),
          DropdownButtonFormField<String>(
            initialValue: material.id,
            isExpanded: true,
            decoration: const InputDecoration(),
            style: const TextStyle(fontSize: 17, color: AppColors.ink, fontFamily: appFont),
            items: [
              for (final m in materials)
                DropdownMenuItem(
                  value: m.id,
                  child: Text(
                    '${m.label(lang)} (${m.kind == MaterialKind.raw ? t.kindRaw : t.kindVendor})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) => setState(() => _materialId = id),
          ),
          const SizedBox(height: 16),
          FieldLabel(t.howMany),
          QuantityField(
            controller: _quantity,
            unit: unitWord(material.unit, 2, lang),
            decimal: material.unit != MaterialUnit.piece,
            onChanged: (_) => setState(() {}),
            semanticLabel: t.howMany,
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FieldLabel(t.dateLabel),
                    DateField(value: date, label: t.dateLabel, onChanged: (d) => setState(() => _date = d)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FieldLabel(t.vendorLabel),
                    TextField(
                      controller: _vendor,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        hintText: t.optional,
                        labelText: t.vendorLabel,
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FieldLabel(t.totalPrice),
          MoneyField(controller: _price, hint: t.optional, semanticLabel: t.totalPrice),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            decoration: const BoxDecoration(color: AppColors.goldSoft, borderRadius: BorderRadius.all(Radius.circular(12))),
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t.afterSaving, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  ChangeLine(
                    label: t.inStockLabel(material.label(lang)),
                    before: trimNumber(material.stock),
                    after: quantity(material.stock + (qty ?? 0), material.unit, lang),
                  ),
                  for (final change in productChanges)
                    ChangeLine(label: t.youCanMakeLabel(change.$1), before: count(change.$2), after: pcsText(context, change.$3)),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        children: [
          ActionButton(
            label: t.savePurchase,
            onPressed: !quantityOk
                ? null
                : () async {
                    final navigator = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    final ok = await runAction(
                      context,
                      () => repo.addPurchase(
                        materialId: material.id,
                        quantity: qty,
                        pricePaise: parseRupees(_price.text),
                        vendor: _vendor.text,
                        date: date,
                      ),
                    );
                    if (ok) {
                      navigator.pop();
                      messenger.showSnackBar(SnackBar(content: Text(t.purchaseSaved)));
                    }
                  },
          ),
        ],
      ),
    );
  }
}
