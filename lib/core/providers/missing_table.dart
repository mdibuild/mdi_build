import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// La table lue n'existe pas encore dans la base (script SQL d'un module pas
/// encore appliqué).
bool isMissingTableError(Object error) =>
    error is PostgrestException &&
    (error.code == 'PGRST205' || error.code == '42P01');

/// Pas de nouvel essai quand la table manque : sinon l'appli réessaie
/// pendant une quarantaine de secondes avant d'afficher quoi que ce soit, et
/// les écrans qui en dépendent (Budget…) restent bloqués d'autant.
Duration? retryUnlessMissingTable(int retryCount, Object error) =>
    isMissingTableError(error)
        ? null
        : ProviderContainer.defaultRetry(retryCount, error);
