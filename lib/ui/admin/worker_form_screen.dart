import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../view_helpers.dart';
import '../widgets.dart';

/// A random 4-digit PIN for a new login.
String randomPin() => (Random.secure().nextInt(9000) + 1000).toString();

/// Adds a worker (their login and pay rates), or edits their details.
class WorkerFormScreen extends StatefulWidget {
  const WorkerFormScreen({super.key, this.workerId});

  /// Null to add a new worker.
  final String? workerId;

  @override
  State<WorkerFormScreen> createState() => _WorkerFormScreenState();
}

class _WorkerFormScreenState extends State<WorkerFormScreen> {
  final _nameEn = TextEditingController();
  final _nameGu = TextEditingController();
  final _mobile = TextEditingController();
  final _pin = TextEditingController(text: randomPin());
  final Map<String, TextEditingController> _rates = {};
  AppLanguage _language = AppLanguage.gu;
  bool _active = true;
  bool _loaded = false;

  /// The saved mobile number when editing; a different one needs a new PIN.
  String? _savedMobile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final repo = AppScope.of(context).repo;
    final existing = widget.workerId == null ? null : repo.userById(widget.workerId!);
    if (existing != null) {
      _nameEn.text = existing.nameEn;
      _nameGu.text = existing.nameGu;
      _mobile.text = existing.mobile;
      _savedMobile = existing.mobile;
      _language = existing.language;
      _active = existing.active;
    }
    _mobile.addListener(_mobileChanged);
  }

  bool _mobileChangedFromSaved = false;

  void _mobileChanged() {
    final changed = _savedMobile != null && normaliseMobile(_mobile.text) != _savedMobile;
    if (changed != _mobileChangedFromSaved) setState(() => _mobileChangedFromSaved = changed);
  }

  TextEditingController _rateController(String productId) => _rates.putIfAbsent(productId, TextEditingController.new);

  @override
  void dispose() {
    _nameEn.dispose();
    _nameGu.dispose();
    _mobile.dispose();
    _pin.dispose();
    for (final c in _rates.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final t = context.t;
    final repo = context.repo;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final existingId = widget.workerId;
    if (existingId != null) {
      final existing = repo.userById(existingId);
      final newMobile = normaliseMobile(_mobile.text);
      final newPin = newMobile != null && newMobile != _savedMobile ? randomPin() : null;
      final ok = await runAction(
        context,
        () => repo.updateWorker(
          existingId,
          nameEn: _nameEn.text,
          nameGu: _nameGu.text,
          mobile: _mobile.text,
          language: _language,
          active: _active,
          newPin: newPin,
        ),
      );
      if (!ok || !mounted) return;
      if (newPin != null && existing != null) {
        final updated = existing.copyWith(nameEn: _nameEn.text.trim(), nameGu: _nameGu.text.trim(), mobile: newMobile);
        await showLoginDetails(context, updated, newPin, title: t.newLoginTitle);
      }
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(t.workerSaved)));
      return;
    }
    final rates = <String, int>{};
    _rates.forEach((productId, c) {
      final paise = parseRupees(c.text);
      if (paise != null && paise > 0) rates[productId] = paise;
    });
    AppUser? created;
    final ok = await runAction(context, () async {
      created = await repo.addWorker(
        nameEn: _nameEn.text,
        nameGu: _nameGu.text,
        mobile: _mobile.text,
        pin: _pin.text,
        language: _language,
        ratesPaise: rates,
      );
    });
    if (!ok || created == null || !mounted) return;
    await showLoginDetails(context, created!, _pin.text);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final isNew = widget.workerId == null;
    final products = repo.activeProducts;

    return Scaffold(
      appBar: AppHeader(title: isNew ? t.addWorkerTitle : t.editWorkerTitle),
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
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(labelText: t.nameLabel, floatingLabelBehavior: FloatingLabelBehavior.never),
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
                        hintText: t.optional,
                        labelText: t.nameGuLabel,
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FieldLabel(t.mobileLabel),
          TextField(
            controller: _mobile,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ -]')), LengthLimitingTextInputFormatter(15)],
            decoration: InputDecoration(
              hintText: t.mobileHint,
              labelText: t.mobileLabel,
              floatingLabelBehavior: FloatingLabelBehavior.never,
            ),
          ),
          if (_mobileChangedFromSaved) ...[const SizedBox(height: 10), NoteBox(text: t.mobileNewPin, tone: NoteTone.info)],
          if (isNew) ...[
            const SizedBox(height: 16),
            FieldLabel(t.pinLabel, help: t.pinHelp),
            TextField(
              controller: _pin,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 4),
              decoration: InputDecoration(labelText: t.pinLabel, floatingLabelBehavior: FloatingLabelBehavior.never),
            ),
          ],
          const SizedBox(height: 16),
          FieldLabel(t.appLanguage),
          ChoiceBoxes<AppLanguage>(
            options: const [(AppLanguage.gu, 'ગુજરાતી'), (AppLanguage.en, 'English')],
            value: _language,
            onChanged: (l) => setState(() => _language = l),
          ),
          if (isNew) ...[
            const SizedBox(height: 16),
            FieldLabel(t.payPerPiece, help: t.ratesHelp),
            if (products.isEmpty)
              EmptyNote(t.ratesNoProducts)
            else
              RateGrid(products: products, controllerFor: _rateController, lang: lang),
          ] else ...[
            const SizedBox(height: 16),
            AppCard(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                title: Text(t.loginOn, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                subtitle: Text(t.loginOnHelp, style: const TextStyle(fontSize: 14, color: AppColors.muted)),
              ),
            ),
          ],
          const SizedBox(height: 16),
          NoteBox(text: t.workerPrivacy, tone: NoteTone.lock),
        ],
      ),
      bottomNavigationBar: BottomBar(
        children: [ActionButton(label: isNew ? t.createLogin : t.save, onPressed: _save)],
      ),
    );
  }
}

/// One ₹ box per product, in a grid.
class RateGrid extends StatelessWidget {
  const RateGrid({super.key, required this.products, required this.controllerFor, required this.lang});

  final List<Product> products;
  final TextEditingController Function(String productId) controllerFor;
  final AppLanguage lang;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 420 ? 4 : (constraints.maxWidth >= 300 ? 3 : 2);
        const gap = 10.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: 12,
          children: [
            for (final p in products)
              SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      p.label(lang),
                      style: const TextStyle(fontSize: 14, color: AppColors.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: controllerFor(p.id),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      decoration: InputDecoration(
                        labelText: p.label(lang),
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                        prefixText: '₹ ',
                        prefixStyle: const TextStyle(fontSize: 16, color: AppColors.muted, fontWeight: FontWeight.w600),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Shows a new login's mobile number and PIN, with a copy button.
Future<void> showLoginDetails(BuildContext context, AppUser worker, String pin, {String? title}) {
  final t = context.t;
  final lang = context.lang;
  final text = t.loginDetailsText(displayMobile(worker.mobile), pin);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title ?? t.loginCreatedTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.loginCreatedBody(worker.label(lang))),
          const SizedBox(height: 12),
          AppCard(
            color: AppColors.chip,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${t.mobileLabel}: ${displayMobile(worker.mobile)}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
                Text('${t.pinLabel}: $pin', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 3)),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) showMessage(context, t.copied);
          },
          icon: const Icon(Icons.copy, size: 18),
          label: Text(t.copyDetails),
        ),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(t.done)),
      ],
    ),
  );
}
