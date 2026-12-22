import 'package:mdi_build/shared/presentation/module_access.dart';
import 'package:flutter/material.dart';
import 'package:mdi_build/shared/presentation/project_module_scaffold.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_palette_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/module_colors.dart';
import '../../../shared/presentation/signature_icon.dart';
import '../../../core/enums/record_status.dart';
import '../../../core/models/project.dart';
import '../../../core/providers/module_refresh_provider.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/formatting.dart';
import '../../../shared/presentation/module_filters.dart';
import '../../../shared/presentation/premium_ui.dart';
import 'providers/current_profile_provider.dart';
import 'providers/projects_providers.dart';
import 'providers/selected_project_provider.dart';
import '../../../shared/presentation/party_pickers.dart';

final companyProjectsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(moduleRefreshRevisionProvider);
  final profile = await ref.watch(currentProfileProvider.future);
  if (profile == null) {
    return const <Map<String, dynamic>>[];
  }

  final client = SupabaseService.client;

  Future<List<Map<String, dynamic>>> loadWithUpdatedAt() async {
    final rows = await client
        .from('projects')
        .select()
        .eq('company_id', profile.companyId)
        .order('updated_at', ascending: false);

    return (rows as List<dynamic>)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadWithCreatedAt() async {
    final rows = await client
        .from('projects')
        .select()
        .eq('company_id', profile.companyId)
        .order('created_at', ascending: false);

    return (rows as List<dynamic>)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadWithoutOrder() async {
    final rows = await client
        .from('projects')
        .select()
        .eq('company_id', profile.companyId);

    return (rows as List<dynamic>)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  try {
    return await loadWithUpdatedAt();
  } catch (_) {
    try {
      return await loadWithCreatedAt();
    } catch (_) {
      return loadWithoutOrder();
    }
  }
});

class ProjectsPage extends ConsumerStatefulWidget {
  const ProjectsPage({super.key});

  @override
  ConsumerState<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends ConsumerState<ProjectsPage> {
  String _searchQuery = '';
  String _filter = 'all';
  bool _currentOnly = false;
  String? _selectingProjectId;

  List<Map<String, dynamic>> _filterProjects(List<Map<String, dynamic>> rows) {
    final query = _searchQuery.trim().toLowerCase();
    final currentId = ref.read(selectedProjectProvider).asData?.value?.id;

    return rows.where((row) {
      final status = (row['status'] ?? '').toString().toLowerCase();
      final name = (row['name'] ?? row['title'] ?? 'Projet').toString();
      final client =
          (row['client_name'] ?? row['client'] ?? '').toString().toLowerCase();
      final location =
          (row['location'] ?? row['address'] ?? row['site_name'] ?? '')
              .toString()
              .toLowerCase();

      final filterOk = _filter == 'all' || status == _filter;

      final textOk = query.isEmpty ||
          name.toLowerCase().contains(query) ||
          client.contains(query) ||
          location.contains(query) ||
          status.contains(query);

      return filterOk && textOk && (!_currentOnly || row['id'] == currentId);
    }).toList();
  }

  Future<void> _selectProject(Map<String, dynamic> row, {String? route}) async {
    final projectId = row['id'] as String;
    setState(() => _selectingProjectId = projectId);
    try {
      await ref
          .read(selectedProjectIdProvider.notifier)
          .setProjectId(projectId);
      await ref.read(selectedProjectProvider.future);
      if (!mounted) return;
      if (route != null) {
        context.go(route);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content:
                  Text('${_projectLabel(row)} sélectionné pour le travail.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sélection impossible : $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _selectingProjectId = null);
    }
  }

  double _progressOf(Map<String, dynamic> row) {
    final raw = row['completion_percentage'] ??
        row['progress'] ??
        row['completion'] ??
        0;
    final value = raw is num ? raw.toDouble() : double.tryParse('$raw') ?? 0;

    if (value > 1) {
      return (value / 100).clamp(0, 1);
    }

    return value.clamp(0, 1);
  }

  String _projectLabel(Map<String, dynamic> row) {
    return (row['name'] ?? row['title'] ?? 'Projet').toString();
  }

  String _clientLabel(Map<String, dynamic> row) {
    return (row['client_name'] ?? row['client'] ?? 'Client non renseigné')
        .toString();
  }

  String _locationLabel(Map<String, dynamic> row) {
    return (row['location'] ?? row['address'] ?? row['site_name'] ?? '-')
        .toString();
  }

  String _dateLabel(dynamic value) {
    if (value == null) {
      return '-';
    }
    final parsed = DateTime.tryParse(value.toString());
    if (parsed != null) {
      return formatDay(parsed);
    }

    final text = value.toString();
    if (text.length >= 10) {
      return text.substring(0, 10);
    }
    return text;
  }

  Color _statusBg(String value) {
    final colors = context.palette;
    final lower = value.toLowerCase();
    if (lower.contains('archive')) {
      return colors.surfaceAlt;
    }
    if (lower.contains('term') || lower.contains('livr')) {
      return const Color(0xFFEAF7EE);
    }
    return colors.yellowSoft;
  }

  Future<void> _deleteProject(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> row,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer le projet'),
        content: Text(
          'Supprimer "${_projectLabel(row)}" ? Cette action est définitive.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            style: PremiumButtonStyles.destructive(context),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await ref
          .read(projectsRepositoryProvider)
          .deleteProject(row['id'] as String);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Suppression impossible : $error')),
        );
      }
      return;
    }
    ref.invalidate(companyProjectsProvider);
    ref.invalidate(projectsProvider);

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Projet supprimé.')),
    );
  }

  Future<void> _changeProjectStatus(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> row,
    RecordStatus newStatus,
  ) async {
    final project = Project.fromMap(row);
    if (newStatus == project.status) {
      return;
    }

    await ref
        .read(projectsRepositoryProvider)
        .updateProject(project.copyWith(status: newStatus));
    ref.invalidate(companyProjectsProvider);
    ref.invalidate(projectsProvider);

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${project.name} : ${newStatus.label}')),
    );
  }

  Color _statusFg(String value) {
    final colors = context.palette;
    final lower = value.toLowerCase();
    if (lower.contains('archive')) {
      return colors.textSoft;
    }
    if (lower.contains('term') || lower.contains('livr')) {
      return colors.success;
    }
    return colors.petrol;
  }

  /// Fiche d'un chantier : identité, avancement, budget et accès directs.
  Widget _projectCard(
      BuildContext context, Map<String, dynamic> row, String? currentId) {
    final colors = context.palette;
    final theme = Theme.of(context);
    final status =
        RecordStatus.fromDb((row['status'] ?? 'en_cours').toString());
    final progress = _progressOf(row);
    final startDate = _dateLabel(row['start_date']);
    final endDate = _dateLabel(row['end_date']);
    final isCurrent = currentId == row['id'];
    final selecting = _selectingProjectId != null;
    final budgetRaw = row['budget_initial'];
    final budget =
        budgetRaw is num ? budgetRaw.toDouble() : double.tryParse('$budgetRaw');
    final location = _locationLabel(row);

    void open(String route) {
      if (!selecting) _selectProject(row, route: route);
    }

    final compactButton = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 38)),
      padding:
          const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
      textStyle: WidgetStatePropertyAll(theme.textTheme.labelLarge
          ?.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600)),
    );

    Widget meta(IconData icon, String label, String value) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: colors.textSoft),
            const SizedBox(width: 6),
            Text('$label ', style: theme.textTheme.bodySmall),
            Flexible(
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.title, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(
          color: isCurrent ? colors.petrol : colors.border,
          width: isCurrent ? 1.6 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SignatureIcon(Icons.apartment_rounded,
                    size: 42, color: ModuleColors.projects),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _projectLabel(row),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700, color: colors.title),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          _clientLabel(row),
                          if (location != '-' && location.isNotEmpty) location,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<RecordStatus>(
                  tooltip: 'Changer le statut',
                  onSelected: (value) =>
                      _changeProjectStatus(context, ref, row, value),
                  itemBuilder: (context) => [
                    for (final value in RecordStatus.values)
                      PopupMenuItem(value: value, child: Text(value.label)),
                  ],
                  child: PremiumStatusBadge(
                    label: status.label,
                    backgroundColor: _statusBg(status.dbValue),
                    foregroundColor: _statusFg(status.dbValue),
                    icon: Icons.expand_more,
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Plus d’actions',
                  icon: const Icon(Icons.more_vert_rounded, size: 20),
                  onSelected: (value) {
                    switch (value) {
                      case 'edit':
                        context.push('/projects/new',
                            extra: Project.fromMap(row));
                      case 'select':
                        if (!selecting) _selectProject(row);
                      case 'delete':
                        _deleteProject(context, ref, row);
                      default:
                        open(value);
                    }
                  },
                  itemBuilder: (context) => [
                    if (!isCurrent)
                      const PopupMenuItem(
                          value: 'select',
                          child: Text('Choisir pour travailler')),
                    const PopupMenuItem(value: 'edit', child: Text('Modifier')),
                    const PopupMenuDivider(),
                    for (final entry in const [
                      ('/documents', 'Documents'),
                      ('/reports', 'Rapports'),
                      ('/metrage', 'Métré'),
                      ('/quantitatif', 'Quantitatif'),
                      ('/budget', 'Budget & rentabilité'),
                    ])
                      PopupMenuItem(value: entry.$1, child: Text(entry.$2)),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Supprimer',
                          style: TextStyle(color: colors.danger)),
                    ),
                  ],
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isCurrent) ...[
                    const SizedBox(height: 10),
                    PremiumStatusBadge(
                      label: 'Projet courant',
                      icon: Icons.check_circle_rounded,
                      backgroundColor: colors.petrolSoft,
                      foregroundColor: colors.petrol,
                    ),
                  ],
                  if (row['client_id'] != null) ...[
                    const SizedBox(height: 8),
                    PartyContactChips.client(row['client_id'].toString()),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Avancement',
                            style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.text)),
                      ),
                      Text(
                        '${(progress * 100).round()} %',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: progress >= 0.8
                              ? colors.readable(colors.success)
                              : colors.petrol,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 7,
                      backgroundColor: colors.surfaceAlt,
                      color: progress >= 0.8 ? colors.success : colors.petrol,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 18,
                    runSpacing: 6,
                    children: [
                      meta(
                          Icons.account_balance_wallet_outlined,
                          'Budget',
                          budget == null || budget <= 0
                              ? '—'
                              : formatAmount(budget)),
                      meta(
                          Icons.date_range_outlined,
                          'Période',
                          startDate == '-' && endDate == '-'
                              ? 'non planifiée'
                              : '$startDate → $endDate'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Divider(height: 1, color: colors.border),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        style: compactButton,
                        onPressed: selecting ? null : () => open('/dashboard'),
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Ouvrir le chantier'),
                      ),
                      for (final entry in const [
                        (
                          '/planning',
                          'Planning',
                          Icons.calendar_month_outlined
                        ),
                        ('/devis', 'Devis', Icons.request_quote_outlined),
                        ('/achats', 'Achats', Icons.shopping_cart_outlined),
                      ])
                        OutlinedButton.icon(
                          style: compactButton,
                          onPressed: selecting ? null : () => open(entry.$1),
                          icon: Icon(entry.$3, size: 18),
                          label: Text(entry.$2),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentProjectAsync = ref.watch(selectedProjectProvider);
    final projectsAsync = ref.watch(companyProjectsProvider);

    return ProjectModuleScaffold(
      appBar: AppBar(
        title: const Text('Projets'),
      ),
      body: currentProjectAsync.when(
        data: (currentProject) {
          return projectsAsync.when(
            data: (rows) {
              final filtered = _filterProjects(rows);

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  PremiumHeroHeader(
                    title: 'Portefeuille chantiers',
                    subtitle: currentProject == null
                        ? 'Vue globale de l’entreprise'
                        : 'Projet courant : ${currentProject.name}',
                    trailing: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ModuleEditGate(
                          module: 'projects',
                          child: FilledButton.icon(
                            onPressed: () => context.push('/projects/new'),
                            icon: const Icon(Icons.add),
                            label: const Text('Nouveau projet'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ModuleFilterBar(
                    searchQuery: _searchQuery,
                    onSearchChanged: (value) =>
                        setState(() => _searchQuery = value),
                    searchHint: 'Nom, client, lieu, statut',
                    resultLabel:
                        '${filtered.length} projet(s) sur ${rows.length}',
                    onReset: () => setState(() {
                      _searchQuery = '';
                      _filter = 'all';
                      _currentOnly = false;
                    }),
                    filters: [
                      ModuleFilterDropdown<String>(
                        value: _filter,
                        label: 'Statut',
                        items: [
                          const DropdownMenuItem(
                              value: 'all', child: Text('Tous les statuts')),
                          for (final status in RecordStatus.values)
                            DropdownMenuItem(
                                value: status.dbValue,
                                child: Text(status.label)),
                        ],
                        onChanged: (value) =>
                            setState(() => _filter = value ?? 'all'),
                      ),
                      FilterChip(
                        selected: _currentOnly,
                        label: const Text('Projet courant'),
                        onSelected: (value) =>
                            setState(() => _currentOnly = value),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (filtered.isEmpty)
                    const PremiumSurfaceCard(
                      child: PremiumEmptyState(
                        icon: Icons.apartment_outlined,
                        title: 'Aucun projet pour ce filtre.',
                        message: 'Modifiez la recherche ou le statut.',
                      ),
                    )
                  else
                    LayoutBuilder(builder: (context, constraints) {
                      const gap = 14.0;
                      final columns = constraints.maxWidth >= 1500
                          ? 3
                          : constraints.maxWidth >= 900
                              ? 2
                              : 1;
                      final width =
                          (constraints.maxWidth - gap * (columns - 1)) /
                              columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final row in filtered)
                            SizedBox(
                              key: ValueKey(row['id']),
                              width: width,
                              child: _projectCard(
                                  context, row, currentProject?.id),
                            ),
                        ],
                      );
                    }),
                  const SizedBox(height: 24),
                ],
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('Erreur projets : $error')),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Erreur projet courant : $error')),
      ),
    );
  }
}
