import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/module_colors.dart';
import '../../core/models/role_permissions.dart';
import '../../features/settings/presentation/providers/role_permissions_providers.dart';

/// Entrée du menu principal. Un module regroupé (Finances, Projets &
/// dépenses…) réunit plusieurs adresses : [routes] liste ses onglets dans
/// l'ordre, la première ouverte au rôle sert d'adresse d'entrée.
class AppNavItem {
  const AppNavItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.color,
    required this.routes,
    this.shortLabel,
    this.matches = const [],
  });

  final String id;
  final String label;

  /// Libellé court (barre de navigation du téléphone).
  final String? shortLabel;
  final IconData icon;
  final IconData selectedIcon;
  final Color color;

  /// Adresses des onglets, dans l'ordre d'affichage.
  final List<String> routes;

  /// Autres adresses qui mettent l'entrée en évidence (fiches, formulaires).
  final List<String> matches;

  /// L'adresse affichée appartient à cette entrée.
  bool owns(String location) {
    final path = Uri.tryParse(location)?.path ?? location;
    for (final route in [...routes, ...matches]) {
      if (path == route || path.startsWith('$route/')) {
        return true;
      }
    }
    return false;
  }
}

/// Pastille d'accès direct à une adresse précise (un onglet d'un module
/// regroupé) : barre du bas du téléphone et feuille « Plus ».
class AppShortcut {
  const AppShortcut({
    required this.route,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String route;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  Color get color => ModuleColors.forRoute(route);

  /// L'adresse affichée est celle de ce raccourci (ou une de ses fiches).
  bool owns(String location) {
    final path = Uri.tryParse(location)?.path ?? location;
    return path == route || path.startsWith('$route/');
  }
}

/// Groupe du menu : titre et entrées.
class AppNavSection {
  const AppNavSection(this.label, this.items);

  final String label;
  final List<AppNavItem> items;
}

/// Organisation de l'application, version 3.
class AppNavigation {
  AppNavigation._();

  static const dashboard = AppNavItem(
    id: 'dashboard',
    label: 'Tableau de bord',
    shortLabel: 'Accueil',
    icon: Icons.space_dashboard_outlined,
    selectedIcon: Icons.space_dashboard_rounded,
    color: ModuleColors.dashboard,
    routes: ['/dashboard'],
  );

  /// Projets, achats et paye : ce que coûte chaque chantier.
  static const projets = AppNavItem(
    id: 'projets',
    label: 'Projets & dépenses',
    shortLabel: 'Projets',
    icon: Icons.apartment_outlined,
    selectedIcon: Icons.apartment_rounded,
    color: ModuleColors.projetsDepenses,
    routes: ['/projects', '/achats', '/paye'],
  );

  /// Devis, facturation, encaissements et budget : ce que rapporte chaque
  /// chantier.
  static const finances = AppNavItem(
    id: 'finances',
    label: 'Finances',
    icon: Icons.account_balance_outlined,
    selectedIcon: Icons.account_balance_rounded,
    color: ModuleColors.finances,
    routes: [
      '/devis',
      '/factures',
      '/situations',
      '/encaissements',
      '/budget',
    ],
  );

  static const etudes = AppNavItem(
    id: 'etudes',
    label: 'Études & métré',
    shortLabel: 'Études',
    icon: Icons.architecture_outlined,
    selectedIcon: Icons.architecture_rounded,
    color: ModuleColors.etudes,
    routes: ['/metrage', '/quantitatif', '/technique'],
  );

  static const chantier = AppNavItem(
    id: 'chantier',
    label: 'Suivi de chantier',
    shortLabel: 'Chantier',
    icon: Icons.construction_outlined,
    selectedIcon: Icons.construction_rounded,
    color: ModuleColors.chantier,
    routes: ['/planning', '/journal', '/checklist'],
  );

  static const documents = AppNavItem(
    id: 'documents',
    label: 'Documents',
    icon: Icons.folder_outlined,
    selectedIcon: Icons.folder_rounded,
    color: ModuleColors.documents,
    routes: ['/documents'],
  );

  static const chat = AppNavItem(
    id: 'chat',
    label: 'Messagerie',
    shortLabel: 'Chat',
    icon: Icons.forum_outlined,
    selectedIcon: Icons.forum_rounded,
    color: ModuleColors.chat,
    routes: ['/chat'],
  );

  static const reports = AppNavItem(
    id: 'reports',
    label: 'Rapports',
    icon: Icons.insert_chart_outlined_rounded,
    selectedIcon: Icons.insert_chart_rounded,
    color: ModuleColors.reports,
    routes: ['/reports'],
  );

  static const settings = AppNavItem(
    id: 'settings',
    label: 'Paramètres',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
    color: ModuleColors.settings,
    routes: ['/settings'],
  );

  /// Une pastille par adresse, dans l'ordre du menu.
  static const shortcuts = <AppShortcut>[
    AppShortcut(
      route: '/dashboard',
      label: 'Accueil',
      icon: Icons.space_dashboard_outlined,
      selectedIcon: Icons.space_dashboard_rounded,
    ),
    AppShortcut(
      route: '/projects',
      label: 'Projets',
      icon: Icons.apartment_outlined,
      selectedIcon: Icons.apartment_rounded,
    ),
    AppShortcut(
      route: '/achats',
      label: 'Achats',
      icon: Icons.shopping_cart_outlined,
      selectedIcon: Icons.shopping_cart_rounded,
    ),
    AppShortcut(
      route: '/paye',
      label: 'Paye',
      icon: Icons.payments_outlined,
      selectedIcon: Icons.payments_rounded,
    ),
    AppShortcut(
      route: '/devis',
      label: 'Devis',
      icon: Icons.request_quote_outlined,
      selectedIcon: Icons.request_quote_rounded,
    ),
    AppShortcut(
      route: '/factures',
      label: 'Factures',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long_rounded,
    ),
    AppShortcut(
      route: '/situations',
      label: 'Situations',
      icon: Icons.stacked_line_chart_rounded,
      selectedIcon: Icons.stacked_line_chart_rounded,
    ),
    AppShortcut(
      route: '/encaissements',
      label: 'Encaissements',
      icon: Icons.point_of_sale_outlined,
      selectedIcon: Icons.point_of_sale_rounded,
    ),
    AppShortcut(
      route: '/budget',
      label: 'Budget',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_rounded,
    ),
    AppShortcut(
      route: '/metrage',
      label: 'Métré',
      icon: Icons.straighten_outlined,
      selectedIcon: Icons.straighten_rounded,
    ),
    AppShortcut(
      route: '/quantitatif',
      label: 'Quantitatif',
      icon: Icons.calculate_outlined,
      selectedIcon: Icons.calculate_rounded,
    ),
    AppShortcut(
      route: '/technique',
      label: 'Technique',
      icon: Icons.engineering_outlined,
      selectedIcon: Icons.engineering_rounded,
    ),
    AppShortcut(
      route: '/planning',
      label: 'Planning',
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month_rounded,
    ),
    AppShortcut(
      route: '/journal',
      label: 'Journal',
      icon: Icons.menu_book_outlined,
      selectedIcon: Icons.menu_book_rounded,
    ),
    AppShortcut(
      route: '/checklist',
      label: 'Check-list',
      icon: Icons.checklist_rtl_outlined,
      selectedIcon: Icons.checklist_rtl_rounded,
    ),
    AppShortcut(
      route: '/documents',
      label: 'Documents',
      icon: Icons.folder_outlined,
      selectedIcon: Icons.folder_rounded,
    ),
    AppShortcut(
      route: '/chat',
      label: 'Messagerie',
      icon: Icons.forum_outlined,
      selectedIcon: Icons.forum_rounded,
    ),
    AppShortcut(
      route: '/reports',
      label: 'Rapports',
      icon: Icons.insert_chart_outlined_rounded,
      selectedIcon: Icons.insert_chart_rounded,
    ),
  ];

  /// Barre du bas du téléphone : ces raccourcis en priorité, puis « Plus »
  /// qui donne accès à tout le reste.
  static const phoneBarRoutes = ['/checklist', '/chat', '/achats'];

  /// Pastille d'une adresse (null si l'adresse n'a pas de pastille).
  static AppShortcut? shortcutFor(String route) {
    for (final shortcut in shortcuts) {
      if (shortcut.route == route) {
        return shortcut;
      }
    }
    return null;
  }

  static const sections = <AppNavSection>[
    AppNavSection('', [dashboard]),
    AppNavSection('Gestion', [projets, finances]),
    AppNavSection('Production', [etudes, chantier, documents]),
    AppNavSection('Communication', [chat, reports]),
  ];

  /// Toutes les entrées, paramètres compris (paramètres en dernier).
  static const all = <AppNavItem>[
    dashboard,
    projets,
    finances,
    etudes,
    chantier,
    documents,
    chat,
    reports,
    settings,
  ];

  /// Entrée correspondant à l'adresse affichée (tableau de bord à défaut).
  static AppNavItem itemFor(String location) {
    for (final item in all) {
      if (item.owns(location)) {
        return item;
      }
    }
    return dashboard;
  }
}

/// Adresses d'une entrée ouvertes au rôle de l'utilisateur.
List<String> visibleRoutes(WidgetRef ref, AppNavItem item) => [
      for (final route in item.routes)
        if (routeVisible(ref, route)) route,
    ];

bool routeVisible(WidgetRef ref, String route) {
  final module = moduleKeyForLocation(route);
  return module == null ||
      ref.watch(moduleLevelProvider(module)) != PermissionLevel.none;
}

/// Adresse d'entrée d'un élément du menu pour ce rôle (null : fermé).
String? entryRoute(WidgetRef ref, AppNavItem item) {
  final routes = visibleRoutes(ref, item);
  return routes.isEmpty ? null : routes.first;
}
