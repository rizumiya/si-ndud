package com.example.smartwatch_app

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Menyimpan FlutterEngine tunggal yang dibuat di level aplikasi dan dipertahankan
 * walau Activity ditutup. Dengan begitu logika Dart (koneksi BLE ke jam, penerusan
 * notifikasi) tetap berjalan di latar belakang selama layanan foreground hidup.
 */
object S11Engine {
    const val ENGINE_ID = "s11_engine"
    private const val APP_CHANNEL = "s11/app"
    private const val NOTIFICATION_CHANNEL = "s11/notifications"

    private var notificationChannel: MethodChannel? = null

    @Synchronized
    fun ensure(context: Context): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        cache.get(ENGINE_ID)?.let { return it }

        val appContext = context.applicationContext
        val engine = FlutterEngine(appContext)
        registerChannels(appContext, engine)
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault()
        )
        cache.put(ENGINE_ID, engine)
        return engine
    }

    /** Mengirim notifikasi Android ke Dart (dipanggil dari NotificationListenerService). */
    fun sendNotification(context: Context, payload: Map<String, Any?>) {
        ensure(context)
        notificationChannel?.invokeMethod("onNotification", payload)
    }

    private fun registerChannels(context: Context, engine: FlutterEngine) {
        notificationChannel =
            MethodChannel(engine.dartExecutor.binaryMessenger, NOTIFICATION_CHANNEL)

        MethodChannel(engine.dartExecutor.binaryMessenger, APP_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startService" -> {
                        val intent = Intent(context, S11ConnectionService::class.java)
                            .putExtra("text", call.argument<String>("text"))
                        try {
                            ContextCompat.startForegroundService(context, intent)
                            result.success(true)
                        } catch (e: Exception) {
                            // Android 12+ bisa menolak start dari latar belakang
                            result.success(false)
                        }
                    }
                    "stopService" -> {
                        context.stopService(Intent(context, S11ConnectionService::class.java))
                        result.success(true)
                    }
                    "isNotificationAccessEnabled" -> {
                        result.success(
                            NotificationManagerCompat.getEnabledListenerPackages(context)
                                .contains(context.packageName)
                        )
                    }
                    "openNotificationAccessSettings" -> {
                        startSettings(context, Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(true)
                    }
                    "isIgnoringBatteryOptimizations" -> {
                        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(context.packageName))
                    }
                    "requestIgnoreBatteryOptimizations" -> {
                        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                            .setData(Uri.parse("package:${context.packageName}"))
                        startSettings(context, intent)
                        result.success(true)
                    }
                    "openAppSettings" -> {
                        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(Uri.parse("package:${context.packageName}"))
                        startSettings(context, intent)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun startSettings(context: Context, intent: Intent) {
        try {
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: Exception) {
            // Layar pengaturan tidak tersedia di perangkat ini
        }
    }
}
