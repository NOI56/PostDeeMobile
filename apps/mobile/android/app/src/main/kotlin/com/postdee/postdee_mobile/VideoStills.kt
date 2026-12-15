package com.postdee.postdee_mobile

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.inspector.FrameExtractor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executor
import java.util.concurrent.Executors

/**
 * Small stills for the frame strips (cover picker, clip editor, clip split,
 * trim) and the crop screen, read with Media3's FrameExtractor (owner,
 * 2026-12-16: the strips filled slowly on every screen with a slider).
 *
 * FFmpeg started a fresh run for every still and decoded on one CPU thread,
 * which cost 0.4-3 s a still on real phones (docs/DEVICE_BENCHMARK.md). The
 * extractor keeps the clip open between stills, decodes with the phone's
 * software decoders (Media3's default for it, so the preview player keeps
 * the hardware decoder), takes the nearest key frame within the request's
 * tolerance instead of decoding up to the exact time, and scales and crops
 * each still on the GPU. Media3 also turns non-square pixels square and
 * applies the clip's rotation, as the FFmpeg stills do.
 *
 * Every failure answers null; Flutter then reads that still with FFmpeg as
 * before (video_strip_stills.dart).
 */
@OptIn(UnstableApi::class)
class VideoStills(context: Context) {
    companion object {
        const val CHANNEL = "com.postdee.postdee_mobile/video_stills"
        private const val TAG = "PostDeeVideoStills"

        // Extractors close after this long without a request, so Media3
        // releases its player and decoder when the screen is gone.
        private const val IDLE_CLOSE_MS = 15_000L
        private const val MAX_EXTRACTORS = 4
        private const val JPEG_QUALITY = 85
    }

    private val appContext = context.applicationContext
    private val main = Handler(Looper.getMainLooper())

    // JPEG encoding off the main thread, one still at a time.
    private val encoder: ExecutorService = Executors.newSingleThreadExecutor()
    private val direct = Executor { it.run() }

    // Main thread only. The newest is last.
    private val extractors = LinkedHashMap<StillRequest.Key, FrameExtractor>()
    private val closeIdle = Runnable { closeAll() }
    private var disposed = false

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "still" -> still(call, result)
            "release" -> {
                closeAll()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun still(call: MethodCall, result: MethodChannel.Result) {
        val request = StillRequest.parse(call.arguments)
        if (request == null) {
            result.error("bad_args", "path, timeMs, width and height are required", null)
            return
        }
        val file = File(request.path)
        if (disposed || !file.isFile) {
            result.success(null)
            return
        }
        val future = try {
            extractorFor(request, file).getFrame(request.timeMs)
        } catch (error: Exception) {
            Log.w(TAG, "No still reader for a clip", error)
            result.success(null)
            return
        }
        main.removeCallbacks(closeIdle)
        main.postDelayed(closeIdle, IDLE_CLOSE_MS)
        future.addListener({
            val bitmap = try {
                future.get().bitmap
            } catch (error: Exception) {
                Log.w(TAG, "No still at ${request.timeMs} ms", error)
                null
            }
            if (bitmap == null) {
                reply(result, null)
                return@addListener
            }
            try {
                encoder.execute {
                    val bytes = try {
                        jpeg(bitmap, request.width, request.height)
                    } catch (_: Exception) {
                        null
                    } catch (_: OutOfMemoryError) {
                        null
                    }
                    reply(result, bytes)
                }
            } catch (_: Exception) {
                // Shut down with the activity.
                reply(result, null)
            }
        }, direct)
    }

    private fun extractorFor(request: StillRequest, file: File): FrameExtractor {
        val key = request.key(file.lastModified(), file.length())
        extractors.remove(key)?.let {
            extractors[key] = it
            return it
        }
        val (gpuWidth, gpuHeight) = StillRequest.gpuSize(request.width, request.height)
        val extractor = FrameExtractor.Builder(appContext, MediaItem.fromUri(Uri.fromFile(file)))
            .setMediaCodecSelector(
                if (request.hardware) MediaCodecSelector.DEFAULT else MediaCodecSelector.PREFER_SOFTWARE,
            )
            .setSeekParameters(
                if (request.toleranceMs > 0) {
                    val toleranceUs = request.toleranceMs * 1000
                    SeekParameters(toleranceUs, toleranceUs)
                } else {
                    SeekParameters.EXACT
                },
            )
            // Scaled to fill and cut to the still's shape, like FFmpeg's
            // scale-then-crop; a few times larger than the still so the
            // halving below keeps it sharp without shimmer.
            .setEffects(
                listOf(
                    Presentation.createForWidthAndHeight(
                        gpuWidth,
                        gpuHeight,
                        Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP,
                    ),
                ),
            )
            .build()
        extractors[key] = extractor
        while (extractors.size > MAX_EXTRACTORS) {
            val oldest = extractors.keys.first()
            extractors.remove(oldest)?.close()
        }
        return extractor
    }

    /** The still as a JPEG of exactly [width] x [height]. */
    private fun jpeg(frame: Bitmap, width: Int, height: Int): ByteArray {
        var current = frame
        try {
            for ((stepWidth, stepHeight) in StillRequest.halvingSteps(
                current.width,
                current.height,
                width,
                height,
            )) {
                val next = Bitmap.createScaledBitmap(current, stepWidth, stepHeight, true)
                // The extractor may hand the same frame out twice; only the
                // copies made here are recycled.
                if (current !== frame && next !== current) current.recycle()
                current = next
            }
            val out = ByteArrayOutputStream()
            if (!current.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, out)) {
                throw IllegalStateException("JPEG encoding failed")
            }
            return out.toByteArray()
        } finally {
            if (current !== frame) current.recycle()
        }
    }

    private fun reply(result: MethodChannel.Result, bytes: ByteArray?) {
        main.post {
            try {
                result.success(bytes)
            } catch (_: RuntimeException) {
                // The Flutter engine may already be gone.
            }
        }
    }

    private fun closeAll() {
        main.removeCallbacks(closeIdle)
        for (extractor in extractors.values) {
            try {
                extractor.close()
            } catch (error: Exception) {
                Log.w(TAG, "Closing a still reader failed", error)
            }
        }
        extractors.clear()
    }

    fun dispose() {
        disposed = true
        closeAll()
        encoder.shutdownNow()
    }
}

/** One still asked for by Flutter. Plain Kotlin, so unit tests can run it. */
data class StillRequest(
    val path: String,
    val timeMs: Long,
    val width: Int,
    val height: Int,
    val toleranceMs: Long,
    /** The phone's hardware decoders first instead of its software ones. */
    val hardware: Boolean = false,
) {
    /** Stills of one clip file, size, tolerance and decoder share an extractor. */
    data class Key(
        val path: String,
        val modified: Long,
        val length: Long,
        val width: Int,
        val height: Int,
        val toleranceMs: Long,
        val hardware: Boolean,
    )

    fun key(modified: Long, length: Long) =
        Key(path, modified, length, width, height, toleranceMs, hardware)

    companion object {
        const val MAX_EDGE = 2048
        private const val MAX_TIME_MS = 86_400_000L

        /** The GPU's output stays at most this long, before halving. */
        const val MAX_GPU_EDGE = 1024

        fun parse(arguments: Any?): StillRequest? {
            val map = arguments as? Map<*, *> ?: return null
            val path = map["path"] as? String ?: return null
            // An absolute path on the phone; never a URL or a relative path.
            if (!path.startsWith("/") || path.contains('\u0000')) return null
            val timeMs = (map["timeMs"] as? Number)?.toLong() ?: return null
            val width = (map["width"] as? Number)?.toInt() ?: return null
            val height = (map["height"] as? Number)?.toInt() ?: return null
            val toleranceMs = (map["toleranceMs"] as? Number)?.toLong() ?: 0L
            val hardware = map["hardware"] as? Boolean ?: false
            if (timeMs !in 0..MAX_TIME_MS ||
                width !in 2..MAX_EDGE ||
                height !in 2..MAX_EDGE ||
                toleranceMs !in 0..MAX_TIME_MS
            ) {
                return null
            }
            return StillRequest(path, timeMs, width, height, toleranceMs, hardware)
        }

        /**
         * The size the GPU draws: the still doubled as often as fits in
         * [MAX_GPU_EDGE], so one GPU pass never shrinks a phone clip by much
         * more than half and the rest is done by exact halvings.
         */
        fun gpuSize(width: Int, height: Int): Pair<Int, Int> {
            var gpuWidth = width
            var gpuHeight = height
            while (maxOf(gpuWidth, gpuHeight) * 2 <= MAX_GPU_EDGE) {
                gpuWidth *= 2
                gpuHeight *= 2
            }
            return gpuWidth to gpuHeight
        }

        /**
         * Sizes from [fromWidth] x [fromHeight] down to [toWidth] x
         * [toHeight]: halvings while both sides stay at least the target,
         * then the target itself when it differs. Empty when the sizes match.
         */
        fun halvingSteps(
            fromWidth: Int,
            fromHeight: Int,
            toWidth: Int,
            toHeight: Int,
        ): List<Pair<Int, Int>> {
            val steps = mutableListOf<Pair<Int, Int>>()
            var width = fromWidth
            var height = fromHeight
            while (width / 2 >= toWidth && height / 2 >= toHeight) {
                width /= 2
                height /= 2
                steps += width to height
            }
            if (width != toWidth || height != toHeight) steps += toWidth to toHeight
            return steps
        }
    }
}
