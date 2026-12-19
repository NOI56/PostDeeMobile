package com.postdee.postdee_mobile

import android.util.Log
import android.util.LongSparseArray
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.videoplayer.VideoPlayer
import io.flutter.plugins.videoplayer.VideoPlayerPlugin

/**
 * Switches ExoPlayer's scrubbing mode for one `video_player` player while the
 * seller drags a frame strip, a trim handle or the cover slider.
 *
 * Without it every seek of a drag flushes the decoder and decodes again from
 * the keyframe, so the picture behind the finger updated a few times a second
 * (owner, 2026-12-16: "เลื่อนเฟรมไปมา ... ยังดูไม่สมูท"). Scrubbing mode
 * (Media3 1.8+) keeps the decoder running between seeks, skips the audio and
 * speeds the codec up; the Dart side turns it off before the last, exact
 * seek and before playing.
 *
 * `video_player_android` keeps its players in a private map, so it is read
 * by reflection. Every failure answers false and changes nothing: the drag
 * then works as before. `VideoScrubbingTest` fails when an update of the
 * plugin renames what is read here.
 *
 * `decoder` answers which decoder shows a player's clip and what the phone's
 * video chip said when it would not (`DecoderReport`, part of PostDee's patch
 * of the plugin), so the preview can avoid a stutter and report it.
 */
@OptIn(UnstableApi::class)
class VideoScrubbing(private val plugin: () -> Any?) {
    companion object {
        const val CHANNEL = "com.postdee.postdee_mobile/video_scrubbing"
        private const val TAG = "PostDeeScrubbing"

        /** The field of [VideoPlayerPlugin] holding its players by id. */
        internal const val PLAYERS_FIELD = "videoPlayers"

        internal fun playersOf(owner: Any): LongSparseArray<*>? {
            val field = owner.javaClass.getDeclaredField(PLAYERS_FIELD)
            field.isAccessible = true
            return field.get(owner) as? LongSparseArray<*>
        }
    }

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "scrubbing" -> {
                val playerId = call.argument<Number>("playerId")?.toLong()
                val on = call.argument<Boolean>("on")
                if (playerId == null || playerId < 0 || on == null) {
                    result.success(false)
                } else {
                    result.success(switch(playerId, on))
                }
            }
            "decoder" -> {
                val playerId = call.argument<Number>("playerId")?.toLong()
                result.success(playerId?.let(::describeDecoder))
            }
            else -> result.notImplemented()
        }
    }

    private fun switch(playerId: Long, on: Boolean): Boolean = try {
        val player = exoPlayer(playerId)
        if (player == null) {
            false
        } else {
            if (player.isScrubbingModeEnabled != on) {
                player.setScrubbingModeEnabled(on)
            }
            true
        }
    } catch (error: Throwable) {
        Log.w(TAG, "scrubbing mode unavailable", error)
        false
    }

    private fun describeDecoder(playerId: Long): Map<String, Any>? = try {
        videoPlayer(playerId)?.describeDecoder()
    } catch (error: Throwable) {
        Log.w(TAG, "decoder unknown", error)
        null
    }

    private fun exoPlayer(playerId: Long): ExoPlayer? = videoPlayer(playerId)?.exoPlayer

    private fun videoPlayer(playerId: Long): VideoPlayer? {
        val owner = plugin() as? VideoPlayerPlugin ?: return null
        return playersOf(owner)?.get(playerId) as? VideoPlayer
    }
}
