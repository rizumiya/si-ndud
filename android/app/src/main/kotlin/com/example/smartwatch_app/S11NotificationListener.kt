package com.example.smartwatch_app

import android.app.Notification
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Menangkap notifikasi aplikasi lain (Telegram, WhatsApp, SMS) dan meneruskannya
 * ke Dart, yang memutuskan apakah dikirim ke jam sesuai pengaturan pengguna.
 */
class S11NotificationListener : NotificationListenerService() {
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val posted = sbn ?: return
        if (posted.packageName == packageName) return

        val notification = posted.notification ?: return
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        if (notification.flags and Notification.FLAG_ONGOING_EVENT != 0) return

        val extras = notification.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()
        if (title.isEmpty() && text.isEmpty()) return

        val payload = mapOf(
            "package" to posted.packageName,
            "title" to title,
            "text" to text,
            "category" to notification.category,
            "key" to posted.key,
            "postTime" to posted.postTime
        )
        mainHandler.post { S11Engine.sendNotification(applicationContext, payload) }
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        // Pastikan engine (dan logika BLE) hidup saat izin akses notifikasi aktif.
        S11Engine.ensure(applicationContext)
    }
}
