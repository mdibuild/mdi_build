import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../app/theme/module_colors.dart';
import '../../../core/models/payment.dart';
import '../../../core/models/project.dart';
import '../../../core/providers/missing_table.dart';
import '../../../core/utils/formatting.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/project_module_scaffold.dart';
import '../../projects/presentation/providers/project_scope_provider.dart';
import '../../projects/presentation/providers/projects_providers.dart';
import 'payment_form_page.dart';
import 'payment_ui.dart';
import 'payments_providers.dart';
import 'receipt_actions.dart';

const _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// « décembre 2026 ».
String monthLabel(DateTime d) => '${_months[d.month - 1]} ${d.year}';

/// Module Encaissements : sommes reçues des clients, reçus à imprimer ou à
/// envoyer, et factures / situations qui restent à encaisser.
class EncaissementsPage extends ConsumerStatefulWidget {
  const EncaissementsPage({super.key, this.today});

  /// Date du jour (tests).
  final DateTime? today;

  @override
  ConsumerState<EncaissementsPage> createState() => _EncaissementsPageState();
}

class _EncaissementsPageState extends ConsumerState<EncaissementsPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Payment p, String query, Map<String, String> projectNames) {
    if (query.isEmpty) {
      return true;
    }
    final text = [
      p.number,
      p.payerName,
      p.reference,
      p.bank,
      p.notes,
      p.method.label,
      formatAmount(p.amount),
      formatDay(p.date),
      projectNames[p.projectId] ?? '',
    ].join(' ').toLowerCase();
    return query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .every(text.contains);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final canEdit = canEditPayments(ref);
    final paymentsAsync = ref.watch(scopedPaymentsProvider);
    final allProjects = ref.watch(projectScopeAllProvider);
    final projectNames = {
      for (final p in ref.watch(projectsProvider).value ?? const <Project>[])
        p.id: p.name,
    };
    final missing =
        paymentsAsync.hasError && isMissingTableError(paymentsAsync.error!);

    return ProjectModuleScaffold(
      appBar: AppBar(
        title: const Text('Encaissements'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: () {
              ref.invalidate(projectPaymentsProvider);
              ref.invalidate(projectPaymentTargetsProvider);
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: canEdit && !missing
          ? FloatingActionButton.extended(
              onPressed: () => openPaymentForm(context),
              icon: const Icon(Icons.point_of_sale_outlined),
              label: const Text('Encaisser'),
            )
          : null,
      body: paymentsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              isMissingTableError(error)
                  ? 'Les encaissements ne sont pas encore activés dans la '
                      'base de données (script SQL 2026_encaissements.sql).'
                  : 'Lecture impossible : $error',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (payments) {
          final today = widget.today ?? DateTime.now();
          final totals = PaymentTotals(payments, today: today);
          final toCollect = ref.watch(scopedToCollectProvider);
          final due =
              toCollect.value?.fold<double>(0, (sum, t) => sum + t.remaining);
          final query = _search.text.trim();
          final shown = [
            for (final p in payments)
              if (_matches(p, query, projectNames)) p,
          ];
          final byMonth = <String, List<Payment>>{};
          for (final p in shown) {
            byMonth.putIfAbsent(monthLabel(p.date), () => []).add(p);
          }

          String subtitleOf(Payment p) {
            final target = ref
                .watch(projectPaymentTargetsProvider(p.projectId))
                .value
                ?.targetOf(p);
            return [
              capitalizeFirst(target?.label ?? receiptPurposeFallback(p)),
              if (allProjects) projectNames[p.projectId] ?? '',
            ].where((s) => s.isNotEmpty).join(' · ');
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              _Tiles(tiles: [
                PremiumMetricTile(
                  label: 'Encaissé',
                  value: formatAmount(totals.total),
                  icon: Icons.savings_outlined,
                  color: ModuleColors.encaissements,
                ),
                PremiumMetricTile(
                  label: 'Ce mois-ci (${monthLabel(today)})',
                  value: formatAmount(totals.thisMonth),
                  icon: Icons.calendar_month_outlined,
                  color: ModuleColors.encaissements,
                ),
                PremiumMetricTile(
                  label: 'Reçus',
                  value: '${totals.count}',
                  icon: Icons.receipt_outlined,
                  color: ModuleColors.factures,
                ),
                PremiumMetricTile(
                  label: 'Reste à encaisser',
                  value: due == null ? '…' : formatAmount(due),
                  icon: Icons.hourglass_bottom_outlined,
                  color: (due ?? 0) > 0.005 ? colors.warning : colors.textSoft,
                ),
              ]),
              if ((toCollect.value ?? const []).isNotEmpty) ...[
                const SizedBox(height: 18),
                const PremiumSectionHeader(
                  title: 'À encaisser',
                  subtitle: 'Factures émises et situations validées pas '
                      'encore réglées, de la plus ancienne à la plus récente.',
                ),
                const SizedBox(height: 8),
                for (final t in toCollect.value!)
                  _ToCollectRow(
                    target: t,
                    projectName: allProjects ? projectNames[t.projectId] : null,
                    canEdit: canEdit,
                  ),
              ],
              const SizedBox(height: 18),
              const PremiumSectionHeader(
                title: 'Reçus',
                subtitle: 'Touchez un reçu pour l’imprimer ; le menu ⋮ '
                    'permet de l’envoyer au client.',
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Rechercher (n°, client, montant, chèque…)',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Effacer',
                          onPressed: () => setState(_search.clear),
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              if (payments.isEmpty)
                PremiumSurfaceCard(
                  child: Text(
                    canEdit
                        ? 'Aucun encaissement. Touchez « Encaisser » pour '
                            'enregistrer un paiement reçu et faire son reçu.'
                        : 'Aucun encaissement.',
                  ),
                )
              else if (shown.isEmpty)
                const PremiumSurfaceCard(
                  child: Text('Aucun reçu ne correspond à la recherche.'),
                ),
              for (final month in byMonth.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        capitalizeFirst(month.key),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: colors.title,
                        ),
                      ),
                    ),
                    Text(
                      formatAmount(
                          month.value.fold<double>(0, (s, p) => s + p.amount)),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: ModuleColors.encaissements,
                      ),
                    ),
                  ]),
                ),
                for (final p in month.value)
                  PaymentTile(payment: p, subtitle: subtitleOf(p)),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ToCollectRow extends StatelessWidget {
  const _ToCollectRow({
    required this.target,
    required this.canEdit,
    this.projectName,
  });

  final PaymentTarget target;
  final String? projectName;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PremiumSurfaceCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  capitalizeFirst(target.label),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: colors.title),
                ),
                Text(
                  [
                    if (projectName != null) projectName!,
                    'du ${formatDay(target.date)}',
                    'réglé ${formatAmount(target.paid)} '
                        'sur ${formatAmount(target.total)}',
                  ].join(' · '),
                  style: TextStyle(fontSize: 12.5, color: colors.textSoft),
                ),
                Text(
                  'Reste ${formatAmount(target.remaining)}',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: colors.warning),
                ),
              ],
            ),
          ),
          if (canEdit)
            FilledButton.tonalIcon(
              onPressed: () => openPaymentForm(
                context,
                projectId: target.projectId,
                kind: target.kind,
                targetId: target.id,
              ),
              icon: const Icon(Icons.point_of_sale_outlined, size: 18),
              label: const Text('Encaisser'),
            ),
        ]),
      ),
    );
  }
}

class _Tiles extends StatelessWidget {
  const _Tiles({required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = (constraints.maxWidth / 230).floor().clamp(1, 4);
      const gap = 10.0;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final t in tiles) SizedBox(width: width, child: t)],
      );
    });
  }
}
