import 'package:flutter/material.dart';

import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets.dart';
import 'purchase_screen.dart';

/// Adds a material (raw material or vendor part), or renames one.
class MaterialScreen extends StatefulWidget {
  const MaterialScreen({super.key, this.materialId});

  /// Null to add a new material.
  final String? materialId;

  @override
  State<MaterialScreen> createState() => _MaterialScreenState();
}

class _MaterialScreenState extends State<MaterialScreen> {
  final _nameEn = TextEditingController();
  final _nameGu = TextEditingController();
  final _opening = TextEditingController();
  MaterialKind _kind = MaterialKind.raw;
  MaterialUnit _unit = MaterialUnit.kg;
  bool _unitTouched = false;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final existing = widget.materialId == null ? null : AppScope.of(context).repo.materialById(widget.materialId!);
    if (existing != null) {
      _nameEn.text = existing.nameEn;
      _nameGu.text = existing.nameGu;
      _kind = existing.kind;
      _unit = existing.unit;
    }
  }

  @override
  void dispose() {
    _nameEn.dispose();
    _nameGu.dispose();
    _opening.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final existing = widget.materialId == null ? null : repo.materialById(widget.materialId!);
    final isNew = existing == null;

    String unitName(MaterialUnit u) => switch (u) {
      MaterialUnit.kg => t.unitKgName,
      MaterialUnit.sheet => t.unitSheetName,
      MaterialUnit.piece => t.unitPieceName,
    };

    return Scaffold(
      appBar: AppHeader(title: isNew ? t.materialNew : t.materialEdit, subtitle: existing?.label(lang)),
      body: ListView(
        padding: pagePadding,
        children: [
          const SizedBox(height: 12),
          FieldLabel(t.nameLabel),
          TextField(
            controller: _nameEn,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: t.nameLabel, floatingLabelBehavior: FloatingLabelBehavior.never),
          ),
          const SizedBox(height: 16),
          FieldLabel(t.nameGuLabel, help: t.nameGuHelp),
          TextField(
            controller: _nameGu,
            decoration: InputDecoration(hintText: t.optional, labelText: t.nameGuLabel, floatingLabelBehavior: FloatingLabelBehavior.never),
          ),
          const SizedBox(height: 16),
          FieldLabel(t.typeLabel),
          ChoiceBoxes<MaterialKind>(
            options: [(MaterialKind.raw, t.kindRaw), (MaterialKind.vendor, t.kindVendor)],
            value: _kind,
            onChanged: (k) => setState(() {
              _kind = k;
              if (isNew && !_unitTouched) _unit = k == MaterialKind.vendor ? MaterialUnit.piece : MaterialUnit.kg;
            }),
          ),
          const SizedBox(height: 16),
          FieldLabel(t.unitLabel, help: isNew ? null : t.unitLocked),
          if (isNew)
            SegmentedButton<MaterialUnit>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                minimumSize: const Size(48, 48),
                selectedBackgroundColor: AppColors.rust,
                selectedForegroundColor: Colors.white,
                foregroundColor: AppColors.ink,
                backgroundColor: Colors.white,
                side: const BorderSide(color: AppColors.border),
                textStyle: const TextStyle(fontFamily: appFont, fontSize: 16, fontWeight: FontWeight.w600),
              ),
              segments: [for (final u in MaterialUnit.values) ButtonSegment(value: u, label: Text(unitName(u)))],
              selected: {_unit},
              onSelectionChanged: (s) => setState(() {
                _unit = s.first;
                _unitTouched = true;
              }),
            )
          else
            AppCard(
              child: Text(unitName(_unit), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ),
          if (isNew) ...[
            const SizedBox(height: 16),
            FieldLabel(t.stockNow, help: t.stockNowHelp),
            QuantityField(
              controller: _opening,
              unit: unitWord(_unit, 2, lang),
              decimal: _unit != MaterialUnit.piece,
              hint: '0',
              semanticLabel: t.stockNow,
            ),
          ] else ...[
            const SizedBox(height: 20),
            AppCard(
              child: Row(
                children: [
                  Expanded(child: Text(t.inStockLabel(existing.label(lang)), style: const TextStyle(fontSize: 16))),
                  Text(quantity(existing.stock, existing.unit, lang), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PurchaseScreen(materialId: existing.id))),
              icon: const Icon(Icons.add),
              label: Text(t.addPurchase),
            ),
          ],
        ],
      ),
      bottomNavigationBar: BottomBar(
        children: [
          ActionButton(
            label: t.saveMaterial,
            onPressed: () async {
              final navigator = Navigator.of(context);
              final messenger = ScaffoldMessenger.of(context);
              final ok = await runAction(context, () async {
                if (isNew) {
                  final opening = _unit == MaterialUnit.piece ? parseCount(_opening.text)?.toDouble() : parseDecimal(_opening.text);
                  await repo.addMaterial(nameEn: _nameEn.text, nameGu: _nameGu.text, kind: _kind, unit: _unit, openingStock: opening ?? 0);
                } else {
                  await repo.updateMaterial(existing.id, nameEn: _nameEn.text, nameGu: _nameGu.text, kind: _kind);
                }
              });
              if (ok) {
                navigator.pop();
                messenger.showSnackBar(SnackBar(content: Text(t.materialSaved)));
              }
            },
          ),
        ],
      ),
    );
  }
}
