import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/site_journal_entry.dart';
import '../../../core/providers/module_refresh_provider.dart';
import '../../projects/presentation/providers/current_profile_provider.dart';
import '../../projects/presentation/providers/project_scope_provider.dart';
import '../../projects/presentation/providers/selected_project_provider.dart';
import '../data/journal_repository.dart';

final journalRepositoryProvider =
    Provider<JournalRepository>((ref) => JournalRepository());

/// Pages du journal d'un mois (clé : premier jour du mois), pour le
/// chantier sélectionné ou pour tous les chantiers.
final journalMonthEntriesProvider =
    FutureProvider.family<List<SiteJournalEntry>, DateTime>((ref, month) async {
  ref.watch(moduleRefreshRevisionProvider);
  final profile = await ref.watch(currentProfileProvider.future);
  if (profile == null) {
    return const [];
  }
  String? projectId;
  if (!ref.watch(projectScopeAllProvider)) {
    final project = await ref.watch(selectedProjectProvider.future);
    if (project == null) {
      return const [];
    }
    projectId = project.id;
  }
  return ref.read(journalRepositoryProvider).fetchEntries(
        companyId: profile.companyId,
        projectId: projectId,
        from: DateTime(month.year, month.month),
        to: DateTime(month.year, month.month + 1, 0),
      );
});

/// Lien temporaire d'une photo (gardé le temps de l'écran).
final journalPhotoUrlProvider = FutureProvider.autoDispose
    .family<String, String>(
        (ref, path) => ref.read(journalRepositoryProvider).photoUrl(path));
