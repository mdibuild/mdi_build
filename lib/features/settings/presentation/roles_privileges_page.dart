import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/enums/user_role.dart';
import '../../../core/models/role_permissions.dart';
import '../../../shared/presentation/premium_ui.dart';
import '../../../shared/presentation/project_module_scaffold.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import 'providers/role_permissions_providers.dart';

/// Le directeur règle ce que chaque rôle peut voir et modifier, module par
/// module. Chaque choix est enregistré aussitôt.
class RolesPrivilegesPage extends ConsumerStatefulWidget {
  const RolesPrivilegesPage({super.key});

  @override
  ConsumerState<RolesPrivilegesPage> createState() =>
      _RolesPrivilegesPageState();
}

class _RolesPrivilegesPageState extends ConsumerState<RolesPrivilegesPage> {
  static const _editableRoles = [UserRole.chefProjet, UserRole.acheteur];

  UserRole _role = UserRole.chefProjet;

  /// Module en cours d'enregistrement.
  String? _saving;

  Future<void> _setLevel(
    String companyId,
    AppModule module,
    PermissionLevel level,
  ) async {
    setState(() => _saving = module.key);
    try {
      await ref.read(rolePermissionsRepositoryProvider).setLevel(
            companyId: companyId,
            role: _role.dbValue,
            module: module.key,
            level: level,
          );
      ref.invalidate(rolePermissionsProvider);
      await ref.read(rolePermissionsProvider.future);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Droit non enregistré : $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider).value;
    final permissions =
        ref.watch(rolePermissionsProvider).value ?? const RolePermissions();

    return ProjectModuleScaffold(
      appBar: AppBar(title: const Text('Rôles et privilèges')),
      body: profile == null || profile.role != UserRole.directeur
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Seul le directeur peut régler les droits des rôles.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const PremiumSectionHeader(
                  title: 'Droits par rôle',
                  subtitle: 'Aucun : module masqué. Voir : consultation seule. '
                      'Modifier : consultation et modification. Le directeur '
                      'garde toujours tous les droits.',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final role in _editableRoles)
                      ChoiceChip(
                        label: Text(role.label),
                        selected: _role == role,
                        onSelected: (_) => setState(() => _role = role),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final module in appModules)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: PremiumSurfaceCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  module.label,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                              if (_saving == module.key)
                                const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SegmentedButton<PermissionLevel>(
                            showSelectedIcon: false,
                            segments: [
                              for (final level in module.levels)
                                ButtonSegment(
                                  value: level,
                                  label: Text(level.label),
                                ),
                            ],
                            selected: {_displayedLevel(permissions, module)},
                            onSelectionChanged: _saving != null
                                ? null
                                : (selection) => _setLevel(
                                      profile.companyId,
                                      module,
                                      selection.single,
                                    ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  /// Un module sans données à modifier affiche « Voir » plutôt que le droit
  /// « Modifier » par défaut.
  PermissionLevel _displayedLevel(
    RolePermissions permissions,
    AppModule module,
  ) {
    final level = permissions.levelOf(_role, module.key);
    return !module.hasEdit && level == PermissionLevel.edit
        ? PermissionLevel.read
        : level;
  }
}
