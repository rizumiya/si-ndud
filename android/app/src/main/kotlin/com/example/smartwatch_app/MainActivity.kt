package com.example.smartwatch_app

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity

/**
 * Activity memakai engine yang dipertahankan ([S11Engine]) dan tidak
 * menghancurkannya saat ditutup, sehingga koneksi jam tetap hidup.
 */
class MainActivity : FlutterActivity() {
    override fun getCachedEngineId(): String = S11Engine.ENGINE_ID

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        S11Engine.ensure(this)
        super.onCreate(savedInstanceState)
        requestNotificationPermissionIfNeeded()
    }

    /** Android 13+: izin menampilkan notifikasi layanan "S11 terhubung". */
    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val granted = ContextCompat.checkSelfPermission(
            this, Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            ActivityCompat.requestPermissions(
                this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001
            )
        }
    }
}
