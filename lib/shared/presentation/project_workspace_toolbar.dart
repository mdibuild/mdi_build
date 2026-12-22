import 'package:mdi_build/shared/presentation/module_access.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_palette_colors.dart';
import '../../app/theme/module_colors.dart';
import '../../core/providers/module_refresh_provider.dart';
import '../../features/projects/presentation/providers/projects_providers.dart';
import '../../features/projects/presentation/providers/selected_project_provider.dart';
import 'premium_ui.dart';
import 'project_create_action.dart';
import 'select_with_create.dart';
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
    ('/dashboard', 'Tableau de bord', Icons.space_dashboard_outlined),
    ('/projects', 'Projets', Icons.apartment_outlined),
    ('/achats', 'Achats', Icons.shopping_cart_outlined),
    ('/devis', 'Devis', Icons.request_quote_outlined),
    ('/factures', 'Factures', Icons.receipt_long_outlined),
    ('/encaissements', 'Encaissements', Icons.point_of_sale_outlined),
    ('/budget', 'Budget', Icons.account_balance_wallet_outlined),
    ('/metrage', 'Métré', Icons.straighten_outlined),
    ('/quantitatif', 'Quantitatif', Icons.calculate_outlined),
    ('/planning', 'Planning', Icons.calendar_month_outlined),
    ('/journal', 'Journal', Icons.menu_book_outlined),
    ('/checklist', 'Check-list', Icons.checklist_rtl_outlined),
    ('/documents', 'Documents', Icons.folder_outlined),
    ('/reports', 'Rapports', Icons.insert_chart_outlined_rounded),
    ('/chat', 'Chat du chantier', Icons.forum_outlined),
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
            width: 17,
            height: 17,
            child: CircularProgressIndicator(strokeWidth: 2))
        : const Icon(Icons.refresh_rounded, size: 19);

    final colors = context.palette;
    return Material(
      color: colors.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.border)),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal: dense ? 12 : 16, vertical: dense ? 2 : 10),
          child: LayoutBuilder(builder: (context, constraints) {
            final compact = dense || constraints.maxWidth < 600;
            final squareStyle = IconButton.styleFrom(
              minimumSize: Size.square(dense ? 36 : 42),
              maximumSize: Size.square(dense ? 36 : 42),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.zero,
              side: BorderSide(color: colors.border),
              backgroundColor: colors.surface,
              foregroundColor: colors.text,
            );
            final pickerField = SelectWithCreate<String>(
              value: selectedId,
              createLabel: 'Nouveau projet…',
              onCreate: newProjectAction(context, ref),
              isDense: true,
              style: (dense
                      ? theme.textTheme.bodySmall
                      : theme.textTheme.bodyMedium)
                  ?.copyWith(fontWeight: FontWeight.w600, color: colors.title),
              borderRadius: BorderRadius.circular(12),
              dropdownColor: colors.surface,
              decoration: InputDecoration(
                labelText: 'Sélection du projet',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                isDense: true,
                prefixIcon: dense
                    ? null
                    : Icon(Icons.apartment_rounded,
                        size: 19, color: colors.petrol),
                prefixIconConstraints:
                    const BoxConstraints(minWidth: 40, minHeight: 36),
                constraints:
                    dense ? const BoxConstraints.tightFor(height: 40) : null,
                contentPadding: EdgeInsets.symmetric(
                    horizontal: 12, vertical: dense ? 0 : 11),
              ),
              icon: const Icon(Icons.unfold_more_rounded, size: 20),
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
                          style: TextStyle(fontWeight: FontWeight.w700)),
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
            );
            final picker = compact
                ? Expanded(child: pickerField)
                : SizedBox(width: 360, child: pickerField);
            final menu = PopupMenuButton<String>(
              tooltip: 'Ouvrir un module pour ce chantier',
              enabled: project != null,
              icon: const Icon(Icons.open_in_new_rounded, size: 19),
              style: squareStyle,
              position: PopupMenuPosition.under,
              onSelected: context.go,
              itemBuilder: (_) => [
                for (final destination in _destinations)
                  PopupMenuItem(
                    value: destination.$1,
                    height: 44,
                    child: Row(children: [
                      SignatureIcon(destination.$3,
                          size: 28,
                          color: ModuleColors.forRoute(destination.$1)),
                      const SizedBox(width: 12),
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
                style: squareStyle,
                onPressed: () => context.push('/projects/new'),
                icon: const Icon(Icons.add_business_outlined, size: 19),
              ),
            );
            void refresh() =>
                ref.read(moduleRefreshRevisionProvider.notifier).refresh();
            const gap = SizedBox(width: 8);
            return Row(children: [
              picker,
              if (!compact) const Spacer() else gap,
              addProject,
              gap,
              menu,
              gap,
              Tooltip(
                message: 'Actualiser les données du module',
                child: compact
                    ? IconButton(
                        style: squareStyle,
                        onPressed: refreshing ? null : refresh,
                        icon: refreshIcon,
                      )
                    : OutlinedButton.icon(
                        onPressed: refreshing ? null : refresh,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 42),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        icon: refreshIcon,
                        label: const Text('Actualiser'),
                      ),
              ),
            ]);
          }),
        ),
      ),
    );
  }
}
