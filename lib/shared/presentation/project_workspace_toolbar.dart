import 'package:mdi_build/shared/presentation/module_access.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/module_refresh_provider.dart';
import '../../features/projects/presentation/providers/projects_providers.dart';
import '../../features/projects/presentation/providers/selected_project_provider.dart';
import 'premium_ui.dart';
import 'signature_icon.dart';
import '../../features/projects/presentation/providers/project_scope_provider.dart';

/// Allows standalone pages to retain their selector without duplicating it
/// when they are displayed inside the application workspace.
class ProjectWorkspaceScope extends InheritedWidget {
  const ProjectWorkspaceScope({super.key, required super.child});

  static bool contains(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ProjectWorkspaceScope>() !=
      null;

  @override
  bool updateShouldNotify(ProjectWorkspaceScope oldWidget) => false;
}

/// The same project context and data refresh action in every module.
class ProjectWorkspaceToolbar extends ConsumerWidget {
  const ProjectWorkspaceToolbar({
    super.key,
    this.dense = false,
    this.badges = const {},
  });

  final bool dense;

  /// Pastilles rouges (non-lus du chat…) par projet ; la clé
  /// [allProjectsKey] porte celle de « Tous les projets ».
  final Map<String, int> badges;

  /// Valeur du choix « Tous les projets ».
  static const allProjectsKey = '__all__';
  static const _allProjects = allProjectsKey;

  static Widget _withBadge(Widget label, int count) => count <= 0
      ? label
      : Row(children: [
          Flexible(child: label),
          const SizedBox(width: 6),
          UnreadBubble(count: count),
        ]);

  static const _destinations = [
    ('/dashboard', 'Tableau de bord', Icons.dashboard_outlined),
    ('/planning', 'Planning', Icons.calendar_month_outlined),
    ('/checklist', 'Check-list', Icons.checklist_rtl_outlined),
    ('/metrage', 'Métré', Icons.straighten_outlined),
    ('/quantitatif', 'Quantitatif', Icons.calculate_outlined),
    ('/devis', 'Devis', Icons.request_quote_outlined),
    ('/factures', 'Factures', Icons.receipt_long_outlined),
    ('/technique', 'Technique', Icons.engineering_outlined),
    ('/achats', 'Achats', Icons.shopping_cart_outlined),
    ('/documents', 'Documents', Icons.folder_outlined),
    ('/reports', 'Rapports', Icons.description_outlined),
    ('/chat', 'Chat du chantier', Icons.chat_bubble_outline),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider);
    final project = ref.watch(selectedProjectProvider).value;
    final theme = Theme.of(context);
    final options = projects.value ?? const [];
    final scopeAll = ref.watch(projectScopeAllProvider);
    final selectedId = scopeAll
        ? _allProjects
        : options.any((p) => p.id == project?.id)
            ? project?.id
            : null;
    final refreshing = projects.isRefreshing;
    final refreshIcon = refreshing
        ? const SizedBox(
            width: 19,
            height: 19,
            child: CircularProgressIndicator(strokeWidth: 2))
        : const Icon(Icons.refresh);

    return Material(
      color: theme.colorScheme.surface,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: dense ? 2 : 8),
        child: LayoutBuilder(builder: (context, constraints) {
          final compact = dense || constraints.maxWidth < 600;
          final compactButtonStyle = dense
              ? IconButton.styleFrom(
                  minimumSize: const Size(40, 40),
                  maximumSize: const Size(40, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.all(8),
                )
              : null;
          final picker = SizedBox(
            width: compact ? constraints.maxWidth - 148 : 300,
            child: DropdownButtonFormField<String>(
              key: ValueKey(selectedId),
              initialValue: selectedId,
              isExpanded: true,
              isDense: true,
              style: dense ? theme.textTheme.bodySmall : null,
              decoration: InputDecoration(
                labelText: 'Sélection du projet',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                isDense: true,
                constraints:
                    dense ? const BoxConstraints.tightFor(height: 40) : null,
                contentPadding: EdgeInsets.symmetric(
                    horizontal: 12, vertical: dense ? 0 : 8),
              ),
              icon: const Icon(Icons.expand_more),
              hint: Text(projects.isLoading
                  ? 'Chargement des chantiers…'
                  : projects.hasError
                      ? 'Chantiers indisponibles'
                      : 'Choisir un chantier'),
              items: [
                if (options.isNotEmpty)
                  DropdownMenuItem(
                    value: _allProjects,
                    child: _withBadge(
                      const Text('Tous les projets',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w800)),
                      badges[_allProjects] ?? 0,
                    ),
                  ),
                for (final option in options)
                  DropdownMenuItem(
                    value: option.id,
                    child: _withBadge(
                      Text(option.name, overflow: TextOverflow.ellipsis),
                      badges[option.id] ?? 0,
                    ),
                  ),
              ],
              onChanged: options.isEmpty
                  ? null
                  : (id) async {
                      if (id == null) return;
                      final scope = ref.read(projectScopeAllProvider.notifier);
                      if (id == _allProjects) {
                        scope.set(true);
                        return;
                      }
                      scope.set(false);
                      if (id == project?.id) return;
                      try {
                        await ref
                            .read(selectedProjectIdProvider.notifier)
                            .setProjectId(id);
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Impossible de changer de chantier. Réessayez.')),
                          );
                        }
                      }
                    },
            ),
          );
          final menu = PopupMenuButton<String>(
            tooltip: 'Ouvrir un module pour ce chantier',
            enabled: project != null,
            icon: const Icon(Icons.open_in_new),
            style: compactButtonStyle,
            onSelected: context.go,
            itemBuilder: (_) => [
              for (final destination in _destinations)
                PopupMenuItem(
                  value: destination.$1,
                  child: Row(children: [
                    SignatureIcon(destination.$3, size: 26),
                    const SizedBox(width: 10),
                    Flexible(
                        child: Text(destination.$2,
                            overflow: TextOverflow.ellipsis)),
                  ]),
                ),
            ],
          );
          final addProject = ModuleEditGate(
            module: 'projects',
            child: IconButton(
              tooltip: 'Nouveau projet',
              style: compactButtonStyle,
              onPressed: () => context.push('/projects/new'),
              icon: const Icon(Icons.add_business_outlined),
            ),
          );
          return Row(children: [
            picker,
            if (!compact) const Spacer(),
            addProject,
            menu,
            Tooltip(
              message: 'Actualiser les données du module',
              child: compact
                  ? IconButton(
                      style: compactButtonStyle,
                      onPressed: refreshing
                          ? null
                          : () => ref
                              .read(moduleRefreshRevisionProvider.notifier)
                              .refresh(),
                      icon: refreshIcon,
                    )
                  : TextButton.icon(
                      onPressed: refreshing
                          ? null
                          : () => ref
                              .read(moduleRefreshRevisionProvider.notifier)
                              .refresh(),
                      icon: refreshIcon,
                      label: const Text('Actualiser'),
                    ),
            ),
          ]);
        }),
      ),
    );
  }
}
