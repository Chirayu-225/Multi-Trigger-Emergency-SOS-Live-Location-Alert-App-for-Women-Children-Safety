package com.foxhound.safety

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log

/**
 * Foreground service that keeps the Fox-Hound process (and therefore the Dart
 * accelerometer stream, voice trigger, countdown timer and live tracking) alive
 * while the screen is off or the app is in the background.
 *
 * It does no detection itself; it only:
 *  - shows a low-priority persistent notification (required by Android),
 *  - holds a partial wake lock so sensor events keep arriving with the screen off,
 *  - posts the high-priority "Are you okay?" alert when Dart detects distress,
 *  - counts rapid power-button presses (screen on/off events) for the
 *    locked-phone SOS gesture and reports it through [powerListener].
 */
class GuardService : Service() {

    companion object {
        private const val TAG = "FoxHoundGuard"
        private const val GUARD_CHANNEL = "fh_guard"
        private const val ALERT_CHANNEL = "fh_alert"
        private const val GUARD_ID = 4201
        private const val ALERT_ID = 4202

        // Power-button gesture: 5 screen on/off toggles within 3 seconds.
        private const val POWER_EVENTS_REQUIRED = 5
        private const val POWER_WINDOW_MS = 3000L

        /** Set from Dart via MainActivity ("setPowerTrigger"). */
        @Volatile var powerTriggerEnabled = true

        /** MainActivity installs this to forward the gesture to Dart. */
        @Volatile var powerListener: (() -> Unit)? = null

        /** Returns false (and starts nothing) if neither mic nor location is granted. */
        fun start(ctx: Context): Boolean {
            // Check BEFORE startForegroundService: a service that never calls
            // startForeground() crashes the app on Android 12+.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && foregroundTypes(ctx) == 0) {
                Log.w(TAG, "No microphone/location permission; background protection not started")
                return false
            }
            val intent = Intent(ctx, GuardService::class.java)
            return try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    ctx.startForegroundService(intent)
                } else {
                    ctx.startService(intent)
                }
                true
            } catch (e: Exception) {
                Log.e(TAG, "Could not start guard service", e)
                false
            }
        }

        private fun granted(ctx: Context, permission: String) =
            ctx.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

        /** Only claim service types whose runtime permissions are granted (Android 14 enforces this). */
        fun foregroundTypes(ctx: Context): Int {
            var types = 0
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && granted(ctx, Manifest.permission.RECORD_AUDIO)) {
                types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                (granted(ctx, Manifest.permission.ACCESS_FINE_LOCATION) ||
                    granted(ctx, Manifest.permission.ACCESS_COARSE_LOCATION))
            ) {
                types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
            }
            return types
        }

        fun stop(ctx: Context) {
            ctx.stopService(Intent(ctx, GuardService::class.java))
        }

        private fun ensureChannels(ctx: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = ctx.getSystemService(NotificationManager::class.java) ?: return
            if (nm.getNotificationChannel(GUARD_CHANNEL) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(GUARD_CHANNEL, "Protection status", NotificationManager.IMPORTANCE_LOW).apply {
                        description = "Shown while background protection is running"
                        setShowBadge(false)
                    }
                )
            }
            if (nm.getNotificationChannel(ALERT_CHANNEL) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(ALERT_CHANNEL, "Safety check", NotificationManager.IMPORTANCE_HIGH).apply {
                        description = "Asks if you are okay before an SOS is sent"
                        enableVibration(true)
                        vibrationPattern = longArrayOf(0, 600, 300, 600, 300, 600)
                        lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    }
                )
            }
        }

        @Suppress("DEPRECATION")
        private fun builder(ctx: Context, channel: String): Notification.Builder =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(ctx, channel)
            } else {
                Notification.Builder(ctx)
            }

        private fun activityIntent(ctx: Context, action: String?, requestCode: Int): PendingIntent {
            val intent = Intent(ctx, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                if (action != null) putExtra(MainActivity.EXTRA_ACTION, action)
            }
            return PendingIntent.getActivity(
                ctx, requestCode, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        /** High-priority "Are you okay?" alert with an "I'M SAFE" action. */
        @Suppress("DEPRECATION")
        fun showDistressNotification(ctx: Context, seconds: Int) {
            ensureChannels(ctx)
            val open = activityIntent(ctx, "open", 10)
            val safe = activityIntent(ctx, "safe", 11)
            val b = builder(ctx, ALERT_CHANNEL)
                .setSmallIcon(android.R.drawable.stat_sys_warning)
                .setContentTitle("Are you okay?")
                .setContentText("SOS will be sent in $seconds s. Tap to respond.")
                .setCategory(Notification.CATEGORY_ALARM)
                .setContentIntent(open)
                .setFullScreenIntent(open, true)
                .setAutoCancel(true)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .addAction(Notification.Action.Builder(null, "I'M SAFE", safe).build())
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                b.setPriority(Notification.PRIORITY_MAX)
                b.setVibrate(longArrayOf(0, 600, 300, 600, 300, 600))
            }
            try {
                ctx.getSystemService(NotificationManager::class.java)?.notify(ALERT_ID, b.build())
            } catch (e: Exception) {
                Log.e(TAG, "Could not post distress notification", e)
            }
        }

        fun cancelDistressNotification(ctx: Context) {
            ctx.getSystemService(NotificationManager::class.java)?.cancel(ALERT_ID)
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private val screenToggles = ArrayDeque<Long>()
    private var screenReceiverRegistered = false

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (!powerTriggerEnabled) return
            if (intent.action != Intent.ACTION_SCREEN_ON && intent.action != Intent.ACTION_SCREEN_OFF) return
            val now = System.currentTimeMillis()
            screenToggles.addLast(now)
            while (screenToggles.isNotEmpty() && now - screenToggles.first() > POWER_WINDOW_MS) {
                screenToggles.removeFirst()
            }
            if (screenToggles.size >= POWER_EVENTS_REQUIRED) {
                screenToggles.clear()
                Log.i(TAG, "Power-button SOS gesture detected")
                powerListener?.invoke()
            }
        }
    }

    private fun registerScreenReceiver() {
        if (screenReceiverRegistered) return
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(screenReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(screenReceiver, filter)
            }
            screenReceiverRegistered = true
        } catch (e: Exception) {
            Log.e(TAG, "Could not register screen receiver", e)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureChannels(this)
        val notification = builder(this, GUARD_CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_idle_lock)
            .setContentTitle("Protection active")
            .setContentText("Motion and voice detection are running")
            .setContentIntent(activityIntent(this, null, 12))
            .setOngoing(true)
            .build()

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                // types is never 0 here: start() refuses to launch without a permission.
                val types = foregroundTypes(this)
                startForeground(GUARD_ID, notification, if (types != 0) types else ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
            } else {
                startForeground(GUARD_ID, notification)
            }
        } catch (e: Exception) {
            // e.g. ForegroundServiceStartNotAllowedException / SecurityException
            Log.e(TAG, "startForeground failed", e)
            stopSelf()
            return START_NOT_STICKY
        }

        if (wakeLock == null) {
            val pm = getSystemService(POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "FoxHound:guard").apply {
                setReferenceCounted(false)
                acquire(12 * 60 * 60 * 1000L)
            }
        }
        registerScreenReceiver()
        // If Android kills us, don't restart: the Dart side that does detection is gone too.
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        if (screenReceiverRegistered) {
            try { unregisterReceiver(screenReceiver) } catch (_: Exception) {}
            screenReceiverRegistered = false
        }
        try { wakeLock?.release() } catch (_: Exception) {}
        wakeLock = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        super.onDestroy()
    }
}
