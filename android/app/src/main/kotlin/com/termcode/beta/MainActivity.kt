package com.termcode.beta

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.os.Environment
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == AndroidStoragePermission.REQ_ALL_FILES ||
            requestCode == AndroidStoragePermission.REQ_LEGACY) {
            val cb = AndroidStoragePermission.pending
            AndroidStoragePermission.pending = null
            // the REAL state after the trip: never the request code's
            // result — the user may have come back without granting
            cb?.invoke(hasAllFilesAccess())
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == AndroidStoragePermission.REQ_LEGACY) {
            val cb = AndroidStoragePermission.pending
            AndroidStoragePermission.pending = null
            cb?.invoke(grantResults.isNotEmpty() && grantResults[0] == android.content.pm.PackageManager.PERMISSION_GRANTED)
        }
    }

    fun hasAllFilesAccess(): Boolean = AndroidStoragePermission.hasAllFilesAccess()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        TransferProgressNotifier.appContext = applicationContext
        // the <= Android 10 permission check reads the real grant state
        // from the app context
        AndroidStoragePermission.appContext = applicationContext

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

        // Storage permission for "Internal storage": Android 11+ opens the
        // All-files-access settings screen, Android <= 10 the legacy
        // runtime dialog. Result mirrors back to Dart on the same call.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "termcode/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "request" -> {
                        AndroidStoragePermission.request(this) { ok ->
                            result.success(ok)
                        }
                    }
                    // the REAL state only: hasAllFilesAccess() reads
                    // isExternalStorageManager() on 11+ and the actual
                    // WRITE_EXTERNAL_STORAGE grant on <= 10. The legacy
                    // flag alone was never a grant.
                    "has" -> result.success(hasAllFilesAccess())
                    else -> result.notImplemented()
                }
            }

        // Foreground keep-alive: while a terminal session is open the app
        // process — and with it every proot shell — survives the app going
        // to the background or being swiped away by accident. The Dart
        // side owns the service's lifetime. The notification carries Exit and
        // Acquire wakelock actions, and the service forwards them to Dart
        // (see TermEvents) so the Flutter side can react even in background.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "termcode/keepalive")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        TermEvents.attach(flutterEngine.dartExecutor.binaryMessenger)
                        TermKeepAliveService.start(this)
                        result.success(true)
                    }
                    "stop" -> {
                        TermKeepAliveService.stop(this)
                        result.success(true)
                    }
                    "exit" -> {
                        // "Exit" from the settings/terminal UI: shut the
                        // service down and let Dart clean up the sessions.
                        TermKeepAliveService.stop(this)
                        result.success(true)
                    }
                    "isRunning" -> result.success(TermKeepAliveService.isRunning)
                    "wakelock" -> {
                        val on = call.arguments as? Boolean ?: false
                        WakelockHolder.set(on, this)
                        TermKeepAliveService.refreshNotification()
                        result.success(WakelockHolder.isHeld)
                    }
                    "isWakelockHeld" -> result.success(WakelockHolder.isHeld)
                    else -> result.notImplemented()
                }
            }

        // Cross-storage copy progress: an ongoing notification with a REAL
        // progress bar (setProgress), removed when the transfer ends or
        // fails. The Dart side (TransferProgress) owns begin/update/end.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "termcode/progress")
            .setMethodCallHandler { call, result ->
                val id = (call.arguments as? Map<*, *>)?.get("id") as? Int ?: 0
                when (call.method) {
                    "begin" -> {
                        TransferProgressNotifier.begin(id, this)
                        result.success(true)
                    }
                    "update" -> {
                        val done = (call.arguments as? Map<*, *>)?.get("done") as? Int ?: 0
                        val total = (call.arguments as? Map<*, *>)?.get("total") as? Int ?: 0
                        TransferProgressNotifier.update(id, done, total)
                        result.success(true)
                    }
                    "end" -> {
                        TransferProgressNotifier.end(id)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        // Attaching here too: after a process restart (system killed us),
        // Dart's first question — isRunning? — can only be answered if the
        // event channel exists. The engine that owns the messenger outlives
        // this handler registration.
        TermEvents.attach(flutterEngine.dartExecutor.binaryMessenger)
    }
}

/// The channel the SERVICE talks back to Dart on ("the user tapped Exit /
/// Wakelock in the notification"). Registered from MainActivity so the
/// messenger belongs to the live engine; the service calls [notify] when
/// an action arrives — also while the app is backgrounded.
object TermEvents {
    private var channel: MethodChannel? = null

    fun attach(messenger: io.flutter.plugin.common.BinaryMessenger) {
        channel = MethodChannel(messenger, "termcode/keepalive/events")
    }

    fun notify(method: String) {
        // ui thread: the service runs on the main thread already, and
        // MethodChannel calls must not race engine teardown
        val c = channel ?: return
        try {
            c.invokeMethod(method, null)
        } catch (_: Exception) {
            // engine gone (process dying): nothing to tell
        }
    }
}

/// A real PARTIAL_WAKE_LOCK: while held, the CPU keeps running with the
/// screen off, so a build, an apt upgrade or a git clone in the terminal
/// keeps making progress. Acquired only on the user's request, released on
/// Exit/service stop so nothing leaks across sessions.
object WakelockHolder {
    private var lock: PowerManager.WakeLock? = null

    fun set(on: Boolean, context: Context) {
        synchronized(this) {
            val current = lock
            if (on) {
                if (current?.isHeld == true) return
                val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
                val new = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "termcode:terminal")
                new.setReferenceCounted(false)
                new.acquire()
                lock = new
            } else {
                current?.let { if (it.isHeld) it.release() }
                lock = null
            }
        }
    }

    val isHeld: Boolean
        get() = synchronized(this) { lock?.isHeld == true }
}

/**
 * A tiny started foreground service: a quiet "terminal running" notification
 * is all Android needs to keep the app process alive. It never stops itself
 * on task removal — the Dart side owns its lifetime — so a stray swipe in
 * the recents screen does not kill the terminals. The notification shows the
 * app's own terminal icon (never a system "download" glyph), cannot be
 * dismissed while the terminals run, and carries Exit / Acquire wakelock
 * actions that are forwarded to Dart.
 */
class TermKeepAliveService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_EXIT -> {
                // the user tapped Exit: stop foreground + service first
                // (the notification goes away), then tell Dart to close
                // every session. The wakelock dies with the service.
                @Suppress("DEPRECATION")
                stopForeground(true) // STOP_FOREGROUND_REMOVE, pre-24 safe
                stopSelf()
                TermEvents.notify("onExit")
                return START_NOT_STICKY
            }
            ACTION_WAKELOCK -> {
                // toggles: the action's label always shows the NEXT state
                val now = !WakelockHolder.isHeld
                WakelockHolder.set(now, this)
                refreshNotification()
                TermEvents.notify(if (now) "onWakelockAcquired" else "onWakelockReleased")
                return START_STICKY
            }
        }
        // a normal start (or the system restarting us after a kill): the
        // Dart side decides the lifetime; STICKY keeps the process alive
        startForegroundCompat()
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Deliberately do NOT stop: the whole point is surviving the swipe.
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        super.onDestroy()
        instance = null
        // the service is only destroyed when Dart asked for it (or Exit);
        // either way the wakelock has no business outliving it
        WakelockHolder.set(false, this)
    }

    private fun contentIntent(): PendingIntent {
        val intent = packageManager.getLaunchIntentForPackage(packageName)
            ?: Intent(this, MainActivity::class.java)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            this, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun pendingAction(id: Int, actionName: String): PendingIntent {
        val intent = Intent(this, TermKeepAliveService::class.java).apply { action = actionName }
        return PendingIntent.getService(
            this, id, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun buildNotification(): Notification {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "Terminal",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply { setShowBadge(false) },
            )
        }
        val builder =
            if (Build.VERSION.SDK_INT >= 26) {
                Notification.Builder(this, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(this)
            }
        val held = WakelockHolder.isHeld
        return builder
            .setContentTitle("TermCode terminal")
            .setContentText(
                if (held) "Terminal running · wakelock held (CPU stays awake)"
                else "Terminal running — background work keeps the shells alive.",
            )
            .setSmallIcon(R.drawable.ic_stat_terminal)
            .setContentIntent(contentIntent())
            .setOngoing(true) // not swipe-dismissable while terminals run
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_SERVICE)
            .addAction(
                Notification.Action.Builder(
                    null,
                    getString(R.string.term_action_exit),
                    pendingAction(ID_ACTION_EXIT, ACTION_EXIT),
                ).build(),
            )
            .addAction(
                Notification.Action.Builder(
                    null,
                    getString(
                        if (held) R.string.term_action_wakelock_release
                        else R.string.term_action_wakelock_acquire,
                    ),
                    pendingAction(ID_ACTION_WAKELOCK, ACTION_WAKELOCK),
                ).build(),
            )
            .build()
    }

    private fun startForegroundCompat() {
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(
                NOTIFICATION_ID, notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MANIFEST,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    companion object {
        private const val CHANNEL_ID = "termcode_keepalive"
        private const val NOTIFICATION_ID = 42
        private const val ACTION_EXIT = "com.termcode.beta.EXIT"
        private const val ACTION_WAKELOCK = "com.termcode.beta.WAKELOCK"
        private const val ID_ACTION_EXIT = 10
        private const val ID_ACTION_WAKELOCK = 11

        @Volatile private var instance: TermKeepAliveService? = null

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

        /// Re-emit the notification with the current wakelock state (new
        /// action label). Only meaningful while the service is foreground.
        fun refreshNotification() {
            instance?.startForegroundCompat()
        }
    }
}

/// Copy progress notifications: one ongoing notification per transfer,
/// with the exact byte progress as a REAL bar (setProgress max=total),
/// removed by `end` — also on failure, so a broken copy never leaves a
/// stuck "copying…" behind. A different notification id per transfer
/// (NOTIFICATION_ID_BASE + transfer id) so two copies can run side by
/// side. The notifications are NOT ongoing-flagged (swipeable) — the
/// transfer keeps running regardless; they are pure status.
object TransferProgressNotifier {
    private const val CHANNEL_ID = "termcode_progress"
    private const val NOTIFICATION_ID_BASE = 500

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= 26) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "File transfers", NotificationManager.IMPORTANCE_LOW)
                    .apply { setShowBadge(false) }
            )
        }
    }

    private fun notify(context: Context, id: Int, builder: Notification.Builder) {
        ensureChannel(context)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(NOTIFICATION_ID_BASE + id, builder.build())
    }

    fun begin(id: Int, context: Context) {
        val b = baseBuilder(context)
            .setContentTitle("Copying files…")
            .setContentText("Measuring the transfer")
            .setProgress(0, 0, true) // indeterminate until measured
        notify(context, id, b)
    }

    fun update(id: Int, done: Int, total: Int) {
        // no context here: use the service's own; MainActivity is alive
        // whenever Dart is, so the app context is a safe fallback
        val context = appContext ?: return
        val b = baseBuilder(context)
            .setContentTitle("Copying files…")
        if (total <= 0) {
            b.setContentText("Copying…").setProgress(0, 0, true)
        } else {
            // clamp: a dir's size can shift under the measure (rare, but a
            // >100% bar looks broken)
            val d = done.coerceIn(0, total)
            b.setContentText("${human(d)} of ${human(total)}")
                .setProgress(total, d, false)
        }
        notify(context, id, b)
    }

    fun end(id: Int) {
        val context = appContext ?: return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.cancel(NOTIFICATION_ID_BASE + id)
    }

    private fun baseBuilder(context: Context): Notification.Builder =
        if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }

    private fun human(bytes: Int): String =
        if (bytes >= 1048576) {
            String.format("%.1f MB", bytes / 1048576.0)
        } else if (bytes >= 1024) {
            String.format("%d KB", bytes / 1024)
        } else {
            "$bytes B"
        }

    /// The application context, set once from MainActivity — the notifier
    /// outlives no activity and this is process-wide anyway.
    @Volatile var appContext: Context? = null
}

/// The Android 11+ / legacy storage permission flow for "Internal storage".
/// Every "is it granted" answer comes from the REAL system state — never
/// an assumption: Android 11+ reads isExternalStorageManager(), Android
/// <= 10 reads the actual WRITE_EXTERNAL_STORAGE grant. The UI must never
/// be able to claim a grant that does not exist.
object AndroidStoragePermission {
    /// The REAL grant state. API 30+: All-files-access. API <= 29: the
    /// actual WRITE_EXTERNAL_STORAGE runtime grant (may be revoked any
    /// time from settings — this reads it fresh every call).
    fun hasAllFilesAccess(): Boolean =
        if (Build.VERSION.SDK_INT >= 30) {
            Environment.isExternalStorageManager()
        } else {
            appContext?.let {
                it.checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                    android.content.pm.PackageManager.PERMISSION_GRANTED
            } ?: false
        }

    /// The application context for the <= 29 permission check; set from
    /// MainActivity (process-wide, always alive while the UI is).
    @Volatile var appContext: android.content.Context? = null

    fun request(activity: android.app.Activity, done: (Boolean) -> Unit) {
        if (hasAllFilesAccess()) { done(true); return }
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                val intent = Intent(
                    android.provider.Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                    android.net.Uri.parse("package:" + activity.packageName),
                )
                activity.startActivityForResult(intent, REQ_ALL_FILES)
                pending = done
            } catch (_: Exception) {
                // exotic ROMs without the settings page: the legacy fallback
                try {
                    activity.requestPermissions(arrayOf(android.Manifest.permission.WRITE_EXTERNAL_STORAGE), REQ_LEGACY)
                    pending = done
                } catch (_: Exception) { done(false) }
            }
        } else {
            try {
                activity.requestPermissions(arrayOf(android.Manifest.permission.WRITE_EXTERNAL_STORAGE), REQ_LEGACY)
                pending = done
            } catch (_: Exception) { done(false) }
        }
    }

    var pending: ((Boolean) -> Unit)? = null
    const val REQ_ALL_FILES = 7011
    const val REQ_LEGACY = 7012
}
