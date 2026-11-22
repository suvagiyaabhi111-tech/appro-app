import 'package:flutter/material.dart';

import '../../logic/calculations.dart';
import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../view_helpers.dart';
import '../widgets.dart';
import 'product_screen.dart';
import 'worker_form_screen.dart';

/// Gives a worker material for N pieces. Material leaves stock now; the job
/// keeps the worker's rate for the product (changeable for this job only).
class IssueJobScreen extends StatefulWidget {
  const IssueJobScreen({super.key, this.workerId, this.productId});

  final String? workerId;
  final String? productId;

  @override
  State<IssueJobScreen> createState() => _IssueJobScreenState();
}

class _IssueJobScreenState extends State<IssueJobScreen> {
  String? _workerId;
  String? _productId;
  int _pieces = 100;
  DateTime? _date;
  final _rate = TextEditingController();
  bool _rateTouched = false;

  /// Material quantities as typed; filled from the recipe when the product
  /// or pieces change.
  final Map<String, TextEditingController> _sent = {};
  String _sentFor = '';

  @override
  void initState() {
    super.initState();
    _workerId = widget.workerId;
    _productId = widget.productId;
  }

  @override
  void dispose() {
    _rate.dispose();
    for (final c in _sent.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Refills the rate from the worker's rate card unless the owner typed one.
  void _fillRate(AppUser worker, Product product) {
    if (_rateTouched) return;
    final paise = context.repo.ratesFor(worker.id)[product.id];
    final text = paise == null ? '' : rupeesForInput(paise);
    if (_rate.text != text) _rate.text = text;
  }

  /// Refills material quantities from the recipe when product or pieces change.
  List<MaterialSent> _fillMaterials(Product product, Map<String, MaterialItem> materials) {
    final planned = materialsForJob(pieces: _pieces, recipe: product.recipe, materials: materials);
    final key = '${product.id}:$_pieces';
    if (_sentFor != key) {
      _sentFor = key;
      for (final s in planned) {
        final c = _sent.putIfAbsent(s.materialId, TextEditingController.new);
        c.text = trimNumber(s.quantity).replaceAll(',', '');
      }
    }
    return [
      for (final s in planned)
        MaterialSent(
          materialId: s.materialId,
          nameEn: s.nameEn,
          nameGu: s.nameGu,
          unit: s.unit,
          quantity:
              (s.unit == MaterialUnit.piece
                  ? parseCount(_sent[s.materialId]!.text)?.toDouble()
                  : parseDecimal(_sent[s.materialId]!.text)) ??
              0,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final workers = repo.activeWorkers;
    final products = repo.activeProducts;

    if (workers.isEmpty || products.isEmpty) {
      final noWorkers = workers.isEmpty;
      return Scaffold(
        appBar: AppHeader(title: t.issueJobTitle),
        body: ListView(
          padding: pagePadding,
          children: [
            const SizedBox(height: 12),
            EmptyNote(noWorkers ? t.needWorkerFirst : t.needProductFirst),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () =>
                  Navigator.of(context)
                      .pushReplacement(MaterialPageRoute(builder: (_) => noWorkers ? const WorkerFormScreen() : const ProductScreen())),
              icon: const Icon(Icons.add),
              label: Text(noWorkers ? t.addWorker : t.addProduct),
            ),
          ],
        ),
      );
    }

    final worker = workers.firstWhere((w) => w.id == _workerId, orElse: () => workers.first);
    final product = products.firstWhere((p) => p.id == _productId, orElse: () => products.first);
    final date = _date ?? dateOnly(repo.now());
    final materials = repo.materialMap;
    final canMakeNow = canMake(product.recipe, materials);
    _fillRate(worker, product);
    final sent = _fillMaterials(product, materials);
    final ratePaise = parseRupees(_rate.text) ?? 0;

    // Stock after issuing.
    final after = {...materials};
    for (final s in sent) {
      final m = after[s.materialId];
      if (m != null) after[s.materialId] = m.copyWith(stock: m.stock - s.quantity);
    }
    final goesNegative = sent.any((s) => (after[s.materialId]?.stock ?? 0) < -1e-9);
    final stillMake = canMake(product.recipe, after);
    final tooMany = canMakeNow.hasRecipe && _pieces > canMakeNow.pieces;

    return Scaffold(
      appBar: AppHeader(title: t.issueJobTitle),
      body: ListView(
        padding: pagePadding,
        children: [
          const SizedBox(height: 12),
          FieldLabel(t.workerLabel),
          DropdownButtonFormField<String>(
            initialValue: worker.id,
            isExpanded: true,
            style: const TextStyle(fontSize: 17, color: AppColors.ink, fontFamily: appFont),
            items: [for (final w in workers) DropdownMenuItem(value: w.id, child: Text(w.label(lang)))],
            onChanged: (id) => setState(() {
              _workerId = id;
              _rateTouched = false;
            }),
          ),
          const SizedBox(height: 16),
          FieldLabel(t.dateLabel),
          DateField(value: date, label: t.dateLabel, onChanged: (d) => setState(() => _date = d)),
          const SizedBox(height: 16),
          FieldLabel(t.productLabel),
          DropdownButtonFormField<String>(
            initialValue: product.id,
            isExpanded: true,
            style: const TextStyle(fontSize: 17, color: AppColors.ink, fontFamily: appFont),
            items: [
              for (final p in products)
                DropdownMenuItem(
                  value: p.id,
                  child: Text(
                    canMake(p.recipe, materials).hasRecipe
                        ? t.productCanMake(p.label(lang), count(canMake(p.recipe, materials).pieces))
                        : p.label(lang),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) => setState(() {
              _productId = id;
              _rateTouched = false;
            }),
          ),
          const SizedBox(height: 16),
          FieldLabel(t.piecesToMake),
          StepperField(
            value: _pieces.toDouble(),
            step: 10,
            max: 99999,
            suffix: t.unitPcs,
            label: t.piecesToMake,
            onChanged: (v) => setState(() => _pieces = v.round()),
          ),
          if (tooMany) ...[
            const SizedBox(height: 10),
            NoteBox(text: t.notEnoughStock(count(canMakeNow.pieces), product.label(lang)), tone: NoteTone.warning),
          ],
          const SizedBox(height: 16),
          FieldLabel(t.workerPayPerPiece(worker.label(lang)), help: t.onlyYou),
          MoneyField(
            controller: _rate,
            semanticLabel: t.workerPayPerPiece(worker.label(lang)),
            onChanged: (_) => setState(() => _rateTouched = true),
          ),
          if (ratePaise > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                t.payForJob(count(_pieces), rupees(ratePaise * _pieces)),
                style: const TextStyle(fontSize: 15, color: AppColors.muted),
              ),
            ),
          SectionTitle(t.materialToSend),
          if (sent.isEmpty)
            NoteBox(text: t.noRecipeWarn, tone: NoteTone.info)
          else ...[
            Text(t.workedOutFrom(product.label(lang)), style: const TextStyle(fontSize: 15, color: AppColors.muted)),
            const SizedBox(height: 8),
            for (final s in sent)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(s.label(lang), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                    SizedBox(
                      width: 170,
                      child: QuantityField(
                        controller: _sent[s.materialId]!,
                        unit: unitWord(s.unit, 2, lang),
                        decimal: s.unit != MaterialUnit.piece,
                        semanticLabel: s.label(lang),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              decoration: const BoxDecoration(color: AppColors.goldSoft, borderRadius: BorderRadius.all(Radius.circular(12))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t.afterIssuing, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  for (final s in sent)
                    if (materials[s.materialId] case final m?)
                      ChangeLine(
                        label: t.inStockLabel(m.label(lang)),
                        before: trimNumber(m.stock),
                        after: quantity(after[m.id]!.stock, m.unit, lang),
                        afterColor: after[m.id]!.stock < -1e-9 ? AppColors.red : null,
                      ),
                  if (canMakeNow.hasRecipe)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        children: [
                          Expanded(child: Text(t.stillMake(product.label(lang)), style: const TextStyle(fontSize: 15))),
                          Text(pcsText(context, stillMake.pieces), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        children: [
          ActionButton(
            label: t.issueButton(count(_pieces), worker.label(lang)),
            onPressed: _pieces <= 0
                ? null
                : () async {
                    if (goesNegative) {
                      final yes = await confirmDialog(context, title: t.stockShortTitle, body: t.stockShortBody, yes: t.issueAnyway);
                      if (!yes || !context.mounted) return;
                    }
                    final navigator = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    Job? job;
                    final ok = await runAction(context, () async {
                      job = await repo.issueJob(
                        workerId: worker.id,
                        productId: product.id,
                        pieces: _pieces,
                        materialsSent: sent,
                        ratePaise: ratePaise,
                        date: date,
                      );
                    });
                    if (ok && job != null) {
                      navigator.pop();
                      messenger.showSnackBar(SnackBar(content: Text(t.jobIssued('${job!.number}', worker.label(lang)))));
                    }
                  },
          ),
        ],
      ),
    );
  }
}
