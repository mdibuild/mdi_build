import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'supabase_service.dart';

const _vapidKey = String.fromEnvironment('FIREBASE_VAPID_KEY');

/// Enregistre le token FCM de l'appareil courant pour l'utilisateur connecté,
/// pour que les notifications serveur (achats, messagerie, tâches) puissent
/// l'atteindre. Ne bloque jamais le reste de l'app en cas d'échec (refus de
/// permission navigateur, absence de clé VAPID en dev, etc.).
class DeviceTokenService {
  DeviceTokenService._();

  static Future<void> registerCurrentToken() async {
    final user = SupabaseService.client.auth.currentUser;
    if (user == null) {
      return;
    }

    try {
      final token = await FirebaseMessaging.instance.getToken(
        vapidKey: _vapidKey.isEmpty ? null : _vapidKey,
        serviceWorkerScriptPath:
            kIsWeb ? '/mdi_build/firebase-messaging-sw.js' : null,
      );
      if (token == null) {
        return;
      }

      final profileRow = await SupabaseService.client
          .from('profiles')
          .select('company_id')
          .eq('id', user.id)
          .maybeSingle();
      final companyId = profileRow?['company_id'] as String?;
      if (companyId == null) {
        return;
      }

      final platform = kIsWeb ? 'web' : defaultTargetPlatform.name;
      try {
        // Passe par le serveur : un téléphone utilisé auparavant par un autre
        // compte est bien rattaché à l'utilisateur connecté.
        await SupabaseService.client.rpc('register_device_token', params: {
          'p_token': token,
          'p_platform': platform,
        });
      } catch (_) {
        // Fonction pas encore installée (script SQL v2.6).
        await SupabaseService.client.from('device_tokens').upsert(
          {
            'company_id': companyId,
            'profile_id': user.id,
            'fcm_token': token,
            'platform': platform,
          },
          onConflict: 'fcm_token',
        );
      }
    } catch (_) {
      // Les notifications ne sont jamais critiques au fonctionnement de l'app.
    }
  }

  /// À la déconnexion : ce téléphone ne reçoit plus les notifications du
  /// compte qui vient de le quitter.
  static Future<void> unregisterCurrentToken() async {
    try {
      final token = await FirebaseMessaging.instance
          .getToken(vapidKey: _vapidKey.isEmpty ? null : _vapidKey)
          .timeout(const Duration(seconds: 3));
      if (token != null) {
        await SupabaseService.client
            .from('device_tokens')
            .delete()
            .eq('fcm_token', token)
            .timeout(const Duration(seconds: 3));
      }
    } catch (_) {
      // La déconnexion n'est jamais bloquée (ordinateur, hors connexion…).
    }
  }
}
