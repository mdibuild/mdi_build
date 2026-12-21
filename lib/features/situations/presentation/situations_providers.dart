import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/work_situation.dart';
import '../../../core/providers/missing_table.dart';
import '../../../core/providers/module_refresh_provider.dart';
import '../../projects/presentation/providers/project_scope_provider.dart';
import '../data/situations_repository.dart';

final situationsRepositoryProvider =
    Provider<SituationsRepository>((ref) => SituationsRepository());

/// Situations avec leurs lignes.
class SituationsData {
  const SituationsData(this.situations, this.linesBySituation);

  final List<WorkSituation> situations;
  final Map<String, List<SituationLine>> linesBySituation;

  List<SituationLine> linesOf(WorkSituation s) =>
      linesBySituation[s.id] ?? const [];

  SituationTotals totalsOf(WorkSituation s) => SituationTotals(linesOf(s), s);

  /// Situations d'un marché, de la première à la dernière.
  List<WorkSituation> ofQuote(String quoteId) =>
      situations.where((s) => s.quoteId == quoteId).toList()
        ..sort((a, b) => a.number.compareTo(b.number));
}

/// Pas de nouvel essai si la table des situations manque (script SQL
/// 2026_situations_travaux.sql pas encore appliqué) : le Budget, qui lit les
/// situations, resterait bloqué.
final projectSituationsProvider =
    FutureProvider.family<SituationsData, String>((ref, projectId) async {
  ref.watch(moduleRefreshRevisionProvider);
  final repo = ref.read(situationsRepositoryProvider);
  final situations = await repo.fetchByProject(projectId);
  final lines = await repo.fetchLines([for (final s in situations) s.id]);
  return SituationsData(situations, lines);
}, retry: retryUnlessMissingTable);

/// Situations du chantier sélectionné, ou de tous les projets.
final scopedSituationsProvider = FutureProvider<SituationsData>((ref) async {
  final projects = await ref.watch(scopedProjectsProvider.future);
  final all = await Future.wait([
    for (final p in projects) ref.watch(projectSituationsProvider(p.id).future),
  ]);
  return SituationsData(
    [for (final d in all) ...d.situations],
    {for (final d in all) ...d.linesBySituation},
  );
});
