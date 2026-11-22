import 'package:flutter/material.dart';

import '../../logic/calculations.dart';
import '../../logic/format.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets.dart';

/// A worker hands in finished pieces: good and damaged. The owner confirms
/// them later; until then they wait.
class HandInScreen extends StatefulWidget {
  const HandInScreen({super.key, required this.jobId});

  final String jobId;

  @override
  State<HandInScreen> createState() => _HandInScreenState();
}

class _HandInScreenState extends State<HandInScreen> {
  int _good = 0;
  int _damaged = 0;
  bool _sent = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final job = repo.jobById(widget.jobId);
    if (job == null) {
      return Scaffold(
        appBar: const AppHeader(),
        body: Padding(padding: pagePadding, child: EmptyNote(t.jobNotFound)),
      );
    }
    final available = _sent ? 0 : availableToHandIn(job, repo.handIns);
    final total = _good + _damaged;
    final subtitle = t.jobLine('${job.number}', job.productName.label(lang));

    if (_sent) {
      return Scaffold(
        appBar: AppHeader(title: t.handInTitle, subtitle: subtitle),
        body: ListView(
          padding: pagePadding,
          children: [
            const SizedBox(height: 32),
            const Icon(Icons.check_circle, color: AppColors.green, size: 72),
            const SizedBox(height: 12),
            Text(t.sentTitle(count(total)), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            Text(t.sentCounts(count(_good), count(_damaged)), textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 16),
            Center(
              child: StatusChip(t.waitingOwner, color: AppColors.amber, background: AppColors.amberSoft),
            ),
            const SizedBox(height: 16),
            Text(
              t.sentNote,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: AppColors.muted),
            ),
          ],
        ),
        bottomNavigationBar: BottomBar(
          children: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(t.backToJobs))],
        ),
      );
    }

    return Scaffold(
      appBar: AppHeader(title: t.handInTitle, subtitle: subtitle),
      body: ListView(
        padding: pagePadding,
        children: [
          const SizedBox(height: 12),
          AppCard(
            color: AppColors.goldSoft,
            borderColor: AppColors.gold,
            child: Row(
              children: [
                Expanded(
                  child: Text(t.pendingWithYou, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                ),
                BigNumber(count(available), t.unitPcs, size: 30),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FieldLabel(t.goodQuestion),
          StepperField(
            value: _good.toDouble(),
            max: (available - _damaged).toDouble(),
            label: t.goodQuestion,
            onChanged: (v) => setState(() => _good = v.round()),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: OutlinedButton(
                onPressed: available - _damaged > 0 ? () => setState(() => _good = available - _damaged) : null,
                child: Text(t.allCount(count(available - _damaged))),
              ),
            ),
          ),
          const SizedBox(height: 18),
          FieldLabel(t.damagedQuestion),
          StepperField(
            value: _damaged.toDouble(),
            max: (available - _good).toDouble(),
            label: t.damagedQuestion,
            onChanged: (v) => setState(() => _damaged = v.round()),
          ),
          const SizedBox(height: 18),
          Semantics(
            liveRegion: true,
            child: Text(
              t.remainingAfter(count((available - total).clamp(0, available))),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 6),
          Text(t.ownerWillCount, style: const TextStyle(fontSize: 15, color: AppColors.muted)),
        ],
      ),
      bottomNavigationBar: BottomBar(
        children: [
          ActionButton(
            label: t.sendToOwner,
            onPressed: total <= 0 || total > available
                ? null
                : () async {
                    final ok = await runAction(context, () => repo.submitHandIn(job.id, good: _good, damaged: _damaged));
                    if (ok && mounted) setState(() => _sent = true);
                  },
          ),
        ],
      ),
    );
  }
}
