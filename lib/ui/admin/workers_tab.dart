import 'package:flutter/material.dart';

import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../view_helpers.dart';
import '../widgets.dart';
import 'admin_shell.dart';
import 'worker_form_screen.dart';
import 'worker_screen.dart';

/// All workers: pieces pending with each, pay owed, hand-ins waiting.
class WorkersTab extends StatelessWidget {
  const WorkersTab({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final repo = context.repo;
    final workers = repo.workers;

    return Scaffold(
      appBar: AppHeader(title: t.workersTitle, subtitle: t.workersCount('${workers.length}'), actions: ownerHeaderActions(context)),
      body: ListView(
        padding: pagePadding,
        children: [
          const SizedBox(height: 12),
          AppCard(
            color: AppColors.goldSoft,
            borderColor: AppColors.goldSoft,
            child: Row(
              children: [
                Expanded(
                  child: Text(t.pendingAllWorkers, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
                BigNumber(count(repo.pendingAll), t.unitPcs, size: 28),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (workers.isEmpty) EmptyNote(t.noWorkers),
          for (final w in workers) ...[_WorkerCard(worker: w), const SizedBox(height: 10)],
        ],
      ),
      bottomNavigationBar: BottomBar(
        children: [
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WorkerFormScreen())),
            icon: const Icon(Icons.person_add_alt_1_outlined),
            label: Text(t.addWorker),
          ),
        ],
      ),
    );
  }
}

class _WorkerCard extends StatelessWidget {
  const _WorkerCard({required this.worker});

  final AppUser worker;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final open = repo.openJobsOf(worker.id);
    final waiting = repo.waitingOfWorker(worker.id);
    final owed = repo.payOf(worker.id).owedPaise;

    String jobsLine;
    if (open.isEmpty) {
      jobsLine = t.noOpenJobs;
    } else if (open.length == 1) {
      final j = open.single;
      jobsLine =
          '${t.jobLine('${j.number}', j.productName.label(lang))} · '
          '${j.returned == 0 ? t.issuedOn(shortDate(j.issuedAt, lang)) : t.returnedOf(count(j.returned), count(j.pieces))}';
    } else {
      jobsLine = t.openJobsCount('${open.length}');
    }

    return AppCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => WorkerScreen(workerId: worker.id))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(worker.label(lang)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(worker.label(lang), style: Theme.of(context).textTheme.titleSmall)),
                    Text(pcsText(context, repo.pendingOf(worker.id)), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  ],
                ),
                Text(jobsLine, style: Theme.of(context).textTheme.bodySmall),
                Text(
                  t.payOwed(rupees(owed)),
                  style: const TextStyle(fontSize: 14, color: AppColors.ink, fontWeight: FontWeight.w600),
                ),
                if (waiting > 0 || !worker.active)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (waiting > 0)
                          StatusChip(t.waitingForOk(count(waiting)), color: AppColors.amber, background: AppColors.amberSoft),
                        if (!worker.active) StatusChip(t.loginOff, color: AppColors.red, background: AppColors.redSoft),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
