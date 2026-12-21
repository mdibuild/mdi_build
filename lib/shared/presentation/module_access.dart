import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_palette_colors.dart';
import '../../core/models/role_permissions.dart';
import '../../features/projects/presentation/providers/current_profile_provider.dart';
import '../../features/settings/presentation/providers/role_permissions_providers.dart';

/// Affiche [child] seulement si le rôle peut modifier [module] (boutons
/// « Nouveau… », saisie…). La base refuse de toute façon l'écriture.
class ModuleEditGate extends ConsumerWidget {
  const ModuleEditGate({super.key, required this.module, required this.child});

  final String module;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(moduleLevelProvider(module)) == PermissionLevel.edit
        ? child
        : const SizedBox.shrink();
  }
}

/// Contenu d'un module selon les droits du rôle : masqué si aucun accès,
/// bandeau « Consultation seule » si lecture seule.
class ModuleAccessGate extends ConsumerStatefulWidget {
  const ModuleAccessGate({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  @override
  ConsumerState<ModuleAccessGate> createState() => _ModuleAccessGateState();
}

class _ModuleAccessGateState extends ConsumerState<ModuleAccessGate> {
  String? _redirectedFrom;

  @override
  Widget build(BuildContext context) {
    final module = moduleKeyForLocation(widget.location);
    if (module == null) {
      return widget.child;
    }
    final level = ref.watch(moduleLevelProvider(module));

    if (level == PermissionLevel.none) {
      final role =
          ref.watch(currentProfileProvider.select((p) => p.value?.role));
      final fallback = role == null
          ? null
          : ref.watch(rolePermissionsProvider).value?.firstAllowedRoute(role);
      // Ouverture de l'appli sur un module fermé à ce rôle : on passe au
      // premier module qui lui est ouvert.
      if (fallback != null &&
          widget.location.startsWith('/dashboard') &&
          _redirectedFrom != widget.location) {
        _redirectedFrom = widget.location;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            context.go(fallback);
          }
        });
      }
      return _NoAccessPanel(fallback: fallback);
    }

    return Column(
      children: [
        if (level == PermissionLevel.read) const _ReadOnlyBanner(),
        Expanded(child: widget.child),
      ],
    );
  }
}

class _ReadOnlyBanner extends StatelessWidget {
  const _ReadOnlyBanner();

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Material(
      color: colors.petrolSoft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(Icons.visibility_outlined, size: 16, color: colors.petrol),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Consultation seule : votre rôle ne permet pas de modifier '
                'ce module.',
                style: TextStyle(fontSize: 12.5, color: colors.petrol),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoAccessPanel extends StatelessWidget {
  const _NoAccessPanel({this.fallback});

  final String? fallback;

  @override
  Widget build(BuildContext context) {
    final target = fallback;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 40),
            const SizedBox(height: 12),
            const Text(
              'Votre rôle ne donne pas accès à ce module.',
              textAlign: TextAlign.center,
            ),
            if (target != null) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => context.go(target),
                child: const Text('Continuer'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
