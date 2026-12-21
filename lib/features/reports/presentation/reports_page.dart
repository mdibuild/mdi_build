import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../core/models/project.dart';
import '../../../core/models/role_permissions.dart';
import '../../../core/services/pdf_letterhead.dart';
import '../../../core/utils/formatting.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/project_module_scaffold.dart';
import '../../planning/presentation/gantt_print.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import '../../projects/presentation/providers/project_scope_provider.dart';
import '../../projects/presentation/providers/projects_providers.dart';
import '../../projects/presentation/providers/selected_project_provider.dart';
import '../../settings/presentation/providers/company_providers.dart';
import '../../settings/presentation/providers/role_permissions_providers.dart';
import '../domain/report_builder.dart';
import '../domain/report_period.dart';
import '../services/report_pdf.dart';
import 'report_providers.dart';

/// Module Rapports : on choisit la période, le projet et une ou plusieurs
/// rubriques ; l'aperçu se met à jour et le rapport s'imprime en PDF.
class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  static const _allKey = '__all__';

  ReportPeriod _period = ReportPeriod.of(ReportPreset.month);
  Set<ReportSection> _sections = {
    ReportSection.tasks,
    ReportSection.purchases,
  };
  bool _printing = false;

  void _snack(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _pickDay({required bool from}) async {
    final current = from ? _period.start : _period.end;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: from ? 'Date de début' : 'Date de fin',
    );
    if (picked == null || !mounted) {
      return;
    }
    final today = dateOnly(DateTime.now());
    final start = from ? picked : (_period.start ?? picked);
    final end = from ? (_period.end ?? today) : picked;
    setState(() => _period = ReportPeriod.custom(start, end));
  }

  Future<void> _selectProject(String? value) async {
    if (value == null) {
      return;
    }
    final scope = ref.read(projectScopeAllProvider.notifier);
    if (value == _allKey) {
      scope.set(true);
      return;
    }
    try {
      await ref.read(selectedProjectIdProvider.notifier).setProjectId(value);
      scope.set(false);
    } catch (_) {
      _snack('Impossible de changer de projet. Réessayez.');
    }
  }

  /// Rubriques cochées et ouvertes au rôle, dans l'ordre du menu.
  List<ReportSection> _visibleSections() => [
        for (final s in ReportSection.values)
          if (_sections.contains(s) &&
              ref.watch(moduleLevelProvider(s.permissionModule)) !=
                  PermissionLevel.none)
            s,
      ];

  Future<void> _print({required bool share}) async {
    final scopeAll = ref.read(projectScopeAllProvider);
    final project = ref.read(selectedProjectProvider).value;
    final projectId = scopeAll ? null : project?.id;
    final sections = _visibleSections();
    if (sections.isEmpty) {
      _snack('Cochez au moins une rubrique.');
      return;
    }
    setState(() => _printing = true);
    try {
      final results = await Future.wait([
        for (final s in sections)
          ref.read(reportSectionProvider(
              (section: s, projectId: projectId, period: _period)).future),
      ]);
      final company = await ref.read(currentCompanyProvider.future);
      final logo = await PdfLetterhead.fetchLogoBytes(company);
      final profile = await ref.read(currentProfileProvider.future);
      final bytes = await ReportPdf.build(
        sections: results,
        period: _period,
        projectLabel: scopeAll ? 'Tous les projets' : project?.name ?? '—',
        author: profile?.fullName ?? '',
        company: company,
        logoBytes: logo,
      );
      final name =
          'rapport_${_period.label.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}.pdf';
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: name);
      } else {
        await Printing.layoutPdf(name: name, onLayout: (_) async => bytes);
      }
    } catch (error) {
      _snack('Impression impossible : ${_errorText(error)}');
    } finally {
      if (mounted) {
        setState(() => _printing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scopeAll = ref.watch(projectScopeAllProvider);
    final project = ref.watch(selectedProjectProvider).value;
    final projects = ref.watch(projectsProvider).value ?? const <Project>[];
    final projectId = scopeAll ? null : project?.id;
    final available = [
      for (final s in ReportSection.values)
        if (ref.watch(moduleLevelProvider(s.permissionModule)) !=
            PermissionLevel.none)
          s,
    ];
    final visible = _visibleSections();

    return ProjectModuleScaffold(
      appBar: AppBar(
        title: const Text('Rapports'),
        actions: [
          IconButton(
            tooltip: 'Partager le PDF',
            onPressed: _printing ? null : () => _print(share: true),
            icon: const Icon(Icons.share_outlined),
          ),
          IconButton(
            tooltip: 'Imprimer le rapport',
            onPressed: _printing ? null : () => _print(share: false),
            icon: _printing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.print_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _FiltersCard(
            period: _period,
            onPeriod: (p) => setState(() => _period = p),
            onPickDay: _pickDay,
            projectValue: scopeAll ? _allKey : project?.id ?? _allKey,
            projects: projects,
            onProject: _selectProject,
            available: available,
            selected: _sections,
            onSections: (s) => setState(() => _sections = s),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _printing || visible.isEmpty
                ? null
                : () => _print(share: false),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(visible.isEmpty
                ? 'Cochez au moins une rubrique'
                : 'Imprimer le rapport (${visible.length} '
                    'rubrique${visible.length > 1 ? 's' : ''})'),
          ),
          const SizedBox(height: 12),
          for (final s in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _SectionPreview(
                query: (section: s, projectId: projectId, period: _period),
                periodLabel: _period.label,
              ),
            ),
        ],
      ),
    );
  }
}

String _errorText(Object error) {
  final text = '$error';
  if (text.contains('payroll_')) {
    return 'le module Paye n’est pas encore activé dans la base '
        '(script SQL 2026_paye.sql).';
  }
  if (text.contains('site_journal_entries')) {
    return 'le journal de chantier n’est pas encore activé dans la base '
        '(script SQL 2026_journal_chantier.sql).';
  }
  return text;
}

/// Période, projet et rubriques.
class _FiltersCard extends StatelessWidget {
  const _FiltersCard({
    required this.period,
    required this.onPeriod,
    required this.onPickDay,
    required this.projectValue,
    required this.projects,
    required this.onProject,
    required this.available,
    required this.selected,
    required this.onSections,
  });

  final ReportPeriod period;
  final ValueChanged<ReportPeriod> onPeriod;
  final Future<void> Function({required bool from}) onPickDay;
  final String projectValue;
  final List<Project> projects;
  final ValueChanged<String?> onProject;
  final List<ReportSection> available;
  final Set<ReportSection> selected;
  final ValueChanged<Set<ReportSection>> onSections;

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context)
        .textTheme
        .titleSmall
        ?.copyWith(fontWeight: FontWeight.w800);
    final validProject =
        projectValue == '__all__' || projects.any((p) => p.id == projectValue)
            ? projectValue
            : '__all__';

    return PremiumSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Période', style: title),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in ReportPreset.values)
              if (p != ReportPreset.custom)
                ChoiceChip(
                  label: Text(p.label),
                  selected: period.preset == p,
                  onSelected: (_) => onPeriod(ReportPeriod.of(p)),
                ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            IconButton(
              tooltip: 'Période précédente',
              onPressed:
                  period.canShift ? () => onPeriod(period.shift(-1)) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                period.label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              tooltip: 'Période suivante',
              onPressed:
                  period.canShift ? () => onPeriod(period.shift(1)) : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ]),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => onPickDay(from: true),
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Text(
                  period.start == null
                      ? 'Du : début'
                      : 'Du ${formatDay(period.start!)}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => onPickDay(from: false),
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Text(
                  period.end == null
                      ? 'Au : aujourd’hui'
                      : 'Au ${formatDay(period.end!)}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ]),
          const Divider(height: 24),
          DropdownButtonFormField<String>(
            key: ValueKey('projet:$validProject'),
            initialValue: validProject,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Projet',
              prefixIcon: Icon(Icons.apartment_outlined),
            ),
            items: [
              const DropdownMenuItem(
                value: '__all__',
                child: Text('Tous les projets'),
              ),
              for (final p in projects)
                DropdownMenuItem(
                  value: p.id,
                  child: Text(p.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: onProject,
          ),
          const Divider(height: 24),
          Row(children: [
            Expanded(child: Text('Rubriques', style: title)),
            TextButton(
              onPressed: () => onSections({...available}),
              child: const Text('Tout'),
            ),
            TextButton(
              onPressed: () => onSections({}),
              child: const Text('Aucune'),
            ),
          ]),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in available)
              FilterChip(
                label: Text(s.label),
                selected: selected.contains(s),
                onSelected: (on) => onSections(
                    on ? {...selected, s} : ({...selected}..remove(s))),
              ),
          ]),
        ],
      ),
    );
  }
}

/// Aperçu d'une rubrique : chiffres clés, début des tableaux, remarques.
class _SectionPreview extends ConsumerWidget {
  const _SectionPreview({required this.query, required this.periodLabel});

  final ReportQuery query;
  final String periodLabel;

  static const _previewRows = 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(reportSectionProvider(query));
    final colors = context.palette;
    final heading = Text(
      query.section.label,
      style: Theme.of(context)
          .textTheme
          .titleMedium
          ?.copyWith(fontWeight: FontWeight.w900),
    );

    return PremiumSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: async.when(
        loading: () => Row(children: [
          Expanded(child: heading),
          const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2)),
        ]),
        error: (error, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading,
            const SizedBox(height: 6),
            Text('Rubrique indisponible : ${_errorText(error)}',
                style: TextStyle(color: colors.danger)),
          ],
        ),
        data: (r) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading,
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in r.figures)
                Container(
                  constraints: const BoxConstraints(minWidth: 110),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: f.alert
                          ? colors.danger
                          : Theme.of(context).dividerColor,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(f.label,
                          style: Theme.of(context).textTheme.bodySmall),
                      Text(
                        f.value,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: f.alert ? colors.danger : null,
                        ),
                      ),
                    ],
                  ),
                ),
            ]),
            if (r.section == ReportSection.gantt) ...[
              const SizedBox(height: 10),
              if (r.gantts.isEmpty)
                const Text('Aucune tâche datée sur la période.')
              else
                for (final g in r.gantts)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.view_timeline_outlined),
                    title: Text(g.projectName),
                    subtitle: Text('${g.rows.length} tâche(s) datée(s)'),
                    trailing: OutlinedButton.icon(
                      onPressed: () => printFullGantt(
                        context,
                        rows: g.rows,
                        title: 'Diagramme de Gantt — ${g.projectName}',
                        subtitle: periodLabel,
                      ),
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: const Text('Gantt seul'),
                    ),
                  ),
            ],
            for (final t in r.tables) ...[
              const SizedBox(height: 12),
              if (t.title != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(t.title!,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              _TablePreview(table: t, maxRows: _previewRows),
            ],
            for (final note in r.notes)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('• $note',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}

/// Début d'un tableau, défilant horizontalement sur téléphone.
class _TablePreview extends StatelessWidget {
  const _TablePreview({required this.table, required this.maxRows});

  final ReportTable table;
  final int maxRows;

  @override
  Widget build(BuildContext context) {
    if (table.rows.isEmpty) {
      return Text(table.emptyText,
          style: Theme.of(context).textTheme.bodySmall);
    }
    final shown = table.rows.take(maxRows).toList();
    final hidden = table.rows.length - shown.length;
    final border = Theme.of(context).dividerColor;
    Widget cell(String text, ReportColumn column, {bool bold = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Text(
            text,
            textAlign: column.numeric ? TextAlign.right : TextAlign.left,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
            ),
          ),
        );
    final total = table.totalRow;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder(horizontalInside: BorderSide(color: border)),
            children: [
              TableRow(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                ),
                children: [
                  for (final c in table.columns) cell(c.label, c, bold: true),
                ],
              ),
              for (final row in shown)
                TableRow(children: [
                  for (var i = 0; i < table.columns.length; i++)
                    cell(row[i], table.columns[i]),
                ]),
              if (total != null && hidden == 0)
                TableRow(children: [
                  for (var i = 0; i < table.columns.length; i++)
                    cell(total[i], table.columns[i], bold: true),
                ]),
            ],
          ),
        ),
        if (hidden > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '… et $hidden autre(s) ligne(s), toutes présentes dans le '
              'rapport imprimé.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
