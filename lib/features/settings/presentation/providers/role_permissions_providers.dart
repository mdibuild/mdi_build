import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/models/role_permissions.dart';
import '../../../../core/providers/module_refresh_provider.dart';
import '../../../projects/presentation/providers/current_profile_provider.dart';
import '../../data/role_permissions_repository.dart';

final rolePermissionsRepositoryProvider =
    Provider<RolePermissionsRepository>((ref) => RolePermissionsRepository());

/// Droits de l'entreprise, relus à chaque changement (temps réel). Illisibles
/// (script SQL v2.6 absent, hors connexion) : aucune restriction à l'écran,
/// la base reste seule juge des écritures.
final rolePermissionsProvider = FutureProvider<RolePermissions>((ref) async {
  ref.watch(moduleRefreshRevisionProvider);
  final companyId =
      ref.watch(currentProfileProvider.select((p) => p.value?.companyId));
  if (companyId == null) {
    return const RolePermissions();
  }
  try {
    return await ref.read(rolePermissionsRepositoryProvider).fetch(companyId);
  } catch (_) {
    return const RolePermissions();
  }
});

/// Niveau de l'utilisateur connecté sur un module.
final moduleLevelProvider =
    Provider.family<PermissionLevel, String>((ref, module) {
  final role = ref.watch(currentProfileProvider.select((p) => p.value?.role));
  if (role == null) {
    return PermissionLevel.edit;
  }
  // Droits pas encore lus : réglages par défaut de chaque module.
  final permissions =
      ref.watch(rolePermissionsProvider).value ?? const RolePermissions();
  return permissions.levelOf(role, module);
});
