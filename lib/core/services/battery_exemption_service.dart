import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Android : demande à ne pas soumettre l'appli à l'économie de batterie,
/// qui retarde les notifications sur beaucoup de téléphones.
class BatteryExemptionService {
  BatteryExemptionService._();

  static const _channel = MethodChannel('mdi_build/battery');
  static const _askedKey = 'battery_exemption_asked';

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> isExempt() async {
    if (!supported) {
      return true;
    }
    try {
      return await _channel.invokeMethod<bool>('isExempt') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> request() async {
    if (!supported) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('requestExempt');
    } catch (_) {
      // Fenêtre système indisponible sur ce téléphone.
    }
  }

  /// Une seule demande automatique ; ensuite, depuis Paramètres > Notifications.
  static Future<void> askOnce() async {
    if (!supported) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_askedKey) ?? false) {
      return;
    }
    await prefs.setBool(_askedKey, true);
    await request();
  }
}
