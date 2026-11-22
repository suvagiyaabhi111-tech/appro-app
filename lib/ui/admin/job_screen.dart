import 'package:flutter/material.dart';

import '../../data/repository.dart';

import '../../logic/calculations.dart';
import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../view_helpers.dart';
import '../widgets.dart';
import 'worker_screen.dart';

/// One job as the owner sees it: issued / returned / pending, hand-ins to
/// confirm, its history and its pay.
class JobScreen extends StatefulWidget {
  const JobScreen({super.key, required this.jobId});

  final String jobId;

  @override
  State<JobScreen> createState() => _JobScreenState();
}

class _JobScreenState extends State<JobScreen> {
  /// What the last confirmation did, shown as a banner.
  ({int good, int damaged, int? owedPaise})? _confirmed;

  @override
  Widget build(BuildContext context) {
    return RepoFocusScope(
      focus: JobFocus(widget.jobId),
      child: Builder(builder: _buildScreen),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final job = repo.jobById(widget.jobId);
    if (job == null) {
      return Scaffold(
        appBar: const AppHeader(),
        body: repo.focusLoading(JobFocus(widget.jobId))
            ? const LoadingBody()
            : Padding(padding: pagePadding, child: EmptyNote(t.jobNotFound)),
      );
    }
    final worker = repo.userById(job.workerId);
    final name = worker?.label(lang) ?? '';
    final handIns = repo.handInsOf(job.id);
    final waiting = handIns.where((h) => h.isWaiting).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final rate = repo.jobRate(job.id);
    final earned = repo.payEntries.where((e) => e.jobId == job.id).fold<int>(0, (sum, e) => sum + e.amountPaise);
    final now = repo.now();

    return Scaffold(
      appBar: AppHeader(title: name, subtitle: t.jobSub('${job.number}', job.productName.label(lang), shortDate(job.issuedAt, lang))),
      body: ListView(
        padding: pagePadding,
        children: [
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: StatRow(
              items: [
                (t.issuedLabel, count(job.pieces), false),
                (t.returnedLabel, count(job.returned), false),
                (t.pendingLabel, count(job.pending), true),
              ],
            ),
          ),
          if (_confirmed != null) ...[
            const SizedBox(height: 12),
            NoteBox(
              tone: NoteTone.success,
              title: t.confirmedBanner(count(_confirmed!.good), count(_confirmed!.damaged)),
              text: [
                t.workerNowShows(name, count(job.pending)),
                if (_confirmed!.owedPaise != null) t.addedNowOwed(name, rupees(_confirmed!.owedPaise!)),
              ].join(' '),
            ),
          ],
          if (!job.isOpen) ...[
            const SizedBox(height: 12),
            NoteBox(
              tone: NoteTone.success,
              title: t.doneChip,
              text: job.closedByHand ? t.closedByHandLine(count(job.returned), count(job.pieces)) : t.closedLine(count(job.pieces)),
            ),
          ],
          for (final h in waiting) ...[
            const SizedBox(height: 12),
            _WaitingHandIn(
              key: ValueKey(h.id),
              job: job,
              handIn: h,
              workerName: name,
              ratePaise: rate,
              maxPieces: job.pending - waiting.where((o) => o.id != h.id).fold<int>(0, (s, o) => s + o.total),
              onConfirmed: (good, damaged, owed) => setState(() => _confirmed = (good: good, damaged: damaged, owedPaise: owed)),
            ),
          ],
          if (job.isOpen) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: availableToHandIn(job, handIns) > 0 ? () => _recordReceived(context, job, rate) : null,
              icon: const Icon(Icons.move_to_inbox_outlined),
              label: Text(t.recordReceived),
            ),
          ],
          SectionTitle(t.thisJob),
          CardList(
            children: [
              for (final h in handIns)
                ListRow(
                  title: t.historyReturned(count(h.finalGood), count(h.finalDamaged)),
                  subtitle: [
                    whenText(t, h.createdAt, now, lang),
                    if (h.enteredBy != h.workerId) t.enteredByOwner,
                    if (h.countChanged) t.countChanged(count(h.good), count(h.damaged)),
                  ].join(' · '),
                  below: Align(alignment: Alignment.centerLeft, child: StatusChip.forHandIn(context, h.status)),
                ),
              ListRow(
                title: rate == null ? t.historyIssuedPlain(count(job.pieces)) : t.historyIssued(count(job.pieces), rupees(rate)),
                subtitle: [
                  shortDate(job.issuedAt, lang),
                  if (job.materialsSent.isNotEmpty) t.sentList(materialsText(job.materialsSent, lang)),
                ].join(' · '),
              ),
            ],
          ),
          if (job.isOpen) ...[
            const SizedBox(height: 12),
            TextButton.icon(onPressed: () => _closeJob(context, job), icon: const Icon(Icons.task_alt), label: Text(t.closeByHand)),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.note,
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.lock_outline, size: 18, color: AppColors.rustDark),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t.payOnlyYou,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.rustDark, letterSpacing: 0.5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(rate == null ? t.noRateForJob : t.rateForJob(rupees(rate)), style: const TextStyle(fontSize: 15)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(child: Text(t.earnedOnJob, style: const TextStyle(fontSize: 15))),
                    Text(rupees(earned), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  ],
                ),
                if (worker != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () =>
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => WorkerScreen(workerId: worker.id, showPay: true))),
                      icon: const Icon(Icons.chevron_right),
                      label: Text(t.seePay(name)),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _closeJob(BuildContext context, Job job) async {
    final t = context.t;
    final repo = context.repo;
    final yes = await confirmDialog(
      context,
      title: t.closeQ('${job.number}'),
      body: t.closeBody(count(job.returned), count(job.pieces), count(job.pending)),
      yes: t.closeJob,
    );
    if (!yes || !context.mounted) return;
    final ok = await runAction(context, () => repo.closeJob(job.id));
    if (ok && context.mounted) showMessage(context, t.jobClosed);
  }

  Future<void> _recordReceived(BuildContext context, Job job, int? ratePaise) async {
    final repo = context.repo;
    final max = availableToHandIn(job, repo.handIns);
    final result = await showModalBottomSheet<({int good, int damaged, bool payDamaged})>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _RecordReceivedSheet(max: max, ratePaise: ratePaise),
    );
    if (result == null || !context.mounted) return;
    final ok = await runAction(
      context,
      () => repo.recordReceived(job.id, good: result.good, damaged: result.damaged, payDamaged: result.payDamaged),
    );
    if (ok && mounted) {
      setState(() => _confirmed = (good: result.good, damaged: result.damaged, owedPaise: repo.payOf(job.workerId).owedPaise));
    }
  }
}

/// A hand-in waiting for the owner: check the counts (change them if
/// needed), choose whether damaged pieces are paid, then confirm.
class _WaitingHandIn extends StatefulWidget {
  const _WaitingHandIn({
    super.key,
    required this.job,
    required this.handIn,
    required this.workerName,
    required this.ratePaise,
    required this.maxPieces,
    required this.onConfirmed,
  });

  final Job job;
  final HandIn handIn;
  final String workerName;
  final int? ratePaise;
  final int maxPieces;
  final void Function(int good, int damaged, int? owedPaise) onConfirmed;

  @override
  State<_WaitingHandIn> createState() => _WaitingHandInState();
}

class _WaitingHandInState extends State<_WaitingHandIn> {
  late int _good = widget.handIn.good;
  late int _damaged = widget.handIn.damaged;
  bool _payDamaged = false;
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final rate = widget.ratePaise;
    final name = widget.workerName;
    final total = _good + _damaged;
    final amount = rate == null ? null : payForHandIn(good: _good, damaged: _damaged, payDamaged: _payDamaged, ratePaise: rate);

    return AppCard(
      color: AppColors.goldSoft,
      borderColor: AppColors.gold,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.inbox_outlined, color: AppColors.rust, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.handedInTitle(name, count(widget.handIn.total)), style: Theme.of(context).textTheme.titleSmall),
                    Text(t.checkThenConfirm(whenText(t, widget.handIn.createdAt, repo.now(), lang)), style: const TextStyle(fontSize: 15)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_editing) ...[
            FieldLabel(t.goodQuestion),
            StepperField(
              value: _good.toDouble(),
              max: (widget.maxPieces - _damaged).toDouble(),
              label: t.goodWord,
              onChanged: (v) => setState(() => _good = v.round()),
            ),
            const SizedBox(height: 10),
            FieldLabel(t.damagedQuestion),
            StepperField(
              value: _damaged.toDouble(),
              max: (widget.maxPieces - _good).toDouble(),
              label: t.damagedWord,
              onChanged: (v) => setState(() => _damaged = v.round()),
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: _CountTile(value: count(_good), label: t.goodWord, color: AppColors.green),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _CountTile(value: count(_damaged), label: t.damagedWord, color: AppColors.red),
                ),
              ],
            ),
          if (rate != null) ...[
            const SizedBox(height: 12),
            Material(
              color: Colors.white,
              borderRadius: const BorderRadius.all(Radius.circular(10)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.lock_outline, size: 16, color: AppColors.rustDark),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            t.payOnlyYou,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.rustDark,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_damaged > 0)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _payDamaged,
                        onChanged: (v) => setState(() => _payDamaged = v ?? false),
                        title: Text(t.payDamagedToo(count(_damaged)), style: const TextStyle(fontSize: 15)),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _payDamaged && _damaged > 0
                                ? t.payLinePcs(count(total), rupees(rate))
                                : t.payLineGood(count(_good), rupees(rate)),
                            style: const TextStyle(fontSize: 15),
                          ),
                        ),
                        Text(rupees(amount ?? 0), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    Text(t.addedOnConfirm(name), style: const TextStyle(fontSize: 14, color: AppColors.muted)),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          ActionButton(
            label: t.confirmCounts(count(_good), count(_damaged)),
            onPressed: total <= 0
                ? null
                : () async {
                    final ok = await runAction(
                      context,
                      () => repo.confirmHandIn(widget.handIn.id, good: _good, damaged: _damaged, payDamaged: _payDamaged),
                    );
                    if (ok) {
                      widget.onConfirmed(_good, _damaged, rate == null ? null : repo.payOf(widget.job.workerId).owedPaise);
                    }
                  },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(onPressed: () => setState(() => _editing = !_editing), child: Text(t.changeCount)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppColors.red),
                  onPressed: () async {
                    final yes = await confirmDialog(
                      context,
                      title: t.notReceivedQ,
                      body: t.notReceivedBody(count(widget.handIn.total), name),
                      yes: t.notReceived,
                      danger: true,
                    );
                    if (!yes || !context.mounted) return;
                    await runAction(context, () => repo.rejectHandIn(widget.handIn.id));
                  },
                  child: Text(t.notReceived),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.value, required this.label, required this.color});

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.circular(10))),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: color, height: 1.1),
          ),
          Text(label, style: const TextStyle(fontSize: 15, color: AppColors.muted)),
        ],
      ),
    );
  }
}

class _RecordReceivedSheet extends StatefulWidget {
  const _RecordReceivedSheet({required this.max, required this.ratePaise});

  final int max;
  final int? ratePaise;

  @override
  State<_RecordReceivedSheet> createState() => _RecordReceivedSheetState();
}

class _RecordReceivedSheetState extends State<_RecordReceivedSheet> {
  int _good = 0;
  int _damaged = 0;
  bool _payDamaged = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final rate = widget.ratePaise;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t.recordReceived, style: Theme.of(context).textTheme.titleLarge),
              Text(t.recordReceivedHelp, style: const TextStyle(fontSize: 15, color: AppColors.muted)),
              const SizedBox(height: 16),
              FieldLabel(t.goodQuestion),
              StepperField(
                value: _good.toDouble(),
                max: (widget.max - _damaged).toDouble(),
                label: t.goodWord,
                onChanged: (v) => setState(() => _good = v.round()),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _good = widget.max - _damaged),
                  child: Text(t.allCount(count(widget.max - _damaged))),
                ),
              ),
              FieldLabel(t.damagedQuestion),
              StepperField(
                value: _damaged.toDouble(),
                max: (widget.max - _good).toDouble(),
                label: t.damagedWord,
                onChanged: (v) => setState(() => _damaged = v.round()),
              ),
              if (rate != null && _damaged > 0)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _payDamaged,
                  onChanged: (v) => setState(() => _payDamaged = v ?? false),
                  title: Text(t.payDamagedToo(count(_damaged)), style: const TextStyle(fontSize: 15)),
                ),
              if (rate != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _payDamaged && _damaged > 0
                              ? t.payLinePcs(count(_good + _damaged), rupees(rate))
                              : t.payLineGood(count(_good), rupees(rate)),
                          style: const TextStyle(fontSize: 15),
                        ),
                      ),
                      Text(
                        rupees(payForHandIn(good: _good, damaged: _damaged, payDamaged: _payDamaged, ratePaise: rate)),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _good + _damaged <= 0
                    ? null
                    : () => Navigator.of(context).pop((good: _good, damaged: _damaged, payDamaged: _payDamaged)),
                child: Text(t.saveReceived),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
