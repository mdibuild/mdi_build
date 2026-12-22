import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/role_permissions.dart';
import '../../features/projects/presentation/project_form_page.dart';
import '../../features/settings/presentation/providers/role_permissions_providers.dart';

/// Action « Nouveau projet… » d'une liste de projets : ouvre la fiche de
/// création et renvoie l'identifiant du projet créé. null si le rôle ne peut
/// pas créer de projet (la ligne « Nouveau projet… » est alors masquée).
Future<String?> Function()? newProjectAction(
  BuildContext context,
  WidgetRef ref,
) {
  if (ref.watch(moduleLevelProvider('projects')) != PermissionLevel.edit) {
    return null;
  }
  return () async => (await openNewProjectForm(context))?.id;
}
