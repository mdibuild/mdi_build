import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_palette_colors.dart';
import 'project_workspace_toolbar.dart';
import '../../core/providers/navigation_history.dart';

/// Marks a module displayed as a tab of another module (e.g. Métré inside
/// « Études & métré »): the host already provides the title, the tabs
/// and the project toolbar.
class EmbeddedModuleScope extends InheritedWidget {
  const EmbeddedModuleScope({super.key, required super.child});

  static bool contains(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EmbeddedModuleScope>() != null;

  @override
  bool updateShouldNotify(EmbeddedModuleScope oldWidget) => false;
}

/// Bouton « Actualiser » propre à un module : la barre du chantier en
/// propose déjà un pour toutes les données, on ne le répète pas.
bool _isRefreshAction(Widget action) =>
    action is IconButton && action.tooltip == 'Actualiser';

/// Keeps project selection inside every module, below its title and tabs.
/// It remains available while the module is loading or displaying an error.
class ProjectModuleScaffold extends ConsumerWidget {
  const ProjectModuleScaffold({
    super.key,
    this.appBar,
    this.body,
    this.backgroundColor,
    this.floatingActionButton,
    this.projectBadges = const {},
  });

  final PreferredSizeWidget? appBar;
  final Widget? body;
  final Color? backgroundColor;
  final Widget? floatingActionButton;

  /// Pastilles du sélecteur de projet (voir [ProjectWorkspaceToolbar.badges]).
  final Map<String, int> projectBadges;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (EmbeddedModuleScope.contains(context)) {
      // Onglet d'un module regroupé : le titre et le chantier sont affichés
      // par le module hôte ; on garde ses propres onglets (En cours /
      // Archivés…) et ses actions utiles dans une barre secondaire.
      final bar = appBar is AppBar ? appBar as AppBar : null;
      final tabs = bar?.bottom;
      final actions = [
        for (final action in bar?.actions ?? const <Widget>[])
          if (!_isRefreshAction(action)) action,
      ];
      return Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: floatingActionButton,
        body: Column(
          children: [
            if (tabs != null || actions.isNotEmpty)
              _EmbeddedSubBar(tabs: tabs, actions: actions),
            Expanded(child: body ?? const SizedBox.shrink()),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: _withBackButton(context, ref, appBar),
      backgroundColor: backgroundColor,
      floatingActionButton: floatingActionButton,
      body: ProjectWorkspaceScope(
        child: LayoutBuilder(builder: (context, constraints) {
          return Column(children: [
            ProjectWorkspaceToolbar(
              dense: constraints.maxHeight < 220,
              badges: projectBadges,
            ),
            Expanded(child: body ?? const SizedBox.shrink()),
          ]);
        }),
      ),
    );
  }

  /// Ajoute le bouton « Retour » aux modules ouverts depuis le menu (ils
  /// n'ont pas de pile de navigation, donc pas de retour automatique) et
  /// retire le bouton « Actualiser » répété par la barre du chantier.
  static PreferredSizeWidget? _withBackButton(
      BuildContext context, WidgetRef ref, PreferredSizeWidget? bar) {
    if (bar is! AppBar) {
      return bar;
    }
    final actions = bar.actions == null
        ? null
        : [
            for (final action in bar.actions!)
              if (!_isRefreshAction(action)) action,
          ];
    if (bar.leading != null ||
        (Navigator.maybeOf(context)?.canPop() ?? false)) {
      // Écran poussé : retour automatique de l'AppBar.
      return _copy(bar,
          leading: bar.leading, actions: actions, implyLeading: true);
    }
    final history = ref.watch(navigationHistoryProvider);
    final atHome = history.length < 2 &&
        (history.isEmpty || history.last.startsWith('/dashboard'));
    return _copy(
      bar,
      leading: atHome ? null : const ModuleBackButton(),
      actions: actions,
    );
  }

  static AppBar _copy(AppBar bar,
          {required Widget? leading,
          required List<Widget>? actions,
          bool implyLeading = false}) =>
      AppBar(
        key: bar.key,
        leading: leading,
        automaticallyImplyLeading: implyLeading || leading != null,
        title: bar.title,
        actions: actions,
        bottom: _startAlignedTabs(bar.bottom),
        centerTitle: bar.centerTitle,
        backgroundColor: bar.backgroundColor,
        foregroundColor: bar.foregroundColor,
        elevation: bar.elevation,
        flexibleSpace: bar.flexibleSpace,
        toolbarHeight: bar.toolbarHeight,
        titleSpacing: leading == null && !implyLeading ? 20 : bar.titleSpacing,
      );

  /// Onglets alignés à gauche, sous le titre (comme les modules regroupés),
  /// au lieu d'être étirés sur toute la largeur de l'écran.
  static PreferredSizeWidget? _startAlignedTabs(PreferredSizeWidget? bottom) {
    if (bottom is! TabBar ||
        (bottom.isScrollable && bottom.tabAlignment != null)) {
      return bottom;
    }
    return TabBar(
      key: bottom.key,
      controller: bottom.controller,
      tabs: bottom.tabs,
      onTap: bottom.onTap,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      labelColor: bottom.labelColor,
      unselectedLabelColor: bottom.unselectedLabelColor,
      indicatorColor: bottom.indicatorColor,
      indicator: bottom.indicator,
      labelStyle: bottom.labelStyle,
      unselectedLabelStyle: bottom.unselectedLabelStyle,
    );
  }
}

/// Barre secondaire d'un onglet de module regroupé : ses propres onglets
/// (style « pastilles ») et ses actions.
class _EmbeddedSubBar extends StatelessWidget {
  const _EmbeddedSubBar({required this.tabs, required this.actions});

  final PreferredSizeWidget? tabs;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final theme = Theme.of(context);
    final tabBar = tabs;
    return Material(
      color: colors.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.border)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          child: Row(
            children: [
              if (tabBar != null)
                Expanded(
                  child: Theme(
                    data: theme.copyWith(
                      tabBarTheme: theme.tabBarTheme.copyWith(
                        indicator: BoxDecoration(
                          color: colors.petrolSoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        indicatorSize: TabBarIndicatorSize.tab,
                        labelPadding:
                            const EdgeInsets.symmetric(horizontal: 14),
                        labelColor: colors.petrol,
                        unselectedLabelColor: colors.textSoft,
                        splashBorderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: SizedBox(
                      height: 38,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _compactTabs(tabBar),
                      ),
                    ),
                  ),
                )
              else
                const Spacer(),
              ...actions,
            ],
          ),
        ),
      ),
    );
  }

  /// Onglets sur une seule ligne, sans pictogramme au-dessus du texte.
  static Widget _compactTabs(PreferredSizeWidget bar) {
    if (bar is! TabBar) {
      return bar;
    }
    return TabBar(
      controller: bar.controller,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      dividerColor: Colors.transparent,
      onTap: bar.onTap,
      tabs: [
        for (final tab in bar.tabs)
          if (tab is Tab)
            Tab(
              key: tab.key,
              height: 36,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (tab.icon != null) ...[
                  IconTheme.merge(
                      data: const IconThemeData(size: 17), child: tab.icon!),
                  const SizedBox(width: 7),
                ],
                tab.child ?? Text(tab.text ?? ''),
              ]),
            )
          else
            tab,
      ],
    );
  }
}
