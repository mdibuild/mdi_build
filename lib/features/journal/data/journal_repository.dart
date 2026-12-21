import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/site_journal_entry.dart';
import '../../../core/services/supabase_service.dart';

/// Lecture et écriture du journal de chantier (table site_journal_entries,
/// photos dans le stockage « project-documents »).
class JournalRepository {
  JournalRepository({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? SupabaseService.client;

  static const _table = 'site_journal_entries';

  /// Pages du [from] au [to] inclus ; [projectId] null = tous les chantiers.
  Future<List<SiteJournalEntry>> fetchEntries({
    required String companyId,
    String? projectId,
    required DateTime from,
    required DateTime to,
  }) async {
    var query = _db
        .from(_table)
        .select()
        .eq('company_id', companyId)
        .gte('day', journalDayKey(from))
        .lte('day', journalDayKey(to));
    if (projectId != null) {
      query = query.eq('project_id', projectId);
    }
    final rows = await query.order('day', ascending: false);
    return [for (final r in rows) SiteJournalEntry.fromMap(r)];
  }

  /// Page d'un chantier pour un jour, ou null.
  Future<SiteJournalEntry?> fetchEntry(String projectId, DateTime day) async {
    final row = await _db
        .from(_table)
        .select()
        .eq('project_id', projectId)
        .eq('day', journalDayKey(day))
        .maybeSingle();
    return row == null ? null : SiteJournalEntry.fromMap(row);
  }

  /// Crée ou met à jour la page ; renvoie la page enregistrée.
  Future<SiteJournalEntry> save(SiteJournalEntry entry) async {
    final row = entry.id.isEmpty
        ? await _db.from(_table).insert(entry.toMap()).select().single()
        : await _db
            .from(_table)
            .update(entry.toMap())
            .eq('id', entry.id)
            .select()
            .single();
    return SiteJournalEntry.fromMap(row);
  }

  /// Supprime la page et ses photos.
  Future<void> delete(SiteJournalEntry entry) async {
    await _db.from(_table).delete().eq('id', entry.id);
    await removePhotos(entry.photoPaths);
  }

  Future<void> uploadPhoto({
    required String path,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    await _db.storage.from(SiteJournalEntry.bucketId).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
  }

  /// Retire des photos du stockage (les erreurs sont ignorées : une photo
  /// déjà absente ne doit pas bloquer l'enregistrement).
  Future<void> removePhotos(List<String> paths) async {
    if (paths.isEmpty) {
      return;
    }
    try {
      await _db.storage.from(SiteJournalEntry.bucketId).remove(paths);
    } catch (_) {}
  }

  /// Lien temporaire pour afficher une photo.
  Future<String> photoUrl(String path) =>
      _db.storage.from(SiteJournalEntry.bucketId).createSignedUrl(path, 3600);

  /// Contenu d'une photo (impression du journal).
  Future<Uint8List> downloadPhoto(String path) =>
      _db.storage.from(SiteJournalEntry.bucketId).download(path);
}
