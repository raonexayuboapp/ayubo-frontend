package com.example.ayubo_customer_app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private companion object {
        const val CHANNEL = "ayubo/notifications"
        const val TRAY_CHANNEL = "ayubo_inbox"
        const val NOTIFICATION_ID = "ayubo_inbox_id"
    }

    private var notifications: MethodChannel? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java)?.createNotificationChannel(
                NotificationChannel(TRAY_CHANNEL, getString(R.string.ayubo_notification_channel),
                    NotificationManager.IMPORTANCE_HIGH)
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        notifications = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "show" -> {
                        val id = call.argument<String>("id")
                        val title = call.argument<String>("title")
                        val message = call.argument<String>("message")
                        result.success(id != null && title != null && message != null &&
                            showNotification(id, title, message))
                    }
                    "takeTap" -> {
                        val id = intent.getStringExtra(NOTIFICATION_ID)
                        intent.removeExtra(NOTIFICATION_ID)
                        result.success(id)
                    }
                    "notificationSettings" -> {
                        val settings = if (Build.VERSION.SDK_INT >= 26) {
                            Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
                                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                putExtra(Settings.EXTRA_CHANNEL_ID, TRAY_CHANNEL)
                            }
                        } else {
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                        }
                        try {
                            startActivity(settings)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val id = intent.getStringExtra(NOTIFICATION_ID) ?: return
        setIntent(intent)
        notifications?.invokeMethod("tap", id, object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (result == true) intent.removeExtra(NOTIFICATION_ID)
            }
            override fun error(code: String, message: String?, details: Any?) {}
            override fun notImplemented() {}
        })
    }

    private fun showNotification(id: String, title: String, message: String): Boolean {
        val manager = getSystemService(NotificationManager::class.java) ?: return false
        if (!manager.areNotificationsEnabled() || (Build.VERSION.SDK_INT >= 33 &&
                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)) {
            return false
        }

        val tap = Intent(this, MainActivity::class.java).apply {
            data = Uri.Builder().scheme("ayubo-notification").authority("inbox").appendPath(id).build()
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(NOTIFICATION_ID, id)
        }
        val pending = PendingIntent.getActivity(this, 0, tap, PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(
                TRAY_CHANNEL, getString(R.string.ayubo_notification_channel), NotificationManager.IMPORTANCE_HIGH
            ))
            Notification.Builder(this, TRAY_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        manager.notify(id, 0, builder
            .setSmallIcon(R.drawable.ic_stat_ayubo)
            .setContentTitle(title)
            .setContentText(message)
            .setStyle(Notification.BigTextStyle().bigText(message))
            .setContentIntent(pending)
            .setAutoCancel(true)
            .build())
        return true
    }
}
