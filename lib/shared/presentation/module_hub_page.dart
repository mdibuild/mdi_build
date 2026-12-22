import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/role_permissions.dart';
import '../../features/settings/presentation/providers/role_permissions_providers.dart';
import 'premium_ui.dart';
import 'project_module_scaffold.dart';

/// Onglet d'un module regroupé.
class ModuleHubTab<T extends Enum> {
  const ModuleHubTab({
    required this.id,
    required this.module,
    required this.icon,
    required this.label,
    required this.builder,
    this.badge,
  });

  final T id;

  /// Clé du module (droits par rôle) : onglet masqué si le rôle n'y a pas
  /// accès.
  final String module;
  final IconData icon;
  final String label;
  final Widget Function() builder;

  /// Pastille facultative (tâches à faire…).
  final int Function(WidgetRef ref)? badge;
}

/// Module regroupé : un titre, une rangée d'onglets (un par module réuni),
/// la barre du chantier commune. Chaque onglet affiche le module complet
/// (ses propres onglets passent dans une barre secondaire).
class ModuleHubPage<T extends Enum> extends ConsumerWidget {
  const ModuleHubPage({
    super.key,
    required this.title,
    required this.tabs,
    required this.initialTab,
  });

  final String title;
  final List<ModuleHubTab<T>> tabs;
  final T initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = [
      for (final tab in tabs)
        if (ref.watch(moduleLevelProvider(tab.module)) != PermissionLevel.none)
          tab,
    ];
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }
    final initial = visible.indexWhere((tab) => tab.id == initialTab);

    return DefaultTabController(
      // Nouvelle adresse (menu, tableau de bord…) : on rouvre sur l'onglet.
      key: ValueKey('${initialTab.name}:${visible.length}'),
      length: visible.length,
      initialIndex: initial < 0 ? 0 : initial,
      child: ProjectModuleScaffold(
        appBar: AppBar(
          title: Text(title),
          bottom: visible.length < 2
              ? null
              : TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  tabs: [
                    for (final tab in visible)
                      Tab(
                        height: 46,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(tab.icon, size: 18),
                          const SizedBox(width: 8),
                          Text(tab.label),
                          if (tab.badge != null) ...[
                            const SizedBox(width: 6),
                            UnreadBubble(count: tab.badge!(ref)),
                          ],
                        ]),
                      ),
                  ],
                ),
        ),
        body: EmbeddedModuleScope(
          child: TabBarView(children: [
            for (final tab in visible) tab.builder(),
          ]),
        ),
      ),
    );
  }
}
