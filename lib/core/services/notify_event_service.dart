import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'supabase_service.dart';

/// Déclenche une notification push server-side pour un événement (nouveau
/// message chat, changement de statut achat...). Le serveur vérifie qui
/// appelle, calcule les destinataires et respecte les préférences par module
/// de chacun — jamais bloquant pour l'action réelle en cas d'échec.
class NotifyEventService {
  NotifyEventService._();

  /// Attentes avant chaque nouvelle tentative (réseau de chantier instable).
  @visibleForTesting
  static const retryDelays = [Duration(seconds: 2), Duration(seconds: 6)];

  /// Part en arrière-plan : l'action de l'utilisateur (envoi d'un message…)
  /// n'attend pas la notification, et une coupure réseau passagère ne la
  /// perd pas.
  ///
  /// [chatMessageId] : message de chat déjà enregistré. Le serveur le
  /// notifie lui-même dès son enregistrement ; cet appel sert de secours et
  /// n'envoie jamais de doublon.
  static Future<void> send({
    required String companyId,
    String? projectId,
    required String module,
    required String title,
    required String body,
    Map<String, dynamic>? data,
    String? recipientProfileId,
    String? chatMessageId,
  }) async {
    final payload = {
      'companyId': companyId,
      if (projectId != null) 'projectId': projectId,
      'module': module,
      'title': title,
      'body': body,
      if (data != null) 'data': data,
      if (recipientProfileId != null) 'recipientProfileId': recipientProfileId,
      if (chatMessageId != null) 'chatMessageId': chatMessageId,
    };
    unawaited(_deliver(payload));
  }

  static Future<void> _deliver(Map<String, dynamic> payload) async {
    try {
      final functions = SupabaseService.client.functions;
      for (var attempt = 0;; attempt++) {
        try {
          await functions.invoke('notify-event', body: payload);
          return;
        } catch (_) {
          if (attempt >= retryDelays.length) {
            return;
          }
          await Future<void>.delayed(retryDelays[attempt]);
        }
      }
    } catch (_) {
      // Les notifications ne doivent jamais bloquer une action réelle.
    }
  }
}
