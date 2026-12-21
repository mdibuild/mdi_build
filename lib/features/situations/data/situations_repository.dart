import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/work_situation.dart';
import '../../../core/services/supabase_service.dart';

/// Situations de travaux (tables work_situations et work_situation_lines).
class SituationsRepository {
  SituationsRepository({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? SupabaseService.client;

  Future<List<WorkSituation>> fetchByProject(String projectId) async {
    final rows = await _db
        .from('work_situations')
        .select()
        .eq('project_id', projectId)
        .order('number');
    return [for (final r in rows) WorkSituation.fromMap(r)];
  }

  Future<WorkSituation?> fetchById(String id) async {
    final row =
        await _db.from('work_situations').select().eq('id', id).maybeSingle();
    return row == null ? null : WorkSituation.fromMap(row);
  }

  /// Lignes des situations données (une seule requête), dans l'ordre.
  Future<Map<String, List<SituationLine>>> fetchLines(List<String> ids) async {
    if (ids.isEmpty) {
      return {};
    }
    final rows = await _db
        .from('work_situation_lines')
        .select()
        .inFilter('situation_id', ids)
        .order('sort_order');
    final result = <String, List<SituationLine>>{};
    for (final r in rows) {
      result
          .putIfAbsent(r['situation_id'] as String, () => [])
          .add(SituationLine.fromMap(r));
    }
    return result;
  }

  /// Enregistre l'en-tête et remplace les lignes ; renvoie la situation.
  Future<WorkSituation> save(
      WorkSituation situation, List<SituationLine> lines) async {
    final row = situation.isSaved
        ? await _db
            .from('work_situations')
            .update(situation.toMap())
            .eq('id', situation.id)
            .select()
            .single()
        : await _db
            .from('work_situations')
            .insert(situation.toMap())
            .select()
            .single();
    final saved = WorkSituation.fromMap(row);
    await _db
        .from('work_situation_lines')
        .delete()
        .eq('situation_id', saved.id);
    if (lines.isNotEmpty) {
      await _db.from('work_situation_lines').insert([
        for (var i = 0; i < lines.length; i++)
          lines[i].toInsertMap(saved.companyId, saved.id, i),
      ]);
    }
    return saved;
  }

  /// Met à jour l'en-tête seul (statut, encaissement).
  Future<WorkSituation> updateHeader(WorkSituation situation) async {
    final row = await _db
        .from('work_situations')
        .update(situation.toMap())
        .eq('id', situation.id)
        .select()
        .single();
    return WorkSituation.fromMap(row);
  }

  Future<void> delete(String id) async {
    await _db.from('work_situations').delete().eq('id', id);
  }
}
