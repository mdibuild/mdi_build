import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../app/theme/module_colors.dart';
import '../../../core/models/payment.dart';
import '../../../core/models/project.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/models/work_situation.dart' show formatPercent;
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/project_module_scaffold.dart';
import '../../projects/presentation/providers/project_scope_provider.dart';
import '../../encaissements/presentation/payments_providers.dart';
import '../../reports/presentation/report_providers.dart';
import '../../situations/presentation/situations_providers.dart';
import '../domain/project_budget.dart';

/// Budget de chaque chantier de la portée (sélectionné ou tous).
final projectBudgetsProvider = FutureProvider<List<ProjectBudget>>((ref) async {
  final projects = await ref.watch(scopedProjectsProvider.future);
  Future<ProjectBudget> load(Project p) async {
    final (quotes, purchases, invoices) = await (
      ref.watch(reportQuotesProvider(p.id).future),
      ref.watch(reportPurchasesProvider(p.id).future),
      ref.watch(reportInvoicesProvider(p.id).future),
    ).wait;
    SituationsData situations;
    try {
      situations = await ref.watch(projectSituationsProvider(p.id).future);
    } catch (_) {
      // Situations pas encore activées dans la base.
      situations = const SituationsData([], {});
    }
    List<Payment> payments;
    try {
      payments = await ref.watch(projectPaymentsProvider(p.id).future);
    } catch (_) {
      // Encaissements pas encore activés, ou fermés à ce rôle.
      payments = const [];
    }
    return ProjectBudget(
      project: p,
      quotes: quotes.records,
      quoteItems: quotes.lines,
      purchases: purchases.records,
      purchaseItems: purchases.lines,
      invoices: invoices.records,
      invoiceItems: invoices.lines,
      situations: situations.situations,
      situationLines: situations.linesBySituation,
      payments: payments,
    );
  }

  return Future.wait([for (final p in projects) load(p)]);
});

/// Module Budget & rentabilité : prévu, dépensé, facturé, encaissé et marge
/// de chaque chantier, avec des alertes.
class BudgetPage extends ConsumerWidget {
  const BudgetPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette;
    final budgetsAsync = ref.watch(projectBudgetsProvider);
    return ProjectModuleScaffold(
      appBar: AppBar(
        title: const Text('Budget & rentabilité'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: () => ref.invalidate(projectBudgetsProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: budgetsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Lecture impossible : $error',
                textAlign: TextAlign.center),
          ),
        ),
        data: (budgets) {
          final list = [...budgets]
            ..sort((a, b) => _alertLevel(b).compareTo(_alertLevel(a)));
          final totals = BudgetTotals(list);
          final margin = totals.marginPercent;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const PremiumHeroHeader(
                title: 'Budget & rentabilité',
                subtitle: 'Marge brute, avancement des travaux et reste à '
                    'encaisser, chantier par chantier.',
              ),
              const SizedBox(height: 16),
              _Tiles(tiles: [
                PremiumMetricTile(
                  label: 'Marchés signés HT',
                  value: formatAmount(totals.marketHt),
                  icon: Icons.handshake_outlined,
                  color: ModuleColors.devis,
                ),
                PremiumMetricTile(
                  label: 'Achats engagés HT',
                  value: formatAmount(totals.committed),
                  icon: Icons.shopping_cart_outlined,
                  color: ModuleColors.achats,
                ),
                PremiumMetricTile(
                  label: margin == null
                      ? 'Marge brute (aucun devis signé)'
                      : 'Marge brute (${formatPercent(margin)})',
                  value: totals.hasMarket ? formatAmount(totals.margin) : '—',
                  icon: Icons.trending_up,
                  color: !totals.hasMarket
                      ? colors.textSoft
                      : totals.margin < 0
                          ? colors.danger
                          : (margin ?? 100) < 10
                              ? colors.warning
                              : colors.success,
                ),
                PremiumMetricTile(
                  label: 'Facturé',
                  value: formatAmount(totals.billed),
                  icon: Icons.receipt_long_outlined,
                  color: ModuleColors.factures,
                ),
                PremiumMetricTile(
                  label: 'Reste à encaisser',
                  value: formatAmount(totals.toCollect),
                  icon: Icons.hourglass_bottom_outlined,
                  color: totals.toCollect > 0.005
                      ? colors.warning
                      : colors.textSoft,
                ),
              ]),
              const SizedBox(height: 18),
              PremiumSectionHeader(
                title: list.length > 1 ? 'Chantiers' : 'Chantier',
                subtitle: list.length > 1
                    ? 'Les chantiers à surveiller sont en tête.'
                    : null,
              ),
              const SizedBox(height: 8),
              if (list.isEmpty)
                const PremiumSurfaceCard(
                  child: Text('Aucun chantier.'),
                ),
              for (final b in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: ProjectBudgetCard(budget: b),
                ),
              Text(
                'Marge brute = devis signés HT − achats commandés ou livrés '
                'HT. La main-d’œuvre (module Paye) n’est pas comptée : elle '
                'n’est pas rattachée à un chantier.',
                style: TextStyle(color: colors.textSoft, fontSize: 12.5),
              ),
            ],
          );
        },
      ),
    );
  }

  static int _alertLevel(ProjectBudget b) =>
      (b.hasMarket && b.margin < 0 ? 4 : 0) +
      (b.overBudget ? 2 : 0) +
      (b.lowMargin ? 1 : 0) +
      (b.spendingAhead ? 1 : 0);
}

class _Tiles extends StatelessWidget {
  const _Tiles({required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return PremiumMetricGrid(
      minTileWidth: 220,
      maxColumns: 5,
      spacing: 10,
      children: tiles,
    );
  }
}

/// Un chantier : alertes, jauges et chiffres.
class ProjectBudgetCard extends StatelessWidget {
  const ProjectBudgetCard({super.key, required this.budget});

  final ProjectBudget budget;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final b = budget;
    final marginColor = !b.hasMarket
        ? colors.textSoft
        : b.margin < 0
            ? colors.danger
            : b.lowMargin
                ? colors.warning
                : colors.success;
    final alerts = <(IconData, String, Color)>[
      if (b.marketHt <= 0)
        (
          Icons.info_outline,
          b.unsignedHt > 0
              ? 'Aucun devis signé (${formatAmount(b.unsignedHt)} HT en attente)'
              : 'Aucun devis signé',
          colors.info,
        ),
      if (b.margin < 0 && b.marketHt > 0)
        (Icons.report_outlined, 'Achats supérieurs au marché', colors.danger),
      if (b.overBudget)
        (
          Icons.warning_amber_rounded,
          'Achats (engagés + en cours) au-dessus du budget',
          colors.danger,
        ),
      if (b.lowMargin && b.margin >= 0)
        (Icons.trending_down, 'Marge faible (moins de 10 %)', colors.warning),
      if (b.spendingAhead)
        (
          Icons.speed,
          'Dépenses en avance sur les travaux',
          colors.warning,
        ),
    ];

    return PremiumSurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.project.name,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: colors.title,
                      ),
                    ),
                    Text(
                      b.budget > 0
                          ? 'Budget ${formatAmount(b.budget)}'
                          : 'Pas de budget saisi (fiche projet)',
                      style: TextStyle(color: colors.textSoft, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: colors.tint(marginColor, 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: marginColor, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Marge brute',
                      style: TextStyle(fontSize: 11.5, color: colors.textSoft),
                    ),
                    Text(
                      b.hasMarket ? formatAmount(b.margin) : '—',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: colors.title,
                      ),
                    ),
                    if (b.marginPercent != null)
                      Text(
                        formatPercent(b.marginPercent!),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: marginColor,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (alerts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in alerts)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: colors.tint(a.$3, 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: a.$3.withValues(alpha: 0.7)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(a.$1, size: 15, color: a.$3),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        a.$2,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                    ),
                  ]),
                ),
            ]),
          ],
          const SizedBox(height: 14),
          _Gauge(
            label: 'Avancement des travaux'
                '${b.progressFromSituations ? ' (situations)' : ''}',
            percent: b.progressPercent,
            color: ModuleColors.planning,
          ),
          if (b.budgetUsedPercent != null)
            _Gauge(
              label: b.budget > 0
                  ? 'Budget consommé (achats engagés)'
                  : 'Marché consommé (achats engagés)',
              percent: b.budgetUsedPercent!,
              color: b.overBudget || b.spendingAhead
                  ? colors.danger
                  : ModuleColors.achats,
            ),
          if (b.marketHt > 0)
            _Gauge(
              label: 'Facturé sur le marché TTC',
              percent: b.billed / (b.marketHt * 1.19) * 100,
              color: ModuleColors.factures,
            ),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth >= 640 ? 3 : 2;
            final width = (constraints.maxWidth - 12 * (columns - 1)) / columns;
            final figures = [
              ('Devis signés HT', b.marketHt, null),
              ('Achats engagés HT', b.committed, null),
              ('Achats en cours HT', b.pending, null),
              ('Facturé', b.billed, null),
              ('Encaissé', b.collected, colors.success),
              (
                'Reste à encaisser',
                b.toCollect,
                b.toCollect > 0.005 ? colors.warning : null
              ),
              if (b.retentions > 0)
                ('Retenues de garantie', b.retentions, null),
              if (b.advances > 0)
                ('Avances et paiements sans pièce', b.advances, null),
              if (b.hasMarket)
                (
                  'Marge si achats en cours',
                  b.projectedMargin,
                  b.projectedMargin < 0 ? colors.danger : null
                ),
            ];
            return Wrap(spacing: 12, runSpacing: 10, children: [
              for (final f in figures)
                SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.$1,
                        style: TextStyle(fontSize: 12, color: colors.textSoft),
                      ),
                      Text(
                        formatAmount(f.$2),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: f.$3 ?? colors.text,
                        ),
                      ),
                    ],
                  ),
                ),
            ]);
          }),
        ],
      ),
    );
  }
}

class _Gauge extends StatelessWidget {
  const _Gauge({
    required this.label,
    required this.percent,
    required this.color,
  });

  final String label;
  final double percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.text,
                ),
              ),
            ),
            Text(
              formatPercent(percent),
              style: TextStyle(fontWeight: FontWeight.w800, color: color),
            ),
          ]),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (percent / 100).clamp(0, 1).toDouble(),
              minHeight: 9,
              backgroundColor: colors.surfaceAlt,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
