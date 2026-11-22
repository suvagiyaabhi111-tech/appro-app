import 'package:flutter/material.dart';

import '../../logic/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../theme.dart';
import '../view_helpers.dart';
import '../widgets.dart';
import 'issue_job_screen.dart';
import 'job_screen.dart';
import 'products_tab.dart';
import 'purchase_screen.dart';
import 'stock_tab.dart';
import 'workers_tab.dart';

/// The owner's app: Home, Stock, Products and Workers.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _tab = 0;

  void _open(int tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          _HomeTab(onOpenTab: _open),
          const StockTab(),
          const ProductsTab(),
          const WorkersTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _open,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: t.navHome),
          NavigationDestination(
            icon: const Icon(Icons.inventory_2_outlined),
            selectedIcon: const Icon(Icons.inventory_2),
            label: t.navStock,
          ),
          NavigationDestination(icon: const Icon(Icons.category_outlined), selectedIcon: const Icon(Icons.category), label: t.navProducts),
          NavigationDestination(icon: const Icon(Icons.groups_outlined), selectedIcon: const Icon(Icons.groups), label: t.navWorkers),
        ],
      ),
    );
  }
}

/// Header actions for the owner's main tabs: language switch and sign out.
List<Widget> ownerHeaderActions(BuildContext context) {
  final t = context.t;
  final user = context.currentUser;
  final lang = context.lang;
  final repo = context.repo;
  return [
    HeaderTextButton(
      label: 'EN · ગુ',
      tooltip: t.switchLanguage,
      onPressed: () {
        if (user == null) return;
        final next = lang == AppLanguage.en ? AppLanguage.gu : AppLanguage.en;
        runAction(context, () => repo.setLanguage(user.id, next));
      },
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
  ];
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({required this.onOpenTab});

  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final user = context.currentUser;
    final now = repo.now();
    final materials = repo.materialMap;
    final waiting = repo.waitingHandIns;
    final openJobs = repo.jobs.where((j) => j.isOpen).toList()..sort((a, b) => b.pending.compareTo(a.pending));
    final products = repo.activeProducts;

    return Scaffold(
      appBar: AppHeader(brand: true, actions: ownerHeaderActions(context)),
      body: ListView(
        padding: pagePadding,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${t.hello(user?.label(lang) ?? '')} · ${weekdayDate(now, lang)}',
                    style: const TextStyle(fontSize: 16, color: AppColors.muted),
                  ),
                ),
                if (context.demo) StatusChip(t.demoTitle, color: AppColors.rustDark, background: AppColors.goldSoft),
              ],
            ),
          ),
          for (final handIn in waiting) ...[const SizedBox(height: 12), _WaitingCard(handIn: handIn)],
          SectionTitle(
            t.withWorkers,
            trailing: Text(
              t.pendingPcs(count(repo.pendingAll)),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.rust),
            ),
          ),
          if (openJobs.isEmpty)
            EmptyNote(t.nothingWithWorkers)
          else
            CardList(
              children: [
                for (final job in openJobs)
                  ListRow(
                    title: repo.userName(job.workerId, lang),
                    subtitle:
                        '${t.jobLine('${job.number}', job.productName.label(lang))} · '
                        '${job.returned == 0 ? t.issuedCount(count(job.pieces)) : t.returnedOf(count(job.returned), count(job.pieces))}',
                    value: pcsText(context, job.pending),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobScreen(jobId: job.id))),
                  ),
              ],
            ),
          SectionTitle(
            t.canMakeTitle,
            trailing: TextButton(onPressed: () => onOpenTab(2), child: Text(t.allProducts)),
          ),
          if (products.isEmpty)
            EmptyNote(t.noProductsYet)
          else
            CardList(
              children: [
                for (final product in products)
                  Builder(
                    builder: (context) {
                      final result = repo.canMakeProduct(product, materials);
                      final limiting = result.limitingMaterialId == null ? null : materials[result.limitingMaterialId];
                      String? sub;
                      if (!result.hasRecipe) {
                        sub = t.noRecipe;
                      } else if (result.pieces == 0 && limiting != null && limiting.stock <= 0) {
                        sub = t.outOfStockNamed(limiting.label(lang));
                      }
                      return ListRow(
                        title: product.label(lang),
                        subtitle: sub,
                        value: result.hasRecipe ? pcsText(context, result.pieces) : '—',
                        valueColor: result.hasRecipe && result.pieces == 0 ? AppColors.red : null,
                        onTap: () => onOpenTab(2),
                      );
                    },
                  ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        children: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PurchaseScreen())),
            child: Text(t.addPurchase),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const IssueJobScreen())),
            child: Text(t.issueJob),
          ),
        ],
      ),
    );
  }
}

class _WaitingCard extends StatelessWidget {
  const _WaitingCard({required this.handIn});

  final HandIn handIn;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final lang = context.lang;
    final repo = context.repo;
    final job = repo.jobById(handIn.jobId);
    final name = repo.userName(handIn.workerId, lang);
    return Semantics(
      button: true,
      child: AppCard(
        color: AppColors.goldSoft,
        borderColor: AppColors.gold,
        onTap: job == null ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobScreen(jobId: job.id))),
        child: Row(
          children: [
            const Icon(Icons.inbox_outlined, color: AppColors.rust, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.needsOk,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.rust, letterSpacing: 0.5),
                  ),
                  Text(t.handedInTitle(name, count(handIn.total)), style: Theme.of(context).textTheme.titleSmall),
                  Text(
                    t.handedInSub(job?.productName.label(lang) ?? '', count(handIn.good), count(handIn.damaged)),
                    style: const TextStyle(fontSize: 15, color: AppColors.ink),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.rust),
          ],
        ),
      ),
    );
  }
}
