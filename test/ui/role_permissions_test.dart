import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mdi_build/app/theme/app_palette.dart';
import 'package:mdi_build/app/theme/app_palette_colors.dart';
import 'package:mdi_build/core/enums/user_role.dart';
import 'package:mdi_build/core/models/app_user.dart';
import 'package:mdi_build/core/models/role_permissions.dart';
import 'package:mdi_build/features/projects/presentation/providers/current_profile_provider.dart';
import 'package:mdi_build/features/projects/presentation/providers/projects_providers.dart';
import 'package:mdi_build/features/projects/presentation/providers/selected_project_provider.dart';
import 'package:mdi_build/features/settings/data/role_permissions_repository.dart';
import 'package:mdi_build/features/settings/presentation/providers/role_permissions_providers.dart';
import 'package:mdi_build/features/settings/presentation/roles_privileges_page.dart';
import 'package:mdi_build/shared/presentation/module_access.dart';

AppUser _user(UserRole role) => AppUser.fromMap({
      'id': 'u1',
      'company_id': 'c1',
      'full_name': 'Karim',
      'email': '',
      'role': role.dbValue,
    });

class _Repo implements RolePermissionsRepository {
  _Repo(this.rows);

  final List<Map<String, dynamic>> rows;
  final saved = <(String, String, PermissionLevel)>[];

  @override
  Future<RolePermissions> fetch(String companyId) async =>
      RolePermissions.fromRows(rows);

  @override
  Future<void> setLevel({
    required String companyId,
    required String role,
    required String module,
    required PermissionLevel level,
  }) async {
    saved.add((role, module, level));
    rows.add({'role': role, 'module': module, 'level': level.dbValue});
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _row(String role, String module, String level) =>
    {'role': role, 'module': module, 'level': level};

Widget _app({
  required UserRole role,
  required _Repo repo,
  required Widget home,
  String location = '/achats',
}) {
  final router = GoRouter(
    initialLocation: location,
    routes: [
      for (final path in const ['/achats', '/dashboard', '/planning'])
        GoRoute(
          path: path,
          builder: (context, state) => Scaffold(
            body: ModuleAccessGate(
              location: state.uri.toString(),
              child: home,
            ),
          ),
        ),
    ],
  );
  return ProviderScope(
    overrides: [
      currentProfileProvider.overrideWith((ref) async => _user(role)),
      rolePermissionsRepositoryProvider.overrideWithValue(repo),
      projectsProvider.overrideWith((ref) async => const []),
      selectedProjectProvider.overrideWith((ref) async => null),
    ],
    child: MaterialApp.router(
      theme: ThemeData(extensions: [
        resolvePaletteColors(appPalettes[AppPaletteId.clair]!),
      ]),
      routerConfig: router,
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Droits des rôles', () {
    test('sans réglage : tous les droits ; le directeur est intouchable', () {
      final none = RolePermissions.fromRows([
        _row('chef_projet', 'achats', 'none'),
        _row('acheteur', 'devis', 'read'),
      ]);
      expect(none.levelOf(UserRole.chefProjet, 'achats'), PermissionLevel.none);
      expect(none.levelOf(UserRole.acheteur, 'devis'), PermissionLevel.read);
      expect(none.levelOf(UserRole.acheteur, 'achats'), PermissionLevel.edit);
      expect(none.levelOf(UserRole.directeur, 'achats'), PermissionLevel.edit);
    });

    test('adresses rattachées au bon module', () {
      expect(moduleKeyForLocation('/factures/12/edit'), 'devis');
      expect(moduleKeyForLocation('/devis/new'), 'devis');
      expect(moduleKeyForLocation('/quantitatif'), 'metrage');
      expect(moduleKeyForLocation('/settings/clients'), 'contacts');
      expect(moduleKeyForLocation('/settings/taxes'), 'company');
      expect(moduleKeyForLocation('/projects/new'), 'projects');
      // Préférences personnelles : toujours accessibles.
      expect(moduleKeyForLocation('/settings/notifications'), isNull);
      expect(moduleKeyForLocation('/settings'), isNull);
    });

    test('premier module ouvert', () {
      final perms = RolePermissions.fromRows([
        _row('acheteur', 'dashboard', 'none'),
        _row('acheteur', 'projects', 'none'),
      ]);
      expect(perms.firstAllowedRoute(UserRole.acheteur), '/checklist');
      expect(perms.firstAllowedRoute(UserRole.chefProjet), '/dashboard');
    });
  });

  testWidgets('aucun accès : module masqué ; consultation : bandeau',
      (tester) async {
    await tester.pumpWidget(_app(
      role: UserRole.acheteur,
      repo: _Repo([
        _row('acheteur', 'achats', 'none'),
        _row('acheteur', 'planning', 'read'),
      ]),
      home: const ModuleEditGate(module: 'planning', child: Text('Nouveau')),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('ne donne pas accès'), findsOneWidget);
    expect(find.text('Nouveau'), findsNothing);

    GoRouter.of(tester.element(find.textContaining('ne donne pas accès')))
        .go('/planning');
    await tester.pumpAndSettle();
    expect(find.textContaining('Consultation seule'), findsOneWidget);
    expect(find.text('Nouveau'), findsNothing); // bouton de création masqué
  });

  testWidgets('directeur : tout reste ouvert, même restreint pour les autres',
      (tester) async {
    await tester.pumpWidget(_app(
      role: UserRole.directeur,
      repo: _Repo([_row('directeur', 'achats', 'none')]),
      home: const ModuleEditGate(module: 'achats', child: Text('Nouveau')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau'), findsOneWidget);
    expect(find.textContaining('ne donne pas accès'), findsNothing);
    expect(find.textContaining('Consultation seule'), findsNothing);
  });

  testWidgets('ouverture sur un tableau de bord fermé : premier module ouvert',
      (tester) async {
    await tester.pumpWidget(_app(
      role: UserRole.acheteur,
      location: '/dashboard',
      repo: _Repo([
        _row('acheteur', 'dashboard', 'none'),
        _row('acheteur', 'projects', 'none'),
        _row('acheteur', 'checklist', 'none'),
        _row('acheteur', 'metrage', 'none'),
        _row('acheteur', 'devis', 'none'),
        _row('acheteur', 'technique', 'none'),
      ]),
      home: const Text('Contenu'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Contenu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('page des droits : le directeur règle un module', (tester) async {
    await tester.binding.setSurfaceSize(const Size(380, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = _Repo([]);
    await tester.pumpWidget(_app(
      role: UserRole.directeur,
      repo: repo,
      location: '/dashboard',
      home: const RolesPrivilegesPage(),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Acheteur'));
    await tester.pumpAndSettle();
    // Deuxième ligne de la liste : Projets (après le tableau de bord).
    final segment = find.text('Voir').at(1);
    await tester.tap(segment);
    await tester.pumpAndSettle();
    expect(repo.saved.single, ('acheteur', 'projects', PermissionLevel.read));
    expect(tester.takeException(), isNull);
  });

  testWidgets('page des droits : refusée aux autres rôles', (tester) async {
    await tester.pumpWidget(_app(
      role: UserRole.chefProjet,
      repo: _Repo([]),
      location: '/dashboard',
      home: const RolesPrivilegesPage(),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Seul le directeur'), findsOneWidget);
    expect(find.byType(SegmentedButton<PermissionLevel>), findsNothing);
  });
}
