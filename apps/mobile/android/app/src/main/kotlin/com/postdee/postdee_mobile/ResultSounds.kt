package com.postdee.postdee_mobile

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Short result sounds: one ting for success, one low tone when something
 * needs attention. A sound must never crash or block the app, so every
 * failure answers false instead of throwing.
 *
 * Everything here runs on the main thread: MethodChannel calls arrive there,
 * and the pool is created there, so its load-complete callback runs there too.
 */
class ResultSounds(context: Context) {
    companion object {
        const val CHANNEL = "com.postdee.postdee_mobile/result_sounds"
        private const val MAX_STREAMS = 2
        private const val VOLUME = 0.7f
        private const val PRIORITY = 1
    }

    private val appContext = context.applicationContext
    private var pool: SoundPool? = null

    // Sound name ("success" / "failure") to SoundPool sample ID.
    private val sampleIds = HashMap<String, Int>()
    private val loadedSamples = HashSet<Int>()
    private val failedSamples = HashSet<Int>()

    // The latest request that arrived before its sample finished loading.
    private var pendingSampleId: Int? = null

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "play" -> {
                val sound = (call.arguments as? Map<*, *>)?.get("sound") as? String
                result.success(play(sound))
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        try {
            pool?.release()
        } catch (_: RuntimeException) {
            // Nothing left to clean up.
        }
        clear()
    }

    private fun play(sound: String?): Boolean {
        if (sound != "success" && sound != "failure") return false
        return try {
            val soundPool = pool ?: createPool() ?: return false
            val sampleId = sampleIds[sound] ?: return false
            when (sampleId) {
                in failedSamples -> false
                in loadedSamples -> {
                    // A newer sound plays now, so an older queued one is stale.
                    pendingSampleId = null
                    soundPool.play(sampleId, VOLUME, VOLUME, PRIORITY, 0, 1f) != 0
                }
                else -> {
                    pendingSampleId = sampleId
                    true
                }
            }
        } catch (_: RuntimeException) {
            false
        }
    }

    private fun createPool(): SoundPool? {
        // Notification-event usage plays on the notification volume, so the
        // phone's silent / vibrate mode and Do Not Disturb silence it. Audio
        // focus is never requested: music from other apps keeps playing.
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val soundPool = SoundPool.Builder()
            .setMaxStreams(MAX_STREAMS)
            .setAudioAttributes(attributes)
            .build()
        return try {
            // Set before loading so no load-complete event is missed.
            soundPool.setOnLoadCompleteListener(::onLoadComplete)
            pool = soundPool
            loadSample(soundPool, "success", R.raw.post_result_success)
            loadSample(soundPool, "failure", R.raw.post_result_failure)
            soundPool
        } catch (error: RuntimeException) {
            soundPool.release()
            clear()
            throw error
        }
    }

    private fun loadSample(soundPool: SoundPool, sound: String, resId: Int) {
        val sampleId = soundPool.load(appContext, resId, 1)
        // load() answers 0 when the resource could not be opened.
        if (sampleId == 0) return
        sampleIds[sound] = sampleId
    }

    private fun onLoadComplete(soundPool: SoundPool, sampleId: Int, status: Int) {
        // An event from a pool that dispose() already released.
        if (soundPool !== pool) return
        if (status == 0) loadedSamples.add(sampleId) else failedSamples.add(sampleId)
        if (pendingSampleId != sampleId) return
        pendingSampleId = null
        if (status != 0) return
        try {
            soundPool.play(sampleId, VOLUME, VOLUME, PRIORITY, 0, 1f)
        } catch (_: RuntimeException) {
            // A sound is never worth a crash.
        }
    }

    private fun clear() {
        pool = null
        sampleIds.clear()
        loadedSamples.clear()
        failedSamples.clear()
        pendingSampleId = null
    }
}
