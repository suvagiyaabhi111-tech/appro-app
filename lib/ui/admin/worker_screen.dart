import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/repository.dart';

import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../view_helpers.dart';
import '../widgets.dart';
import 'issue_job_screen.dart';
import 'job_screen.dart';
import 'worker_form_screen.dart';

/// One worker, as the owner sees them: their jobs, and (only for the owner)
/// their pay, payments and rates.
class WorkerScreen extends StatelessWidget {
  const WorkerScreen({super.key, required this.workerId, this.showPay = false});

  final String workerId;

  /// Open on the Pay tab.
  final bool showPay;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final worker = repo.userById(workerId);
    if (worker == null) {
      return Scaffold(
        appBar: const AppHeader(),
        body: Padding(padding: pagePadding, child: EmptyNote(t.errNotFound)),
      );
    }
    return RepoFocusScope(
      focus: WorkerFocus(workerId),
      child: DefaultTabController(
        length: 2,
        initialIndex: showPay ? 1 : 0,
        child: Scaffold(
          appBar: AppHeader(
            title: worker.label(lang),
            subtitle: t.mobileShown(displayMobile(worker.mobile)),
            actions: [
              PopupMenuButton<String>(
                tooltip: t.menu,
                icon: const Icon(Icons.more_vert, color: Colors.white),
                onSelected: (value) {
                  if (value == 'edit') {
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => WorkerFormScreen(workerId: workerId)));
                  } else if (value == 'pin') {
                    _resetPin(context, worker);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(value: 'edit', child: Text(t.editDetails)),
                  PopupMenuItem(value: 'pin', child: Text(t.resetPin)),
                ],
              ),
            ],
            bottom: TabBar(
              tabs: [
                Tab(text: t.tabJobs),
                Tab(text: t.tabPay),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _JobsTab(worker: worker),
              _PayTab(worker: worker),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _resetPin(BuildContext context, AppUser worker) async {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final controller = TextEditingController(text: randomPin());
    final pin = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.resetPin),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FieldLabel(t.newPin, help: t.pinHelp),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 4),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t.cancel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(controller.text), child: Text(t.save)),
        ],
      ),
    );
    controller.dispose();
    if (pin == null || !context.mounted) return;
    final ok = await runAction(context, () => repo.resetPin(worker.id, pin));
    if (ok && context.mounted) showMessage(context, t.pinChanged(worker.label(lang)));
  }
}

class _JobsTab extends StatelessWidget {
  const _JobsTab({required this.worker});

  final AppUser worker;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final jobs = repo.jobsOf(worker.id);
    final open = jobs.where((j) => j.isOpen).toList();
    final done = jobs.where((j) => !j.isOpen).toList();

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: pagePadding,
            children: [
              const SizedBox(height: 12),
              AppCard(
                color: AppColors.goldSoft,
                borderColor: AppColors.goldSoft,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(t.pendingLabel, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                    BigNumber(count(repo.pendingOf(worker.id)), t.unitPcs, size: 28),
                  ],
                ),
              ),
              SectionTitle(t.jobsOpen),
              if (open.isEmpty)
                EmptyNote(t.noOpenJobs)
              else
                CardList(
                  children: [
                    for (final j in open)
                      ListRow(
                        title: t.jobLine('${j.number}', j.productName.label(lang)),
                        subtitle:
                            '${t.issuedOn(shortDate(j.issuedAt, lang))} · '
                            '${j.returned == 0 ? t.nothingReturned : t.returnedOf(count(j.returned), count(j.pieces))}',
                        value: pcsText(context, j.pending),
                        chevron: true,
                        below: repo.handInsOf(j.id).any((h) => h.isWaiting)
                            ? Align(alignment: Alignment.centerLeft, child: StatusChip.forHandIn(context, HandInStatus.waiting))
                            : null,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobScreen(jobId: j.id))),
                      ),
                  ],
                ),
              if (done.isNotEmpty) ...[
                SectionTitle(t.jobsDone),
                CardList(
                  children: [
                    for (final j in done.take(30))
                      ListRow(
                        title: t.jobLine('${j.number}', j.productName.label(lang)),
                        subtitle: j.closedByHand
                            ? t.closedByHandLine(count(j.returned), count(j.pieces))
                            : t.returnedOf(count(j.returned), count(j.pieces)),
                        chevron: true,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobScreen(jobId: j.id))),
                      ),
                  ],
                ),
              ],
              if (jobs.isEmpty) ...[const SizedBox(height: 8), EmptyNote(t.noJobsYet)],
            ],
          ),
        ),
        BottomBar(
          children: [
            FilledButton(
              onPressed: worker.active
                  ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => IssueJobScreen(workerId: worker.id)))
                  : null,
              child: Text(t.issueJob),
            ),
          ],
        ),
      ],
    );
  }
}

class _PayTab extends StatefulWidget {
  const _PayTab({required this.worker});

  final AppUser worker;

  @override
  State<_PayTab> createState() => _PayTabState();
}

class _PayTabState extends State<_PayTab> {
  bool _formOpen = false;
  bool _editingRates = false;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime? _date;
  final Map<String, TextEditingController> _rateControllers = {};

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    for (final c in _rateControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _openForm(int owedPaise) {
    setState(() {
      _formOpen = true;
      _amount.text = owedPaise > 0 ? rupeesForInput(owedPaise) : '';
      _note.clear();
      _date = null;
    });
  }

  void _openRates(Map<String, int> rates, List<Product> products) {
    for (final p in products) {
      final c = _rateControllers.putIfAbsent(p.id, TextEditingController.new);
      final paise = rates[p.id];
      c.text = paise == null ? '' : rupeesForInput(paise);
    }
    setState(() => _editingRates = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final worker = widget.worker;
    final name = worker.label(lang);
    final summary = repo.payOf(worker.id);
    final entries = repo.payEntries.where((e) => e.workerId == worker.id).toList();
    final payments = repo.payments.where((p) => p.workerId == worker.id).toList();
    final rates = repo.ratesFor(worker.id);
    final products = repo.activeProducts;
    final now = repo.now();

    return ListView(
      padding: pagePadding,
      children: [
        const SizedBox(height: 12),
        NoteBox(text: t.onlyYou, tone: NoteTone.lock),
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: AppCard(
            color: AppColors.goldSoft,
            borderColor: AppColors.gold,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.owedTo(name), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                Text(
                  rupees(summary.owedPaise),
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    color: summary.owedPaise < 0 ? AppColors.red : AppColors.rust,
                    height: 1.2,
                  ),
                ),
                Text(
                  t.earnedMinusPaid(rupees(summary.earnedPaise), rupees(summary.paidPaise)),
                  style: const TextStyle(fontSize: 14, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_formOpen)
          _paymentForm(context, worker, now)
        else
          FilledButton.icon(
            onPressed: () => _openForm(summary.owedPaise),
            icon: const Icon(Icons.payments_outlined),
            label: Text(t.recordPayment),
          ),
        SectionTitle(t.earnedHeading),
        if (entries.isEmpty)
          EmptyNote(t.noPayEntries)
        else
          CardList(
            children: [
              for (final e in entries)
                ListRow(
                  title: t.jobLine('${e.jobNumber}', e.productName.label(lang)),
                  subtitle: [
                    '${shortDate(e.date, lang)} · ${e.damagedPaid ? t.payLinePcs(count(e.piecesPaid), rupees(e.ratePaise)) : t.payLineGood(count(e.good), rupees(e.ratePaise))}',
                    if (e.damaged > 0) e.damagedPaid ? t.damagedPaidNote(count(e.damaged)) : t.damagedNotPaid(count(e.damaged)),
                  ].join('\n'),
                  value: rupees(e.amountPaise),
                ),
            ],
          ),
        SectionTitle(t.paidHeading),
        if (payments.isEmpty)
          EmptyNote(t.noPayments)
        else
          CardList(
            children: [
              for (final p in payments)
                ListRow(
                  title: t.paymentLabel,
                  subtitle: [dayText(t, p.date, now, lang), if (p.note.isNotEmpty) p.note].join(' · '),
                  value: rupees(p.amountPaise),
                ),
            ],
          ),
        SectionTitle(
          t.ratesHeading(name),
          trailing: _editingRates || products.isEmpty
              ? null
              : TextButton(onPressed: () => _openRates(rates, products), child: Text(t.change)),
        ),
        Text(t.ratesSub, style: const TextStyle(fontSize: 14, color: AppColors.muted)),
        const SizedBox(height: 8),
        if (products.isEmpty)
          EmptyNote(t.ratesNoProducts)
        else if (_editingRates) ...[
          RateGrid(products: products, controllerFor: (id) => _rateControllers.putIfAbsent(id, TextEditingController.new), lang: lang),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(onPressed: () => setState(() => _editingRates = false), child: Text(t.cancel)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ActionButton(
                  label: t.saveRates,
                  onPressed: () async {
                    final next = <String, int>{};
                    _rateControllers.forEach((id, c) {
                      final paise = parseRupees(c.text);
                      if (paise != null && paise > 0) next[id] = paise;
                    });
                    final ok = await runAction(context, () => repo.setRates(worker.id, next));
                    if (ok && mounted) {
                      setState(() => _editingRates = false);
                      if (context.mounted) showMessage(context, t.ratesSaved);
                    }
                  },
                ),
              ),
            ],
          ),
        ] else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final p in products)
                Container(
                  constraints: const BoxConstraints(minWidth: 96),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: AppColors.line),
                    borderRadius: const BorderRadius.all(Radius.circular(10)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.label(lang), style: const TextStyle(fontSize: 14, color: AppColors.muted)),
                      Text(
                        rates[p.id] == null ? t.noRate : rupees(rates[p.id]!),
                        style: TextStyle(
                          fontSize: rates[p.id] == null ? 15 : 20,
                          fontWeight: FontWeight.w700,
                          color: rates[p.id] == null ? AppColors.muted : AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _paymentForm(BuildContext context, AppUser worker, DateTime now) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final date = _date ?? dateOnly(now);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.recordPayment, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          FieldLabel(t.amountPaid),
          MoneyField(controller: _amount, autofocus: true, semanticLabel: t.amountPaid),
          const SizedBox(height: 12),
          FieldLabel(t.dateLabel),
          DateField(value: date, label: t.dateLabel, onChanged: (d) => setState(() => _date = d)),
          const SizedBox(height: 12),
          FieldLabel(t.noteLabel),
          TextField(
            controller: _note,
            decoration: InputDecoration(hintText: t.optional, labelText: t.noteLabel, floatingLabelBehavior: FloatingLabelBehavior.never),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(onPressed: () => setState(() => _formOpen = false), child: Text(t.cancel)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ActionButton(
                  label: t.savePayment,
                  onPressed: () async {
                    final paise = parseRupees(_amount.text) ?? 0;
                    final ok = await runAction(
                      context,
                      () => repo.recordPayment(worker.id, amountPaise: paise, date: date, note: _note.text),
                    );
                    if (!ok || !mounted) return;
                    setState(() => _formOpen = false);
                    if (context.mounted) {
                      showMessage(context, t.paymentSaved(worker.label(lang), rupees(repo.payOf(worker.id).owedPaise)));
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
