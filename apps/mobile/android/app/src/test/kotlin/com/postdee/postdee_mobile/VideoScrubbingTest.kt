package com.postdee.postdee_mobile

import android.util.LongSparseArray
import androidx.media3.exoplayer.ExoPlayer
import io.flutter.plugins.videoplayer.VideoPlayer
import io.flutter.plugins.videoplayer.VideoPlayerPlugin
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * [VideoScrubbing] reads `video_player_android`'s private player map. These
 * fail when an update of the plugin or of Media3 moves what it reads, so the
 * frame strips do not silently lose scrubbing mode.
 */
class VideoScrubbingTest {
    @Test
    fun thePluginStillKeepsItsPlayersInALongSparseArray() {
        val field = VideoPlayerPlugin::class.java
            .getDeclaredField(VideoScrubbing.PLAYERS_FIELD)
        assertEquals(LongSparseArray::class.java, field.type)
    }

    @Test
    fun eachPlayerStillHandsOutItsExoPlayer() {
        val getter = VideoPlayer::class.java.getMethod("getExoPlayer")
        assertEquals(ExoPlayer::class.java, getter.returnType)
    }

    @Test
    fun exoPlayerStillHasScrubbingMode() {
        ExoPlayer::class.java.getMethod(
            "setScrubbingModeEnabled",
            Boolean::class.javaPrimitiveType,
        )
        ExoPlayer::class.java.getMethod("isScrubbingModeEnabled")
    }
}
