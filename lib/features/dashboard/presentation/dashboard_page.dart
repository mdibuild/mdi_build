import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/module_colors.dart';
import '../../../core/models/dashboard_metrics.dart';
import '../../../core/models/site_journal_entry.dart';
import '../../../shared/presentation/app_navigation.dart';
import '../../../shared/presentation/module_filters.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/project_module_scaffold.dart';
import '../../../shared/presentation/signature_icon.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import '../../projects/presentation/providers/project_scope_provider.dart';
import '../../projects/presentation/providers/selected_project_provider.dart';
import 'providers/dashboard_providers.dart';
import 'widgets/finance_checklist_card.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  String _query = '';
  String _view = 'all';

  bool _matches(String value) =>
      value.toLowerCase().contains(_query.trim().toLowerCase());

  void _resetFilters() => setState(() {
        _query = '';
        _view = 'all';
      });

  @override
  Widget build(BuildContext context) {
    final projectAsync = ref.watch(selectedProjectProvider);
    final metricsAsync = ref.watch(dashboardMetricsProvider);

    return ProjectModuleScaffold(
      appBar: AppBar(title: const Text('Tableau de bord')),
      body: metricsAsync.when(
        data: (metrics) => projectAsync.when(
          data: (project) => _content(context, metrics, project?.name),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Text('Erreur projet : $error')),
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Erreur dashboard : $error')),
      ),
    );
  }

  Widget _content(
      BuildContext context, DashboardMetrics metrics, String? projectName) {
    final colors = context.palette;
    final scopeAll = ref.watch(projectScopeAllProvider);
    final profile = ref.watch(currentProfileProvider).value;
    final project = ref.watch(selectedProjectProvider).value;

    final showIndicators = _view != 'activity';
    final showActivity = _view != 'indicators';
    final metricCount = showIndicators
        ? ['Projets', 'Tâches', 'Achats', 'Rapports', 'Documents', 'Devis']
            .where(_matches)
            .length
        : 0;
    final statusCount = showIndicators
        ? [
            'Tâches terminées',
            'Tâches en retard',
            'Rapports automatiques',
            'Rapports manuels'
          ].where(_matches).length
        : 0;
    final showProgress = showIndicators &&
        metrics.tasksCount > 0 &&
        _matches('Avancement des tâches');
    final highlights = showActivity
        ? metrics.highlights.where(_matches).toList()
        : const <String>[];
    final recentReports = showActivity
        ? metrics.recentReportTitles.where(_matches).toList()
        : const <String>[];
    final resultCount = metricCount +
        statusCount +
        (showProgress ? 1 : 0) +
        highlights.length +
        recentReports.length;
    final hasFilters = _query.trim().isNotEmpty || _view != 'all';

    final firstName = (profile?.fullName.trim() ?? '').split(' ').first;
    final today = DateTime.now();
    final scopeLabel = scopeAll || projectName == null
        ? 'Vue globale · tous les projets'
        : projectName;

    void detail(String title, IconData icon, int total,
            List<DashboardListItem> items, String route) =>
        _showMetricDetail(context,
            title: title, icon: icon, total: total, items: items, route: route);

    final tiles = <Widget>[
      if (_matches('Projets'))
        PremiumMetricTile(
          label: 'Projets',
          value: '${metrics.projectsCount}',
          icon: Icons.apartment_outlined,
          color: ModuleColors.projects,
          onTap: () => detail('Projets', Icons.apartment_outlined,
              metrics.projectsCount, metrics.projectsPreview, '/projects'),
        ),
      if (_matches('Tâches'))
        PremiumMetricTile(
          label: 'Tâches',
          value: '${metrics.tasksCount}',
          icon: Icons.event_note_outlined,
          color: ModuleColors.planning,
          onTap: () => detail('Tâches', Icons.event_note_outlined,
              metrics.tasksCount, metrics.tasksPreview, '/planning'),
        ),
      if (_matches('Devis'))
        PremiumMetricTile(
          label: 'Devis',
          value: '${metrics.quotesCount}',
          icon: Icons.request_quote_outlined,
          color: ModuleColors.devis,
          onTap: () => detail('Devis', Icons.request_quote_outlined,
              metrics.quotesCount, metrics.quotesPreview, '/devis'),
        ),
      if (_matches('Achats'))
        PremiumMetricTile(
          label: 'Achats',
          value: '${metrics.purchasesCount}',
          icon: Icons.shopping_cart_outlined,
          color: ModuleColors.achats,
          onTap: () => detail('Achats', Icons.shopping_cart_outlined,
              metrics.purchasesCount, metrics.purchasesPreview, '/achats'),
        ),
      if (_matches('Documents'))
        PremiumMetricTile(
          label: 'Documents',
          value: '${metrics.documentsCount}',
          icon: Icons.folder_outlined,
          color: ModuleColors.documents,
          onTap: () => detail('Documents', Icons.folder_outlined,
              metrics.documentsCount, metrics.documentsPreview, '/documents'),
        ),
      if (_matches('Rapports'))
        PremiumMetricTile(
          label: 'Rapports',
          value: '${metrics.reportsCount}',
          icon: Icons.description_outlined,
          color: ModuleColors.reports,
          onTap: () => detail('Rapports', Icons.description_outlined,
              metrics.reportsCount, metrics.reportsPreview, '/reports'),
        ),
    ];

    final operational = (statusCount > 0 || showProgress)
        ? _Panel(
            title: 'Pilotage opérationnel',
            subtitle: 'Avancement et signaux du chantier',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showProgress) ...[
                  _ProgressBlock(
                    done: metrics.doneTasksCount,
                    total: metrics.tasksCount,
                  ),
                  if (statusCount > 0) const SizedBox(height: 14),
                ],
                for (final row in [
                  (
                    'Tâches terminées',
                    Icons.task_alt_rounded,
                    metrics.doneTasksCount,
                    colors.success,
                    '/planning'
                  ),
                  (
                    'Tâches en retard',
                    Icons.warning_amber_rounded,
                    metrics.lateTasksCount,
                    colors.danger,
                    '/planning'
                  ),
                  (
                    'Rapports automatiques',
                    Icons.auto_awesome_outlined,
                    metrics.autoReportsCount,
                    colors.info,
                    '/reports'
                  ),
                  (
                    'Rapports manuels',
                    Icons.edit_note_outlined,
                    metrics.manualReportsCount,
                    colors.purple,
                    '/reports'
                  ),
                ])
                  if (_matches(row.$1))
                    _StatusRow(
                      icon: row.$2,
                      label: row.$1,
                      value: '${row.$3}',
                      color: row.$4,
                      onTap: () => context.go(row.$5),
                    ),
              ],
            ),
          )
        : null;

    final shortcuts = !hasFilters ? _QuickAccess(ref: ref) : null;

    final vigilance = showActivity && (highlights.isNotEmpty || !hasFilters)
        ? _Panel(
            title: 'Points de vigilance',
            subtitle: 'Ce qui demande votre attention',
            child: highlights.isEmpty
                ? const _EmptyLine(
                    icon: Icons.verified_outlined,
                    text: 'Rien à signaler pour le moment.')
                : Column(children: [
                    for (final line in highlights) _AlertLine(text: line),
                  ]),
          )
        : null;

    final reports = showActivity && (recentReports.isNotEmpty || !hasFilters)
        ? _Panel(
            title: 'Rapports récents',
            subtitle: 'Derniers rapports produits',
            trailing: TextButton(
              onPressed: () => context.go('/reports'),
              child: const Text('Tout voir'),
            ),
            child: recentReports.isEmpty
                ? const _EmptyLine(
                    icon: Icons.description_outlined,
                    text: 'Aucun rapport récent.')
                : Column(children: [
                    for (final title in recentReports)
                      _ReportLine(
                        title: title,
                        onTap: () => context.go('/reports'),
                      ),
                  ]),
          )
        : null;

    final left = <Widget>[
      if (showIndicators) FinanceChecklistCard(project: project),
      if (operational != null) operational,
    ];
    final right = <Widget>[
      if (shortcuts != null) shortcuts,
      if (vigilance != null) vigilance,
      if (reports != null) reports,
    ];

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(dashboardMetricsProvider);
        await ref.read(dashboardMetricsProvider.future);
      },
      child: LayoutBuilder(builder: (context, constraints) {
        final compact = constraints.maxWidth < AppBreakpoints.compact;
        final wide = constraints.maxWidth >= 1100;
        final pad = compact ? 14.0 : 20.0;
        return ListView(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 32),
          children: [
            PremiumHeroHeader(
              title: firstName.isEmpty ? 'Bonjour' : 'Bonjour $firstName',
              subtitle: '${journalDayLabel(today)} · $scopeLabel',
              trailing: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => context.go('/reports'),
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('Rapports'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/planning'),
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: const Text('Planning'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ModuleFilterBar(
              searchQuery: _query,
              onSearchChanged: (value) => setState(() => _query = value),
              searchHint: 'Rechercher un indicateur ou un rapport…',
              onReset: hasFilters ? _resetFilters : null,
              resultLabel: hasFilters ? '$resultCount résultats' : null,
              filters: [
                ModuleFilterDropdown<String>(
                  label: 'Vue',
                  width: 220,
                  value: _view,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('Tout')),
                    DropdownMenuItem(
                        value: 'indicators', child: Text('Indicateurs')),
                    DropdownMenuItem(
                        value: 'activity', child: Text('Activité et rapports')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _view = value);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (hasFilters && resultCount == 0)
              const PremiumSurfaceCard(
                child: PremiumEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Aucun résultat pour ces filtres.',
                  message: 'Modifiez la recherche ou réinitialisez la vue.',
                ),
              ),
            if (metricCount > 0) ...[
              const PremiumSectionHeader(
                title: 'Vue exécutive',
                subtitle: 'Chiffres clés · touchez une tuile pour le détail',
              ),
              const SizedBox(height: 12),
              PremiumMetricGrid(minTileWidth: 180, children: tiles),
              const SizedBox(height: 20),
            ],
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: _column(left)),
                  if (left.isNotEmpty && right.isNotEmpty)
                    const SizedBox(width: 16),
                  Expanded(flex: 2, child: _column(right)),
                ],
              )
            else
              _column([...left, ...right]),
          ],
        );
      }),
    );
  }

  static Widget _column(List<Widget> children) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final child in children)
            Padding(padding: const EdgeInsets.only(bottom: 16), child: child),
        ],
      );
}

/// Carte de section du tableau de bord (titre, sous-titre, contenu).
class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return PremiumSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PremiumSectionHeader(
              title: title, subtitle: subtitle, trailing: trailing),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _ProgressBlock extends StatelessWidget {
  const _ProgressBlock({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final theme = Theme.of(context);
    final ratio = total == 0 ? 0.0 : done / total;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.tile),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text('Avancement des tâches',
                    style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600, color: colors.title)),
              ),
              Text(
                '${(ratio * 100).round()} %',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: colors.readable(colors.success),
                  fontWeight: FontWeight.w700,
                  fontSize: 20,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: colors.border,
              color: colors.success,
            ),
          ),
          const SizedBox(height: 8),
          Text('$done terminée(s) sur $total',
              style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        child: Row(
          children: [
            SignatureIcon(icon, size: 34, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  style:
                      theme.textTheme.bodyMedium?.copyWith(color: colors.text)),
            ),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                color: colors.title,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right,
                color: colors.textSoft.withValues(alpha: 0.7), size: 18),
          ],
        ),
      ),
    );
  }
}

/// Raccourcis vers les rubriques les plus utilisées (selon les droits).
class _QuickAccess extends StatelessWidget {
  const _QuickAccess({required this.ref});

  final WidgetRef ref;

  static const _items = [
    ('Devis', Icons.request_quote_outlined, '/devis'),
    ('Factures', Icons.receipt_long_outlined, '/factures'),
    ('Encaisser', Icons.point_of_sale_outlined, '/encaissements'),
    ('Achats', Icons.shopping_cart_outlined, '/achats'),
    ('Planning', Icons.calendar_month_outlined, '/planning'),
    ('Journal', Icons.menu_book_outlined, '/journal'),
    ('Métré', Icons.straighten_outlined, '/metrage'),
    ('Documents', Icons.folder_outlined, '/documents'),
    ('Messagerie', Icons.forum_outlined, '/chat'),
  ];

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final item in _items)
        if (routeVisible(ref, item.$3)) item,
    ];
    return _Panel(
      title: 'Accès rapide',
      subtitle: 'Vos rubriques en un geste',
      child: LayoutBuilder(builder: (context, constraints) {
        const gap = 8.0;
        final columns = constraints.maxWidth < 330 ? 2 : 3;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: _Shortcut(
                  label: item.$1,
                  icon: item.$2,
                  color: ModuleColors.forRoute(item.$3),
                  onTap: () => context.go(item.$3),
                ),
              ),
          ],
        );
      }),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Material(
      color: colors.surfaceAlt,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.tile),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              SignatureIcon(icon, size: 34, color: color),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.title,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlertLine extends StatelessWidget {
  const _AlertLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 1),
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: colors.warning.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.priority_high_rounded,
                size: 13, color: colors.readable(colors.warning)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: colors.text)),
          ),
        ],
      ),
    );
  }
}

class _ReportLine extends StatelessWidget {
  const _ReportLine({required this.title, required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            const SignatureIcon(Icons.description_outlined,
                size: 32, color: ModuleColors.reports),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.title, fontWeight: FontWeight.w500)),
            ),
            Icon(Icons.chevron_right,
                size: 18, color: colors.textSoft.withValues(alpha: 0.7)),
          ],
        ),
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Row(children: [
      Icon(icon, size: 18, color: colors.textSoft),
      const SizedBox(width: 8),
      Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
    ]);
  }
}

/// Affiche une fiche détaillée (bottom sheet) pour une tuile du dashboard :
/// un aperçu des éléments de la catégorie, sans quitter le tableau de bord,
/// avec un bouton facultatif pour ouvrir la section complète.
void _showMetricDetail(
  BuildContext context, {
  required String title,
  required IconData icon,
  required int total,
  required List<DashboardListItem> items,
  required String route,
}) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final colors = sheetContext.palette;

      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        builder: (innerContext, scrollController) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: colors.petrolSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(icon, color: colors.petrol),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '$title ($total)',
                        style: Theme.of(sheetContext)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: items.isEmpty
                      ? Center(
                          child: Text(
                            'Aucun élément à afficher.\n'
                            'Sélectionnez un projet pour voir le détail.',
                            textAlign: TextAlign.center,
                            style: Theme.of(sheetContext).textTheme.bodyLarge,
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, index) {
                            final item = items[index];
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: colors.surfaceAlt,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: colors.border),
                              ),
                              child: Row(
                                children: [
                                  Icon(icon, size: 18, color: colors.petrol),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.title,
                                          style: Theme.of(sheetContext)
                                              .textTheme
                                              .bodyLarge,
                                        ),
                                        if (item.subtitle != null) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            item.subtitle!,
                                            style: Theme.of(sheetContext)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      context.go(route);
                    },
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Ouvrir la section'),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
