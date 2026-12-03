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
    const val ID = "postdee_updates"

    fun ensure(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            val manager =
                context.getSystemService(NotificationManager::class.java) ?: return
            // Same importance as Firebase's fallback channel: sound, no
            // pop-up. Creating an existing channel only refreshes its name
            // and description (after the phone's language changes); the
            // member's own settings for it stay as they are.
            val channel = NotificationChannel(
                ID,
                context.getString(R.string.push_channel_name),
                NotificationManager.IMPORTANCE_DEFAULT,
            )
            channel.description = context.getString(R.string.push_channel_description)
            manager.createNotificationChannel(channel)
        } catch (_: RuntimeException) {
            // Optional: Firebase falls back to its own channel.
        }
    }
}
