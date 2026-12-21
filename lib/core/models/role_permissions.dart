import '../enums/user_role.dart';

/// Ce qu'un rôle peut faire dans un module.
enum PermissionLevel {
  none('Aucun'),
  read('Voir'),
  edit('Modifier');

  const PermissionLevel(this.label);

  final String label;

  String get dbValue => name;

  static PermissionLevel fromDb(String? value) => switch (value) {
        'none' => PermissionLevel.none,
        'read' => PermissionLevel.read,
        _ => PermissionLevel.edit,
      };
}

/// Module dont l'accès se règle par rôle.
class AppModule {
  const AppModule({
    required this.key,
    required this.label,
    required this.routes,
    this.hasEdit = true,
    this.defaultLevel = PermissionLevel.edit,
  });

  final String key;
  final String label;

  /// Adresses du module dans l'application.
  final List<String> routes;

  /// Le module contient des données modifiables. Sinon (calculs, synthèse),
  /// seul le choix Aucun / Voir a un sens.
  final bool hasEdit;

  /// Droit des rôles tant que le directeur n'a rien réglé (données
  /// sensibles : fermé par défaut).
  final PermissionLevel defaultLevel;

  List<PermissionLevel> get levels => hasEdit
      ? PermissionLevel.values
      : const [PermissionLevel.none, PermissionLevel.read];
}

const appModules = <AppModule>[
  AppModule(
    key: 'dashboard',
    label: 'Tableau de bord',
    routes: ['/dashboard'],
    hasEdit: false,
  ),
  AppModule(key: 'projects', label: 'Projets', routes: ['/projects']),
  AppModule(key: 'checklist', label: 'Check-list', routes: ['/checklist']),
  AppModule(
    key: 'metrage',
    label: 'Métré & Quantitatif',
    routes: ['/metrage', '/quantitatif'],
  ),
  AppModule(
    key: 'devis',
    label: 'Devis & Factures',
    routes: ['/devis', '/factures', '/situations'],
  ),
  AppModule(
    key: 'technique',
    label: 'Technique',
    routes: ['/technique'],
    hasEdit: false,
  ),
  AppModule(key: 'planning', label: 'Planning', routes: ['/planning']),
  AppModule(key: 'journal', label: 'Journal de chantier', routes: ['/journal']),
  AppModule(key: 'achats', label: 'Achats', routes: ['/achats']),
  AppModule(key: 'documents', label: 'Documents', routes: ['/documents']),
  AppModule(key: 'paye', label: 'Paye', routes: ['/paye']),
  AppModule(key: 'chat', label: 'Chat', routes: ['/chat']),
  AppModule(key: 'reports', label: 'Rapports', routes: ['/reports']),
  AppModule(
    key: 'budget',
    label: 'Budget & rentabilité',
    routes: ['/budget'],
    hasEdit: false,
    defaultLevel: PermissionLevel.none,
  ),
  AppModule(
    key: 'encaissements',
    label: 'Encaissements',
    routes: ['/encaissements'],
    defaultLevel: PermissionLevel.none,
  ),
  AppModule(
    key: 'contacts',
    label: 'Clients & Fournisseurs',
    routes: ['/settings/clients', '/settings/suppliers'],
  ),
  AppModule(
    key: 'company',
    label: 'Entreprise & Taxes',
    routes: ['/settings/company', '/settings/taxes'],
  ),
];

/// Module correspondant à une adresse (null : écran toujours accessible,
/// comme les préférences personnelles).
String? moduleKeyForLocation(String location) {
  for (final module in appModules) {
    for (final route in module.routes) {
      if (location == route || location.startsWith('$route/')) {
        return module.key;
      }
      if (location.startsWith('$route?')) {
        return module.key;
      }
    }
  }
  return null;
}

/// Droits réglés par le directeur. Sans réglage, tous les droits : rien ne
/// change tant qu'il n'a pas restreint un rôle.
class RolePermissions {
  const RolePermissions([this._levels = const {}]);

  /// rôle → module → niveau.
  final Map<String, Map<String, PermissionLevel>> _levels;

  factory RolePermissions.fromRows(List<Map<String, dynamic>> rows) {
    final levels = <String, Map<String, PermissionLevel>>{};
    for (final row in rows) {
      levels.putIfAbsent(
              row['role'] as String, () => {})[row['module'] as String] =
          PermissionLevel.fromDb(
        row['level'] as String?,
      );
    }
    return RolePermissions(levels);
  }

  PermissionLevel levelOf(UserRole role, String module) {
    if (role == UserRole.directeur) {
      return PermissionLevel.edit;
    }
    final level = _levels[role.dbValue]?[module];
    if (level != null) {
      return level;
    }
    for (final m in appModules) {
      if (m.key == module) {
        return m.defaultLevel;
      }
    }
    return PermissionLevel.edit;
  }

  /// Premier module ouvert à ce rôle (ouverture de l'appli).
  String? firstAllowedRoute(UserRole role) {
    for (final module in appModules) {
      if (levelOf(role, module.key) != PermissionLevel.none) {
        return module.routes.first;
      }
    }
    return null;
  }
}
