package com.postdee.postdee_mobile

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build

/**
 * The channel PostDee's push notifications use: post results, team replies
 * and account notices. AndroidManifest.xml names it as Firebase Messaging's
 * default channel. Until the app has opened once and made it, Firebase keeps
 * using its own fallback channel ("Miscellaneous"), so no push is lost.
 */
object PushNotificationChannel {
    /**
     * High importance (owner request 2026-12-06): a post result pops up at
     * the top of the screen while the member is in another app, instead of
     * only adding an icon to the status bar.
     */
    const val ID = "postdee_alerts"

    /**
     * The channel builds from 2026-12-03 made at default importance (sound,
     * no pop-up). Android never lets an app raise a channel's importance, so
     * the pop-up needs [ID]; this one is removed once [ID] exists, so the
     * phone's settings list PostDee's notifications once.
     */
    const val LEGACY_ID = "postdee_updates"

    fun ensure(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            val manager =
                context.getSystemService(NotificationManager::class.java) ?: return
            val legacy = manager.getNotificationChannel(LEGACY_ID)
            // Creating an existing channel only refreshes its name and
            // description (after the phone's language changes); the
            // member's own settings for it stay as they are.
            val channel = NotificationChannel(
                ID,
                context.getString(R.string.push_channel_name),
                importanceFor(
                    hasChannel = manager.getNotificationChannel(ID) != null,
                    legacyImportance = legacy?.importance,
                ),
            )
            channel.description = context.getString(R.string.push_channel_description)
            manager.createNotificationChannel(channel)
            if (legacy != null) manager.deleteNotificationChannel(LEGACY_ID)
        } catch (_: RuntimeException) {
            // Optional: Firebase falls back to its own channel.
        }
    }

    /**
     * High, unless the member had silenced or blocked the old channel: then
     * the new one starts the same way. Asking for high again on an existing
     * channel never changes it, because Android only lets an app lower the
     * importance of a channel the member has not touched.
     */
    private fun importanceFor(hasChannel: Boolean, legacyImportance: Int?): Int =
        if (!hasChannel && legacyImportance != null &&
            legacyImportance < NotificationManager.IMPORTANCE_DEFAULT
        ) {
            legacyImportance
        } else {
            NotificationManager.IMPORTANCE_HIGH
        }
}
