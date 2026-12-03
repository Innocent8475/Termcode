package com.example.termcode

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Small env shim: tells Dart where the APK's native libraries were
        // extracted to (proot and its loader run from there) and which ABI
        // the device runs, so the matching Ubuntu rootfs is downloaded.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "termcode/env")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "env" -> result.success(
                        mapOf(
                            "nativeLibraryDir" to applicationInfo.nativeLibraryDir,
                            "abi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: ""),
                            "is64Bit" to (Build.SUPPORTED_64_BIT_ABIS.isNotEmpty()),
                        )
                    )
                    else -> result.notImplemented()
                }
            }

        // Foreground keep-alive: while a terminal session is open the app
        // process — and with it every proot shell — survives the app going
        // to the background or being swiped away by accident.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "termcode/keepalive")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        TermKeepAliveService.start(this)
                        result.success(true)
                    }
                    "stop" -> {
                        TermKeepAliveService.stop(this)
                        result.success(true)
                    }
                    "isRunning" -> result.success(TermKeepAliveService.isRunning)
                    else -> result.notImplemented()
                }
            }
    }
}

/**
 * A tiny started foreground service: a quiet "terminal running" notification
 * is all Android needs to keep the app process alive. It never stops itself
 * on task removal — the Dart side owns its lifetime — so a stray swipe in
 * the recents screen does not kill the terminals.
 */
class TermKeepAliveService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION_ID, buildNotification())
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Deliberately do NOT stop: the whole point is surviving the swipe.
        super.onTaskRemoved(rootIntent)
    }

    private fun buildNotification(): Notification {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "Terminal",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    setShowBadge(false)
                }
            )
        }
        val builder =
            if (Build.VERSION.SDK_INT >= 26) {
                Notification.Builder(this, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(this)
            }
        return builder
            .setContentTitle("TermCode terminal")
            .setContentText("A terminal session is running.")
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setOngoing(true)
            .build()
    }

    companion object {
        private const val CHANNEL_ID = "termcode_keepalive"
        private const val NOTIFICATION_ID = 42

        var isRunning = false
            private set

        fun start(context: Context) {
            isRunning = true
            val intent = Intent(context, TermKeepAliveService::class.java)
            if (Build.VERSION.SDK_INT >= 26) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            isRunning = false
            context.stopService(Intent(context, TermKeepAliveService::class.java))
        }
    }
}
