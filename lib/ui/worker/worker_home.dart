import 'package:flutter/material.dart';

import '../../logic/calculations.dart';
import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../view_helpers.dart';
import '../widgets.dart';
import 'hand_in_screen.dart';

/// A worker's only screen: pieces pending with them, their open jobs, and
/// a button to hand in finished pieces. Quantities only, never money.
class WorkerHome extends StatelessWidget {
  const WorkerHome({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final user = context.currentUser;
    if (user == null) return const SizedBox.shrink();
    final now = repo.now();
    final jobs = repo.jobsOf(user.id);
    final open = jobs.where((j) => j.isOpen).toList()..sort((a, b) => a.number.compareTo(b.number));
    final done = jobs.where((j) => !j.isOpen).toList();
    final pending = open.fold<int>(0, (sum, j) => sum + j.pending);

    // Owner decisions from the last 3 days, newest first.
    final recent =
        repo.handIns
            .where(
              (h) =>
                  h.workerId == user.id &&
                  !h.isWaiting &&
                  h.enteredBy == user.id &&
                  h.decidedAt != null &&
                  now.difference(h.decidedAt!).inDays < 3,
            )
            .toList()
          ..sort((a, b) => b.decidedAt!.compareTo(a.decidedAt!));

    return Scaffold(
      appBar: AppHeader(
        brand: true,
        actions: [
          HeaderTextButton(
            label: lang == AppLanguage.gu ? 'English' : 'ગુજરાતી',
            tooltip: t.switchLanguage,
            onPressed: () => runAction(context, () => repo.setLanguage(user.id, lang == AppLanguage.gu ? AppLanguage.en : AppLanguage.gu)),
          ),
          PopupMenuButton<String>(
            tooltip: t.menu,
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onSelected: (value) {
              if (value == 'signout') context.auth.signOut();
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'signout',
                child: Row(
                  children: [
                    const Icon(Icons.logout, color: AppColors.muted),
                    const SizedBox(width: 12),
                    Text(t.signOut),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: pagePadding,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(t.hello(user.label(lang)), style: Theme.of(context).textTheme.titleLarge),
          ),
          for (final h in recent.take(2)) ...[
            const SizedBox(height: 8),
            h.status == HandInStatus.confirmed
                ? NoteBox(
                    tone: NoteTone.success,
                    title: t.ownerConfirmedBanner(count(h.finalTotal)),
                    text: [
                      dayText(t, h.decidedAt!, now, lang),
                      if (h.countChanged) t.ownerCounted(count(h.finalGood), count(h.finalDamaged)),
                    ].join(' · '),
                  )
                : NoteBox(tone: NoteTone.warning, title: t.ownerRejectedBanner(count(h.total)), text: dayText(t, h.decidedAt!, now, lang)),
          ],
          const SizedBox(height: 12),
          AppCard(
            color: AppColors.goldSoft,
            borderColor: AppColors.gold,
            child: Row(
              children: [
                Expanded(
                  child: Text(t.pendingWithYou, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                ),
                BigNumber(count(pending), t.unitPcs, size: 34),
              ],
            ),
          ),
          if (open.isNotEmpty) SectionTitle(t.openJobsHeading),
          for (final j in open) ...[_OpenJobCard(job: j), const SizedBox(height: 12)],
          if (jobs.isEmpty) ...[const SizedBox(height: 16), EmptyNote(t.noJobsWorker)],
          if (done.isNotEmpty) ...[
            SectionTitle(t.completedJobs),
            CardList(
              children: [
                for (final j in done.take(20))
                  ListRow(
                    title: t.jobLine('${j.number}', j.productName.label(lang)),
                    subtitle: j.closedByHand
                        ? '${t.returnedOf(count(j.returned), count(j.pieces))} · ${t.closedByOwner}'
                        : t.returnedOf(count(j.returned), count(j.pieces)),
                    below: Align(
                      alignment: Alignment.centerLeft,
                      child: StatusChip(t.doneChip, color: AppColors.green, background: AppColors.greenSoft),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _OpenJobCard extends StatelessWidget {
  const _OpenJobCard({required this.job});

  final Job job;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final now = repo.now();
    final handIns = repo.handInsOf(job.id);
    final waiting = waitingPieces(job.id, handIns);
    final available = availableToHandIn(job, handIns);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.jobLine('${job.number}', job.productName.label(lang)), style: Theme.of(context).textTheme.titleMedium),
          Text(t.receivedOn(shortDate(job.issuedAt, lang)), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 10),
          StatRow(
            items: [
              (t.toMakeLabel, count(job.pieces), false),
              (t.returnedLabel, count(job.returned), false),
              (t.pendingLabel, count(job.pending), true),
            ],
          ),
          if (waiting > 0) ...[
            const SizedBox(height: 10),
            NoteBox(tone: NoteTone.gold, title: t.pcs(count(waiting)), text: t.waitingOwner),
          ],
          if (job.materialsSent.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(t.materialReceived, style: Theme.of(context).textTheme.labelMedium),
            Text(materialsText(job.materialsSent, lang), style: const TextStyle(fontSize: 15)),
          ],
          const SizedBox(height: 12),
          Text(t.historyHeading, style: Theme.of(context).textTheme.labelMedium),
          for (final h in handIns)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${dayText(t, h.createdAt, now, lang)} · ${t.historyReturned(count(h.finalGood), count(h.finalDamaged))}',
                      style: const TextStyle(fontSize: 15),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip.forHandIn(context, h.status),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              '${shortDate(job.issuedAt, lang)} · ${t.jobReceivedEntry(count(job.pieces))}',
              style: const TextStyle(fontSize: 15, color: AppColors.muted),
            ),
          ),
          const SizedBox(height: 10),
          if (available > 0)
            FilledButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HandInScreen(jobId: job.id))),
              child: Text(job.returned == 0 && waiting == 0 ? t.handInButton : t.handInRest(count(available))),
            )
          else
            Text(t.allHandedIn, style: const TextStyle(fontSize: 15, color: AppColors.muted)),
        ],
      ),
    );
  }
}
