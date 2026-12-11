package com.postdee.postdee_mobile

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Keeps PostDee running while a post is prepared and sent, so the member can
 * switch to another app or turn the screen off (owner decision 2026-12-11).
 *
 * The work itself stays in Dart (publish_flow_screen.dart): this service only
 * shows a notification with the send's progress and holds a partial wake
 * lock. Together they tell Android the member started this work and is
 * waiting for it; without them Android, and HyperOS especially, may pause or
 * stop PostDee in the background and the upload stalls.
 *
 * It never restarts itself. If the app process dies, the Dart work died with
 * it: the saved draft and its request ID let the member send again without a
 * second post or a second charge. Google Play's foreground service form
 * declares this service as "dataSync", use case "Network transfer: upload"
 * (docs/PLAY_STORE_LISTING.md).
 */
class BackgroundSendService : Service() {
    companion object {
        const val CHANNEL = "com.postdee.postdee_mobile/background_send"

        /** The quiet channel the sending notification uses. */
        private const val SENDING_CHANNEL_ID = "postdee_sending"
        private const val SENDING_ID = 0x5E4D
        private const val NOTICE_ID = 0x5E4E
        private const val ACTION_START = "com.postdee.postdee_mobile.background_send.START"
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"
        private const val EXTRA_PERCENT = "percent"
        private const val WAKE_LOCK_TAG = "PostDee:background_send"

        /**
         * The longest one send may hold the phone awake. A send normally ends
         * in minutes; this only bounds a stop that never arrives.
         */
        private const val MAX_HOLD_MS = 2L * 60 * 60 * 1000

        /**
         * Stops the service when Dart has said nothing for this long, for
         * example after the Flutter engine went away without a stop.
         */
        private const val SILENCE_LIMIT_MS = 30L * 60 * 1000

        // Read and written on the main thread only: the channel handler and
        // the service callbacks both run there. Cleared when the service
        // ends, so it never outlives it.
        @SuppressLint("StaticFieldLeak")
        private var running: BackgroundSendService? = null
        private var stopRequested = false
        private var lastContent: Content? = null

        /** The channel handler MainActivity registers for [CHANNEL]. */
        fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
            when (call.method) {
                "start" -> result.success(start(context, Content.from(call)))
                "update" -> {
                    update(context, Content.from(call))
                    result.success(null)
                }
                "stop" -> {
                    stop(context)
                    Notice.from(call)?.let { postNotice(context, it) }
                    result.success(null)
                }
                "clearNotice" -> {
                    cancelNotice(context)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        /** Removes the sending notification; MainActivity calls it when the engine ends. */
        fun stop(context: Context) {
            stopRequested = true
            lastContent = null
            if (running != null) {
                context.stopService(Intent(context, BackgroundSendService::class.java))
            }
        }

        private fun start(context: Context, content: Content): Boolean {
            cancelNotice(context)
            stopRequested = false
            lastContent = content
            return try {
                ContextCompat.startForegroundService(
                    context,
                    Intent(context, BackgroundSendService::class.java)
                        .setAction(ACTION_START)
                        .putExtra(EXTRA_TITLE, content.title)
                        .putExtra(EXTRA_TEXT, content.text)
                        .putExtra(EXTRA_PERCENT, content.percent ?: -1),
                )
                true
            } catch (_: RuntimeException) {
                // Android 12+ refuses a start from the background, and a
                // phone may refuse it for other reasons: the send goes on
                // with the app open, as before.
                lastContent = null
                false
            }
        }

        private fun update(context: Context, content: Content) {
            val service = running ?: return
            lastContent = content
            service.show(content)
            service.keepAlive()
        }

        private fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            try {
                val manager =
                    context.getSystemService(NotificationManager::class.java) ?: return
                // Low: shown in the shade without sound or a pop-up.
                // Creating it again only refreshes its name after the phone's
                // language changes; the member's own settings stay.
                val channel = NotificationChannel(
                    SENDING_CHANNEL_ID,
                    context.getString(R.string.send_channel_name),
                    NotificationManager.IMPORTANCE_LOW,
                )
                channel.description = context.getString(R.string.send_channel_description)
                channel.setShowBadge(false)
                manager.createNotificationChannel(channel)
            } catch (_: RuntimeException) {
                // Without the channel the notification may not show; the
                // send itself goes on.
            }
        }

        /** Opens PostDee where the member left it, like its launcher icon. */
        private fun openApp(context: Context): PendingIntent? {
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?: return null
            launch.addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED,
            )
            return PendingIntent.getActivity(
                context,
                0,
                launch,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }

        private fun buildSending(context: Context, content: Content): Notification {
            ensureChannel(context)
            val percent = content.percent
            return NotificationCompat.Builder(context, SENDING_CHANNEL_ID)
                .setSmallIcon(android.R.drawable.stat_sys_upload)
                .setContentTitle(content.title)
                .setContentText(if (percent == null) content.text else "${content.text} · $percent%")
                .setProgress(100, percent ?: 0, percent == null)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                .setShowWhen(false)
                .setCategory(NotificationCompat.CATEGORY_PROGRESS)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
                .setContentIntent(openApp(context))
                .build()
        }

        @SuppressLint("MissingPermission")
        private fun postNotice(context: Context, notice: Notice) {
            try {
                // A failed or stopped send pops up on PostDee's alert channel
                // (PushNotificationChannel.kt): the member has to act. A
                // received post stays quiet; its result push follows.
                val channel = if (notice.needsAttention) {
                    PushNotificationChannel.ensure(context)
                    PushNotificationChannel.ID
                } else {
                    ensureChannel(context)
                    SENDING_CHANNEL_ID
                }
                val notification = NotificationCompat.Builder(context, channel)
                    .setSmallIcon(
                        if (notice.needsAttention) {
                            android.R.drawable.stat_notify_error
                        } else {
                            android.R.drawable.stat_sys_upload_done
                        },
                    )
                    .setContentTitle(notice.title)
                    .setContentText(notice.text)
                    .setStyle(NotificationCompat.BigTextStyle().bigText(notice.text))
                    .setAutoCancel(true)
                    .setCategory(
                        if (notice.needsAttention) {
                            NotificationCompat.CATEGORY_ERROR
                        } else {
                            NotificationCompat.CATEGORY_STATUS
                        },
                    )
                    .setContentIntent(openApp(context))
                    .build()
                val manager = context.getSystemService(NotificationManager::class.java) ?: return
                // Without the notification permission Android drops it.
                manager.notify(NOTICE_ID, notification)
            } catch (_: RuntimeException) {
                // Optional: the app shows how the send went when opened.
            }
        }

        private fun cancelNotice(context: Context) {
            try {
                context.getSystemService(NotificationManager::class.java)?.cancel(NOTICE_ID)
            } catch (_: RuntimeException) {
            }
        }
    }

    /** What the sending notification shows; texts come from Dart, already translated. */
    data class Content(val title: String, val text: String, val percent: Int?) {
        companion object {
            fun from(call: MethodCall): Content = of(
                call.argument<String>("title"),
                call.argument<String>("text"),
                call.argument<Int>("percent"),
            )

            fun of(title: String?, text: String?, percent: Int?): Content = Content(
                title = title.orEmpty(),
                text = text.orEmpty(),
                percent = percent?.takeIf { it >= 0 }?.coerceAtMost(100),
            )
        }
    }

    /** The one-off notification left when a send ends while the member is away. */
    data class Notice(val title: String, val text: String, val needsAttention: Boolean) {
        companion object {
            fun from(call: MethodCall): Notice? = of(
                call.argument<String>("noticeTitle"),
                call.argument<String>("noticeText"),
                call.argument<Boolean>("noticeNeedsAttention"),
            )

            fun of(title: String?, text: String?, needsAttention: Boolean?): Notice? =
                if (title.isNullOrBlank()) {
                    null
                } else {
                    Notice(title, text.orEmpty(), needsAttention == true)
                }
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private val handler = Handler(Looper.getMainLooper())
    private val silenceStop = Runnable { stopSelfNow() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val content = lastContent ?: Content.of(
            intent?.getStringExtra(EXTRA_TITLE),
            intent?.getStringExtra(EXTRA_TEXT),
            intent?.getIntExtra(EXTRA_PERCENT, -1),
        )
        try {
            // Every startForegroundService must reach startForeground, even
            // when a stop came first, or Android ends the app.
            ServiceCompat.startForeground(
                this,
                SENDING_ID,
                buildSending(this, content),
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                } else {
                    0
                },
            )
        } catch (_: RuntimeException) {
            // Refused (Android 15's daily dataSync time is used up, for
            // example): the send goes on as an ordinary app.
            stopSelfNow()
            return START_NOT_STICKY
        }
        if (stopRequested) {
            stopSelfNow()
            return START_NOT_STICKY
        }
        running = this
        holdWakeLock()
        keepAlive()
        return START_NOT_STICKY
    }

    /**
     * Android 15+: dataSync may run 6 hours in 24 (the count restarts when
     * PostDee comes to the front). Past that the service must stop at once.
     */
    override fun onTimeout(startId: Int, fgsType: Int) {
        stopSelfNow()
    }

    override fun onDestroy() {
        handler.removeCallbacks(silenceStop)
        releaseWakeLock()
        if (running === this) running = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    @SuppressLint("MissingPermission")
    private fun show(content: Content) {
        try {
            // Same id as the foreground notification, so it is replaced.
            getSystemService(NotificationManager::class.java)
                ?.notify(SENDING_ID, buildSending(this, content))
        } catch (_: RuntimeException) {
        }
    }

    private fun keepAlive() {
        handler.removeCallbacks(silenceStop)
        handler.postDelayed(silenceStop, SILENCE_LIMIT_MS)
    }

    private fun holdWakeLock() {
        if (wakeLock?.isHeld == true) return
        try {
            val power = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKE_LOCK_TAG).apply {
                setReferenceCounted(false)
                acquire(MAX_HOLD_MS)
            }
        } catch (_: RuntimeException) {
            // The notification alone still keeps PostDee from being stopped.
        }
    }

    private fun releaseWakeLock() {
        try {
            wakeLock?.takeIf { it.isHeld }?.release()
        } catch (_: RuntimeException) {
        }
        wakeLock = null
    }

    private fun stopSelfNow() {
        handler.removeCallbacks(silenceStop)
        releaseWakeLock()
        if (running === this) running = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }
}
