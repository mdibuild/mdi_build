import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../app/theme/module_colors.dart';
import '../../../core/models/project.dart';
import '../../../core/models/project_quote.dart';
import '../../../core/models/role_permissions.dart';
import '../../../core/models/work_situation.dart';
import '../../../core/utils/formatting.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../devis/presentation/providers/devis_providers.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import '../../projects/presentation/providers/project_scope_provider.dart';
import '../../projects/presentation/providers/projects_providers.dart';
import '../../settings/presentation/providers/role_permissions_providers.dart';
import 'situation_page.dart';
import 'situations_providers.dart';

/// Onglet « Situations » du module Métré & Devis : facturation des devis à
/// l'avancement, marché par marché.
class SituationsTab extends ConsumerWidget {
  const SituationsTab({super.key, this.today});

  /// Date du jour (fixée par les tests).
  final DateTime? today;

  static void _snack(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Ouvre une situation existante.
  static Future<void> open(
    BuildContext context,
    WidgetRef ref, {
    required SituationsData data,
    required WorkSituation situation,
    required ProjectQuote? quote,
    required bool canEdit,
  }) async {
    final ofQuote = data.ofQuote(situation.quoteId);
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SituationPage(
        situation: situation,
        lines: data.linesOf(situation),
        marketTitle: quote?.title ?? 'Marché',
        clientId: quote?.clientId,
        isLast: ofQuote.isNotEmpty && ofQuote.last.id == situation.id,
        canEdit: canEdit,
      ),
    ));
  }

  /// Prépare la situation suivante du devis (ou rouvre le brouillon en
  /// cours).
  static Future<void> startNext(
    BuildContext context,
    WidgetRef ref, {
    required ProjectQuote quote,
    DateTime? today,
  }) async {
    try {
      final data =
          await ref.read(projectSituationsProvider(quote.projectId).future);
      final ofQuote = data.ofQuote(quote.id);
      final last = ofQuote.isEmpty ? null : ofQuote.last;
      if (!context.mounted) {
        return;
      }
      if (last != null && last.isDraft) {
        _snack(
            context,
            'La situation n°${last.number} est encore en brouillon : '
            'terminez-la d’abord.');
        await open(context, ref,
            data: data, situation: last, quote: quote, canEdit: true);
        return;
      }
      final items =
          await ref.read(devisRepositoryProvider).fetchQuoteItems(quote.id);
      final profile = await ref.read(currentProfileProvider.future);
      if (!context.mounted) {
        return;
      }
      if (last == null && items.isEmpty) {
        _snack(context, 'Ce devis n’a aucune ligne à facturer.');
        return;
      }
      final draft = draftNextSituation(
        quote: quote,
        quoteItems: items,
        last: last,
        lastLines: last == null ? const [] : data.linesOf(last),
        today: today ?? DateTime.now(),
        createdBy: profile?.id,
      );
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => SituationPage(
          situation: draft.situation,
          lines: draft.lines,
          marketTitle: quote.title,
          clientId: quote.clientId,
          isLast: true,
        ),
      ));
    } catch (error) {
      if (context.mounted) {
        _snack(context, 'Impossible de préparer la situation : $error');
      }
    }
  }

  Future<void> _chooseQuote(
      BuildContext context, WidgetRef ref, List<ProjectQuote> quotes) async {
    final candidates = quotes
        .where((q) => q.status != 'annule' && q.status != 'archive')
        .toList()
      ..sort((a, b) {
        // Devis signés d'abord.
        final sa = a.status == 'signe' ? 0 : 1;
        final sb = b.status == 'signe' ? 0 : 1;
        return sa != sb ? sa - sb : b.createdAt.compareTo(a.createdAt);
      });
    if (candidates.isEmpty) {
      _snack(context, 'Aucun devis : créez d’abord le devis du marché.');
      return;
    }
    final names = {
      for (final p in ref.read(projectsProvider).value ?? const <Project>[])
        p.id: p.name,
    };
    final quote = await showDialog<ProjectQuote>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Situation sur quel devis ?'),
        children: [
          for (final q in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, q),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  q.status == 'signe'
                      ? Icons.verified_outlined
                      : Icons.request_quote_outlined,
                  color: q.status == 'signe'
                      ? context.palette.success
                      : context.palette.textSoft,
                ),
                title: Text(q.title),
                subtitle: Text([
                  if (names[q.projectId] != null) names[q.projectId]!,
                  q.status == 'signe' ? 'Signé' : 'Non signé',
                ].join(' · ')),
              ),
            ),
        ],
      ),
    );
    if (quote != null && context.mounted) {
      await startNext(context, ref, quote: quote, today: today);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette;
    final canEdit =
        ref.watch(moduleLevelProvider('devis')) == PermissionLevel.edit;
    final all = ref.watch(projectScopeAllProvider);
    final names = {
      for (final p in ref.watch(projectsProvider).value ?? const <Project>[])
        p.id: p.name,
    };
    final quotes = ref.watch(scopedQuotesProvider).value ?? const [];
    final dataAsync = ref.watch(scopedSituationsProvider);

    return dataAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '$error'.contains('work_situation')
                ? 'Les situations ne sont pas encore activées dans la base '
                    '(script SQL 2026_situations_travaux.sql).'
                : 'Lecture impossible : $error',
            textAlign: TextAlign.center,
          ),
        ),
      ),
      data: (data) {
        final quoteById = {for (final q in quotes) q.id: q};
        final quoteIds = {for (final s in data.situations) s.quoteId}.toList()
          ..sort((a, b) {
            DateTime latest(String id) => data
                .ofQuote(id)
                .map((s) => s.date)
                .reduce((x, y) => x.isAfter(y) ? x : y);
            return latest(b).compareTo(latest(a));
          });

        var billed = 0.0, paid = 0.0, retention = 0.0;
        for (final s in data.situations.where((s) => !s.isDraft)) {
          final t = data.totalsOf(s);
          billed += t.net;
          paid += s.amountPaid;
          retention += t.retention;
        }
        final toCollect = (billed - paid).clamp(0, double.infinity).toDouble();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            PremiumHeroHeader(
              title: 'Situations de travaux',
              subtitle: 'Facturez chaque devis au fur et à mesure de '
                  'l’avancement : retenue de garantie et avance déduites.',
              trailing: canEdit
                  ? FilledButton.icon(
                      onPressed: () => _chooseQuote(context, ref, quotes),
                      icon: const Icon(Icons.add),
                      label: const Text('Nouvelle situation'),
                    )
                  : null,
            ),
            const SizedBox(height: 16),
            _Tiles(tiles: [
              PremiumMetricTile(
                label: 'Marchés suivis',
                value: '${quoteIds.length}',
                icon: Icons.handshake_outlined,
                color: ModuleColors.devis,
              ),
              PremiumMetricTile(
                label: 'Facturé (net)',
                value: formatAmount(billed),
                icon: Icons.receipt_long_outlined,
                color: ModuleColors.factures,
              ),
              PremiumMetricTile(
                label: 'Encaissé',
                value: formatAmount(paid),
                icon: Icons.savings_outlined,
                color: colors.success,
              ),
              PremiumMetricTile(
                label: 'Reste à encaisser',
                value: formatAmount(toCollect),
                icon: Icons.hourglass_bottom_outlined,
                color: toCollect > 0.005 ? colors.warning : colors.textSoft,
              ),
              PremiumMetricTile(
                label: 'Retenues de garantie',
                value: formatAmount(retention),
                icon: Icons.lock_clock_outlined,
                color: ModuleColors.technique,
              ),
            ]),
            const SizedBox(height: 18),
            if (quoteIds.isEmpty)
              PremiumSurfaceCard(
                child: Column(children: [
                  const Icon(Icons.stacked_line_chart,
                      size: 40, color: ModuleColors.factures),
                  const SizedBox(height: 8),
                  Text(
                    'Aucune situation pour le moment.',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: colors.title,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Choisissez le devis du marché, indiquez l’avancement de '
                    'chaque ligne : l’application calcule le montant du mois, '
                    'la TVA, la retenue de garantie et le net à payer.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.textSoft),
                  ),
                ]),
              )
            else
              for (final quoteId in quoteIds)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _MarketCard(
                    quote: quoteById[quoteId],
                    situations: data.ofQuote(quoteId),
                    data: data,
                    projectName: all
                        ? names[data.ofQuote(quoteId).first.projectId]
                        : null,
                    canEdit: canEdit,
                    today: today,
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _Tiles extends StatelessWidget {
  const _Tiles({required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = (constraints.maxWidth / 220).floor().clamp(1, 5);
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

/// Un marché (devis) et ses situations.
class _MarketCard extends ConsumerWidget {
  const _MarketCard({
    required this.quote,
    required this.situations,
    required this.data,
    required this.projectName,
    required this.canEdit,
    required this.today,
  });

  final ProjectQuote? quote;
  final List<WorkSituation> situations;
  final SituationsData data;
  final String? projectName;
  final bool canEdit;
  final DateTime? today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette;
    final last = situations.last;
    final lastTotals = data.totalsOf(last);
    final progress = lastTotals.progressPercent;
    final q = quote;

    return PremiumSurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const SignatureIconBox(
                icon: Icons.handshake_outlined, color: ModuleColors.devis),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    q?.title ?? 'Devis supprimé',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: colors.title,
                    ),
                  ),
                  Text(
                    [
                      if (projectName != null) projectName!,
                      'Marché ${formatAmount(lastTotals.marketHt)} HT',
                    ].join(' · '),
                    style: TextStyle(color: colors.textSoft, fontSize: 13),
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress / 100,
                  minHeight: 10,
                  backgroundColor: colors.surfaceAlt,
                  color: progress >= 99.995
                      ? colors.success
                      : ModuleColors.factures,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Réalisé ${formatPercent(progress)}',
              style:
                  TextStyle(fontWeight: FontWeight.w800, color: colors.title),
            ),
          ]),
          const SizedBox(height: 8),
          for (final s in situations.reversed)
            _SituationRow(
              situation: s,
              totals: data.totalsOf(s),
              onTap: () => SituationsTab.open(context, ref,
                  data: data, situation: s, quote: q, canEdit: canEdit),
            ),
          if (canEdit && q != null && (progress < 99.995 || last.isDraft))
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  onPressed: () => SituationsTab.startNext(context, ref,
                      quote: q, today: today),
                  icon: Icon(last.isDraft ? Icons.edit_outlined : Icons.add),
                  label: Text(last.isDraft
                      ? 'Continuer la situation n°${last.number}'
                      : 'Situation n°${last.number + 1}'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SituationRow extends StatelessWidget {
  const _SituationRow({
    required this.situation,
    required this.totals,
    required this.onTap,
  });

  final WorkSituation situation;
  final SituationTotals totals;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final statusColor = situationStatusColor(context, situation.status);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.tint(statusColor, 0.18),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: statusColor.withValues(alpha: 0.6)),
            ),
            child: Text(
              'N°${situation.number}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: colors.title,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${formatDay(situation.date)} · cumul '
                  '${formatPercent(totals.progressPercent)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
                Text(
                  WorkSituation.statusLabel(situation.status),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatAmount(totals.net),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: colors.title,
                ),
              ),
              Text(
                'net à payer',
                style: TextStyle(fontSize: 11.5, color: colors.textSoft),
              ),
            ],
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, color: colors.textSoft),
        ]),
      ),
    );
  }
}

/// Icône carrée colorée (comme les tuiles).
class SignatureIconBox extends StatelessWidget {
  const SignatureIconBox({super.key, required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: Colors.white, size: 22),
    );
  }
}
