import 'package:flutter/material.dart';

import '../../logic/calculations.dart';
import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../view_helpers.dart';
import '../widgets.dart';

/// A product's name and recipe: how many pieces each material makes. The
/// "can make" total updates as numbers change.
class ProductScreen extends StatefulWidget {
  const ProductScreen({super.key, this.productId});

  /// Null to add a new product.
  final String? productId;

  @override
  State<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen> {
  final _nameEn = TextEditingController();
  final _nameGu = TextEditingController();
  final List<RecipeLine> _lines = [];
  bool _active = true;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final existing = widget.productId == null ? null : AppScope.of(context).repo.productById(widget.productId!);
    if (existing != null) {
      _nameEn.text = existing.nameEn;
      _nameGu.text = existing.nameGu;
      _lines.addAll(existing.recipe);
      _active = existing.active;
    }
  }

  @override
  void dispose() {
    _nameEn.dispose();
    _nameGu.dispose();
    super.dispose();
  }

  Future<void> _addLine(List<MaterialItem> available) async {
    final t = context.t;
    final lang = context.lang;
    final picked = await showModalBottomSheet<MaterialItem>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(t.pickMaterial, style: Theme.of(context).textTheme.titleLarge),
            ),
            if (available.isEmpty)
              Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), child: Text(t.allMaterialsUsed))
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final m in available)
                      ListTile(
                        minTileHeight: 56,
                        title: Text(m.label(lang), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                        subtitle: Text('${m.kind == MaterialKind.raw ? t.kindRaw : t.kindVendor} · ${quantity(m.stock, m.unit, lang)}'),
                        trailing: const Icon(Icons.add, color: AppColors.rust),
                        onTap: () => Navigator.of(context).pop(m),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (picked != null) {
      setState(() => _lines.add(RecipeLine(materialId: picked.id, amount: picked.unit == MaterialUnit.piece ? 1 : 10)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final materials = repo.materialMap;
    final existing = widget.productId == null ? null : repo.productById(widget.productId!);
    final result = canMake(_lines, materials);
    final used = _lines.map((l) => l.materialId).toSet();
    final available = repo.materials.where((m) => !used.contains(m.id)).toList();
    final title = _nameEn.text.trim().isEmpty ? (existing == null ? t.productNew : existing.label(lang)) : _nameEn.text.trim();

    return Scaffold(
      appBar: AppHeader(title: title, subtitle: t.recipeAndYield),
      body: ListView(
        padding: pagePadding,
        children: [
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FieldLabel(t.nameLabel),
                    TextField(
                      controller: _nameEn,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Size M',
                        labelText: t.nameLabel,
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FieldLabel(t.nameGuLabel),
                    TextField(
                      controller: _nameGu,
                      decoration: InputDecoration(
                        hintText: 'સાઇઝ M',
                        labelText: t.nameGuLabel,
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SectionTitle(t.materialsHeading),
          Text(t.recipeHint, style: const TextStyle(fontSize: 15, color: AppColors.muted)),
          const SizedBox(height: 10),
          if (_lines.isEmpty) EmptyNote(t.recipeEmpty),
          for (var i = 0; i < _lines.length; i++)
            if (materials[_lines[i].materialId] case final material?)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _RecipeLineCard(
                  key: ValueKey(material.id),
                  material: material,
                  line: _lines[i],
                  limiting: result.hasRecipe && result.limitingMaterialId == material.id && _lines.length > 1,
                  onChanged: (amount) => setState(() => _lines[i] = _lines[i].copyWith(amount: amount)),
                  onRemove: () => setState(() => _lines.removeAt(i)),
                ),
              ),
          OutlinedButton.icon(onPressed: () => _addLine(available), icon: const Icon(Icons.add), label: Text(t.addMaterialToProduct)),
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(color: AppColors.goldSoft, borderRadius: BorderRadius.all(Radius.circular(12))),
              child: Row(
                children: [
                  Expanded(
                    child: Text(t.canMakeToday, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                  BigNumber(result.hasRecipe ? count(result.pieces) : '—', t.unitPcs, size: 30),
                ],
              ),
            ),
          ),
          if (existing != null) ...[
            const SizedBox(height: 16),
            AppCard(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                title: Text(t.productActive, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                subtitle: Text(t.productActiveHelp, style: const TextStyle(fontSize: 14, color: AppColors.muted)),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: BottomBar(
        children: [
          ActionButton(
            label: t.saveProduct,
            onPressed: () async {
              final navigator = Navigator.of(context);
              final messenger = ScaffoldMessenger.of(context);
              final ok = await runAction(
                context,
                () => repo.saveProduct(id: existing?.id, nameEn: _nameEn.text, nameGu: _nameGu.text, recipe: _lines, active: _active),
              );
              if (ok) {
                navigator.pop();
                messenger.showSnackBar(SnackBar(content: Text(t.productSaved)));
              }
            },
          ),
        ],
      ),
    );
  }
}

class _RecipeLineCard extends StatelessWidget {
  const _RecipeLineCard({
    super.key,
    required this.material,
    required this.line,
    required this.limiting,
    required this.onChanged,
    required this.onRemove,
  });

  final MaterialItem material;
  final RecipeLine line;
  final bool limiting;
  final ValueChanged<double> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final perUnit = material.recipeMode == RecipeMode.piecesPerUnit;
    final allowed = piecesAllowed(stock: material.stock, mode: material.recipeMode, amount: line.amount);
    final stockText = perUnit ? quantity(material.stock, material.unit, lang) : trimNumber(material.stock);
    final calc = allowed == null
        ? t.lineUnused
        : perUnit
        ? '$stockText × ${trimNumber(line.amount)} = ${pcsText(context, allowed)}'
        : '$stockText ÷ ${trimNumber(line.amount)} = ${pcsText(context, allowed)}';
    return AppCard(
      borderColor: limiting ? AppColors.gold : AppColors.line,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(material.label(lang), style: Theme.of(context).textTheme.titleSmall),
                    Text(t.inStockShort(quantity(material.stock, material.unit, lang)), style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              IconButton(
                tooltip: t.removeMaterial(material.label(lang)),
                onPressed: onRemove,
                icon: const Icon(Icons.close, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FieldLabel(perUnit ? t.piecesFromOne(unitSingular(material.unit, lang)) : t.neededForOne),
                StepperField(
                  value: line.amount,
                  decimal: true,
                  max: 99999,
                  label: perUnit ? t.piecesFromOne(unitSingular(material.unit, lang)) : t.neededForOne,
                  onChanged: onChanged,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(calc, style: const TextStyle(fontSize: 15, color: AppColors.muted)),
                    ),
                    if (limiting) StatusChip(t.runsOutFirstBadge, color: AppColors.rustDark, background: AppColors.goldSoft),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
