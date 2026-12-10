package com.postdee.postdee_mobile

import android.app.Application
import android.util.Log
import com.tiktok.TikTokBusinessSdk
import com.tiktok.appevents.base.TTBaseEvent
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * TikTok App Events SDK, so TikTok Ads Manager can tell which of PostDee's
 * TikTok ads led to an install, a sign-up or a purchase
 * (core/monitoring/postdee_ad_measurement.dart decides when it runs).
 *
 * Flutter calls "start" only in a store build that has a TikTok App ID and its
 * App Secret, and only after a signed-in member passed the 18+ confirmation,
 * so nothing reaches TikTok before that. The SDK then logs install, launch and second-day
 * retention by itself; Flutter adds "Registration" and "Purchase".
 *
 * Requested off: automatic in-app purchase tracking (it would read Google Play
 * purchase history), automatic screen and tap tracking ("enhanced data
 * postback") and the SDK's own health metrics. TikTok's server has the last
 * word on the first two, so the privacy policy describes what the SDK can do.
 * PostDee never calls identify(): no name, email, phone or account id is sent.
 *
 * TikTok Events Manager's test mode can make the SDK attach a picture of the
 * screen to each event. Flutter draws on a SurfaceView that this capture does
 * not read, and the owner must not leave test mode on for the store app.
 */
class TikTokAdMeasurement(private val application: Application) {
    companion object {
        const val CHANNEL = "com.postdee.postdee_mobile/ad_measurement"
        private const val TAG = "PostDeeAdMeasurement"

        // TikTok App IDs are digits; the SDK accepts several, comma separated.
        private val TIKTOK_APP_ID = Regex("^\\d{1,32}(,\\d{1,32}){0,4}$")

        // The App Secret Events Manager shows once when the app is added; the
        // SDK signs every event upload with it (X-TT-Signature).
        private val TIKTOK_APP_SECRET = Regex("^[A-Za-z0-9_-]{16,128}$")

        // Only the events Flutter is meant to send; anything else is dropped.
        private val EVENT_NAMES = setOf("Registration", "Purchase")
        private val PROPERTY_KEYS = setOf("value", "currency", "content_id", "content_type")

        // The SDK is one per process; the Flutter engine may be created again.
        @Volatile
        private var started = false
    }

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> result.success(
                start(call.argument<String>("tiktokAppId"), call.argument<String>("tiktokAppSecret")),
            )
            "track" -> result.success(
                track(call.argument<String>("name"), call.argument<Map<String, Any?>>("properties")),
            )
            else -> result.notImplemented()
        }
    }

    private fun start(tiktokAppId: String?, tiktokAppSecret: String?): Boolean {
        if (started) return true
        val id = tiktokAppId?.trim().orEmpty()
        val secret = tiktokAppSecret?.trim().orEmpty()
        if (!TIKTOK_APP_ID.matches(id) || !TIKTOK_APP_SECRET.matches(secret)) return false
        return try {
            val config = TikTokBusinessSdk.TTConfig(application, secret)
                .setAppId(application.packageName)
                .setTTAppId(id)
                .disableAutoIapTrack()
                .disableAutoEnhancedDataPostbackEvent()
                .disableMonitor()
            // The answer arrives after TikTok's configuration request, which
            // may never come back offline; Flutter does not wait for it.
            TikTokBusinessSdk.initializeSdk(config, object : TikTokBusinessSdk.TTInitCallback {
                override fun success() = Unit

                override fun fail(code: Int, msg: String?) {
                    Log.w(TAG, "TikTok SDK did not start ($code)")
                }
            })
            started = true
            true
        } catch (error: Throwable) {
            Log.w(TAG, "TikTok SDK could not start", error)
            false
        }
    }

    private fun track(name: String?, properties: Map<String, Any?>?): Boolean {
        if (!started || name == null || name !in EVENT_NAMES) return false
        return try {
            val builder = TTBaseEvent.newBuilder(name)
            properties?.forEach { (key, value) ->
                if (key !in PROPERTY_KEYS) return@forEach
                when (value) {
                    is String -> builder.addProperty(key, value.take(64))
                    is Double -> if (value.isFinite()) builder.addProperty(key, value)
                    is Int -> builder.addProperty(key, value)
                    is Long -> builder.addProperty(key, value)
                }
            }
            TikTokBusinessSdk.trackTTEvent(builder.build())
            true
        } catch (error: Throwable) {
            Log.w(TAG, "TikTok event was not recorded", error)
            false
        }
    }
}
