package com.medgrine.mdibuild

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // Exemption de l'économie de batterie : sans elle, certains téléphones
    // retardent les notifications quand l'appli est en arrière-plan.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mdi_build/battery")
            .setMethodCallHandler { call, result ->
                val power = getSystemService(Context.POWER_SERVICE) as PowerManager
                val exempt = power.isIgnoringBatteryOptimizations(packageName)
                when (call.method) {
                    "isExempt" -> result.success(exempt)
                    "requestExempt" -> {
                        if (!exempt) {
                            startActivity(
                                Intent(
                                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                    Uri.parse("package:$packageName"),
                                ),
                            )
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
