package com.postdee.postdee_mobile

import android.media.metrics.LogSessionId
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.transformer.Codec
import androidx.media3.transformer.EncoderSelector
import androidx.media3.transformer.EncoderUtil

/**
 * Whether Media3 may change the size it asks the H.264 encoder for.
 *
 * Media3's encoder fallback trusts the sizes an encoder lists. Some encoders
 * list only landscape sizes or a 16-pixel grid, so for an upright 1080x1920
 * Media3 quietly picks a smaller size (816x1440 on an OPPO A79 5G and A38,
 * 594x1056 on a Galaxy A10, 592x1056 on a realme C11; Test Lab 2026-12-11).
 * The checks then reject that file and FFmpeg makes it again, after up to
 * 30 s of wasted work, although FFmpeg asks the same encoder for the full
 * size and gets it. So the fallback stays on only when some encoder keeps
 * the exact size; otherwise Media3 asks for the exact size too. An encoder
 * that cannot take it fails at once, and the checks still judge whatever it
 * makes.
 */
@OptIn(UnstableApi::class)
internal object Media3EncoderSize {
    /**
     * True when one of the encoders Media3 would choose from keeps
     * [width] x [height] (as encoded: portrait encoding is on) after
     * Media3's own size adjustment.
     */
    fun keepsExactSize(width: Int, height: Int): Boolean =
        keepsExactSize(width, height, closestSizes(width, height))

    /** [closest]: each encoder's size after Media3's adjustment, null when it has none. */
    fun keepsExactSize(width: Int, height: Int, closest: List<Pair<Int, Int>?>): Boolean =
        closest.any { it == width to height }

    /** [size] rounded up to a codec's [alignment], as a codec that lists a grid takes it. */
    fun alignedUp(size: Int, alignment: Int): Int =
        if (alignment <= 1) size else (size + alignment - 1) / alignment * alignment

    /** Logs (codec sizes only) when [keepsExactSize] turns the picture's fallback off. */
    fun keepsExactSizeLogged(tag: String, width: Int, height: Int): Boolean {
        val keeps = keepsExactSize(width, height)
        if (!keeps) Log.i(tag, "No encoder lists ${width}x$height; asking for it exactly")
        return keeps
    }

    private fun closestSizes(width: Int, height: Int): List<Pair<Int, Int>?> = try {
        // The same list DefaultEncoderFactory chooses from (hardware first).
        EncoderSelector.DEFAULT.selectEncoderInfos(MimeTypes.VIDEO_H264).map { info ->
            try {
                EncoderUtil.getSupportedResolution(info, MimeTypes.VIDEO_H264, width, height)
                    ?.let { it.width to it.height }
            } catch (_: RuntimeException) {
                null
            }
        }
    } catch (_: RuntimeException) {
        emptyList()
    }
}

/**
 * Sound from [audio], pictures from [video], so the size decision above
 * leaves the sound encoder's own fallback as it was.
 */
@OptIn(UnstableApi::class)
internal class SplitEncoderFactory(
    private val audio: Codec.EncoderFactory,
    private val video: Codec.EncoderFactory,
) : Codec.EncoderFactory {
    override fun createForAudioEncoding(format: Format, logSessionId: LogSessionId?): Codec =
        audio.createForAudioEncoding(format, logSessionId)

    override fun createForVideoEncoding(format: Format, logSessionId: LogSessionId?): Codec =
        video.createForVideoEncoding(format, logSessionId)

    override fun audioNeedsEncoding(): Boolean = audio.audioNeedsEncoding()

    override fun videoNeedsEncoding(): Boolean = video.videoNeedsEncoding()
}
