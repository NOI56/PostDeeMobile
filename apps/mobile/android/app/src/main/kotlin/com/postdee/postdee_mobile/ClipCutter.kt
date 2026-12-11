package com.postdee.postdee_mobile

import android.content.Context
import android.net.Uri
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.FrameDropEffect
import androidx.media3.effect.Presentation
import androidx.media3.transformer.AudioEncoderSettings
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Cuts one part of a clip with Media3 Transformer, on the phone's own video
 * hardware instead of FFmpeg.
 *
 * "copy" re-encodes only the frames from the cut to the next keyframe and
 * copies the rest of the source unchanged (trim optimization). "transcode"
 * decodes, scales on the GPU and encodes the whole part as H.264/AAC.
 *
 * Flutter checks every output file itself and falls back to FFmpeg on any
 * failure, so this class never throws back to Flutter: each `cut` call is
 * answered exactly once, with a success or failure map.
 *
 * Everything here runs on the main thread: MethodChannel calls arrive there,
 * and each Transformer is built there, so its listener runs there too.
 */
@OptIn(UnstableApi::class)
class ClipCutter(context: Context) {
    companion object {
        const val CHANNEL = "com.postdee.postdee_mobile/clip_cutter"
        private const val TAG = "PostDeeClipCutter"
    }

    private class Job(
        val id: String,
        val output: File,
        val sensitiveText: List<String>,
        private var result: MethodChannel.Result?,
    ) {
        var transformer: Transformer? = null
        private val answered = AtomicBoolean(false)

        val isAnswered: Boolean get() = answered.get()

        /** True for the one caller allowed to answer this job's `cut` call. */
        fun claimAnswer(): Boolean = answered.compareAndSet(false, true)

        fun takeResult(): MethodChannel.Result? = result.also { result = null }
    }

    private val appContext = context.applicationContext
    private val jobs = LinkedHashMap<String, Job>()

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(true)
            "cut" -> cut(call.arguments, result)
            "progress" -> result.success(progress(jobIdOf(call.arguments)))
            "cancel" -> {
                jobIdOf(call.arguments)?.let { jobs[it] }?.let(::cancelJob)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Stops every running cut and answers each one as cancelled. */
    fun cancelAll() {
        jobs.values.toList().forEach(::cancelJob)
    }

    private fun jobIdOf(arguments: Any?): String? = (arguments as? Map<*, *>)?.get("id") as? String

    private fun cut(arguments: Any?, result: MethodChannel.Result) {
        val request = try {
            ClipCutRequest.parse(arguments)
        } catch (error: ClipCutRequest.InvalidException) {
            result.error("bad_args", error.message, null)
            return
        }
        if (jobs.containsKey(request.id)) {
            result.error("bad_args", "id is already running", null)
            return
        }
        val output = File(request.outputPath)
        if (jobs.values.any { it.output.path == output.path }) {
            result.error("bad_args", "outputPath is already being written", null)
            return
        }

        val input = File(request.inputPath)
        val sensitiveText = listOf(
            request.inputPath,
            request.outputPath,
            Uri.fromFile(input).toString(),
            input.name,
            output.name,
        )
        val job = Job(request.id, output, sensitiveText, result)
        jobs[request.id] = job
        try {
            val transformer = buildTransformer(request, job)
            job.transformer = transformer
            transformer.start(editedMediaItem(request, input), request.outputPath)
        } catch (error: Throwable) {
            if (error is VirtualMachineError) throw error
            Log.w(TAG, "A clip cut could not start (${error.javaClass.simpleName})")
            Log.d(TAG, "Clip cut start failure", error)
            finish(
                job,
                failure("start_failed", ClipCutText.safeMessage(error, job.sensitiveText)),
                deleteOutput = true,
                stopTransformer = true,
            )
        }
    }

    private fun buildTransformer(request: ClipCutRequest, job: Job): Transformer {
        val transcode = request.transcode
        fun encoders(enableFallback: Boolean): DefaultEncoderFactory {
            val factory = DefaultEncoderFactory.Builder(appContext)
                .setRequestedVideoEncoderSettings(
                    VideoEncoderSettings.Builder().setBitrate(request.videoBitrate).build(),
                )
                .setEnableFallback(enableFallback)
            if (transcode != null) {
                factory.setRequestedAudioEncoderSettings(
                    AudioEncoderSettings.Builder().setBitrate(transcode.audioBitrate).build(),
                )
            }
            return factory.build()
        }
        // A transcoded part's size is known: Media3 may adjust it only when an
        // encoder keeps it (see Media3EncoderSize). Copy mode keeps the
        // source's size, unknown here, and its fallback as before.
        val encoderFactory = if (
            transcode != null &&
            !Media3EncoderSize.keepsExactSizeLogged(TAG, transcode.width, transcode.height)
        ) {
            SplitEncoderFactory(audio = encoders(true), video = encoders(false))
        } else {
            encoders(true)
        }
        val builder = Transformer.Builder(appContext)
            .setEncoderFactory(encoderFactory)
            // No export metrics to the platform's media metrics service.
            .setUsePlatformDiagnostics(false)
            // Encode portrait frames upright, as FFmpeg parts are, rather than
            // landscape with a rotation tag. Copy mode needs it too: when
            // Media3 abandons the trim optimization it encodes the whole part
            // (seen on a POCO M6 Pro: a sideways part that failed the checks).
            .setPortraitEncodingEnabled(true)
            .addListener(listenerFor(job))
        if (transcode == null) {
            // MP4 edit-list trimming stays off: players may ignore the hidden
            // pre-roll, and the hidden frames would stay in the file.
            builder.experimentalSetTrimOptimizationEnabled(true)
        } else {
            builder
                .setVideoMimeType(MimeTypes.VIDEO_H264)
                .setAudioMimeType(MimeTypes.AUDIO_AAC)
        }
        return builder.build()
    }

    private fun editedMediaItem(request: ClipCutRequest, input: File): EditedMediaItem {
        val mediaItem = MediaItem.Builder()
            .setUri(Uri.fromFile(input))
            .setClippingConfiguration(
                MediaItem.ClippingConfiguration.Builder()
                    .setStartPositionUs(request.startUs)
                    .setEndPositionUs(request.endUs)
                    .build(),
            )
            .build()
        val transcode = request.transcode
            ?: return EditedMediaItem.Builder(mediaItem).build()
        // Transformer applies the source's rotation itself, so the size here
        // is the upright one. Frames are dropped before they are scaled.
        val videoEffects = buildList<Effect> {
            if (transcode.dropFrames) {
                add(FrameDropEffect.createDefaultFrameDropEffect(transcode.frameRate.toFloat()))
            }
            add(
                Presentation.createForWidthAndHeight(
                    transcode.width,
                    transcode.height,
                    Presentation.LAYOUT_SCALE_TO_FIT,
                ),
            )
        }
        return EditedMediaItem.Builder(mediaItem)
            .setEffects(Effects(listOf(), videoEffects))
            .build()
    }

    private fun listenerFor(job: Job) = object : Transformer.Listener {
        override fun onCompleted(composition: Composition, exportResult: ExportResult) {
            onExportCompleted(job, exportResult)
        }

        override fun onError(
            composition: Composition,
            exportResult: ExportResult,
            exportException: ExportException,
        ) {
            if (job.isAnswered) return
            val code = exportException.errorCodeName
            Log.w(TAG, "A clip cut failed: $code")
            Log.d(TAG, "Clip cut failure", exportException)
            finish(
                job,
                failure(code, ClipCutText.safeMessage(exportException, job.sensitiveText)),
                deleteOutput = true,
                stopTransformer = false,
            )
        }
    }

    private fun onExportCompleted(job: Job, exportResult: ExportResult) {
        if (job.isAnswered) return
        val written = try {
            job.output.isFile && job.output.length() > 0L
        } catch (_: SecurityException) {
            false
        }
        if (!written) {
            Log.w(TAG, "A clip cut finished without an output file")
            finish(
                job,
                failure("empty_output", "The export finished without writing the part"),
                deleteOutput = true,
                stopTransformer = false,
            )
            return
        }
        finish(
            job,
            mapOf(
                "ok" to true,
                "optimization" to ClipCutText.optimizationName(exportResult.optimizationResult),
                "videoEncoder" to exportResult.videoEncoderName,
                // Media3 1.9.2 keeps the decoder names in a package-private
                // list of ExportResult, so there is nothing public to report.
                "videoDecoder" to null,
            ),
            deleteOutput = false,
            stopTransformer = false,
        )
    }

    private fun progress(id: String?): Int {
        val job = id?.let { jobs[it] } ?: return -1
        val transformer = job.transformer ?: return -1
        if (job.isAnswered) return -1
        return try {
            val holder = ProgressHolder()
            if (transformer.getProgress(holder) == Transformer.PROGRESS_STATE_AVAILABLE) {
                holder.progress.coerceIn(0, 100)
            } else {
                -1
            }
        } catch (_: RuntimeException) {
            -1
        }
    }

    private fun cancelJob(job: Job) {
        finish(
            job,
            failure("cancelled", "The cut was cancelled"),
            deleteOutput = true,
            stopTransformer = true,
        )
    }

    private fun failure(code: String, message: String): Map<String, Any?> = mapOf(
        "ok" to false,
        "error" to code,
        "message" to message.take(ClipCutText.MAX_MESSAGE_LENGTH),
    )

    /**
     * Answers [job]'s `cut` call with [reply] unless it was already answered.
     * The answer is claimed first, so a cancel and a completion that race
     * cannot both reply, and a cancelled part's file is never reported.
     */
    private fun finish(
        job: Job,
        reply: Map<String, Any?>,
        deleteOutput: Boolean,
        stopTransformer: Boolean,
    ) {
        if (!job.claimAnswer()) return
        if (jobs[job.id] === job) jobs.remove(job.id)
        val transformer = job.transformer
        job.transformer = null
        if (stopTransformer && transformer != null) {
            try {
                // Blocks until Transformer has released its codecs and muxer,
                // so the partial file is closed before it is deleted.
                transformer.cancel()
            } catch (error: RuntimeException) {
                Log.w(TAG, "Stopping a clip cut failed (${error.javaClass.simpleName})")
            }
        }
        if (deleteOutput) deleteQuietly(job.output)
        try {
            job.takeResult()?.success(reply)
        } catch (error: RuntimeException) {
            // The Flutter engine may already be gone when the activity closes.
            Log.w(TAG, "A clip cut answer was not delivered (${error.javaClass.simpleName})")
        }
    }

    private fun deleteQuietly(file: File) {
        try {
            if (file.exists() && !file.delete()) {
                Log.w(TAG, "A partial clip part could not be deleted")
            }
        } catch (_: SecurityException) {
            Log.w(TAG, "A partial clip part could not be deleted")
        }
    }
}

/**
 * A validated `cut` call. Uses only Kotlin and java.io.File, so plain JVM
 * unit tests can cover it.
 */
class ClipCutRequest private constructor(
    val id: String,
    val inputPath: String,
    val outputPath: String,
    val startUs: Long,
    val endUs: Long,
    val videoBitrate: Int,
    /** Null in copy mode. */
    val transcode: Transcode?,
) {
    data class Transcode(
        val width: Int,
        val height: Int,
        val frameRate: Int,
        val dropFrames: Boolean,
        val audioBitrate: Int,
    )

    class InvalidException(reason: String) : Exception(reason)

    companion object {
        const val MAX_ID_LENGTH = 64

        /** Reads a `cut` call's arguments, or throws [InvalidException] with a short reason. */
        fun parse(arguments: Any?): ClipCutRequest {
            val args = arguments as? Map<*, *> ?: invalid("arguments must be a map")
            val id = args["id"] as? String ?: invalid("id is required")
            if (id.isEmpty() || id.length > MAX_ID_LENGTH) {
                invalid("id must be 1 to $MAX_ID_LENGTH characters")
            }

            val inputPath = args["inputPath"] as? String ?: invalid("inputPath is required")
            val input = File(inputPath)
            if (!input.isAbsolute) invalid("inputPath must be absolute")
            if (!input.isFile) invalid("inputPath is not an existing file")

            val outputPath = args["outputPath"] as? String ?: invalid("outputPath is required")
            val output = File(outputPath)
            if (!output.isAbsolute) invalid("outputPath must be absolute")
            if (!outputPath.endsWith(".mp4", ignoreCase = true)) invalid("outputPath must end in .mp4")
            if (output.exists()) invalid("outputPath already exists")
            if (output.parentFile?.isDirectory != true) invalid("outputPath folder does not exist")

            val startUs = wholeNumber(args["startUs"]) ?: invalid("startUs must be an integer")
            val endUs = wholeNumber(args["endUs"]) ?: invalid("endUs must be an integer")
            if (startUs < 0 || startUs >= endUs) invalid("startUs and endUs must satisfy 0 <= startUs < endUs")

            val mode = args["mode"]
            if (mode != "copy" && mode != "transcode") invalid("mode must be copy or transcode")
            val videoBitrate = intIn(args["videoBitrate"], 100_000, 100_000_000)
                ?: invalid("videoBitrate must be 100000 to 100000000")
            val transcode = if (mode == "transcode") parseTranscode(args) else null

            return ClipCutRequest(id, inputPath, outputPath, startUs, endUs, videoBitrate, transcode)
        }

        private fun parseTranscode(args: Map<*, *>): Transcode {
            val width = intIn(args["width"], 2, 4096)?.takeIf { it % 2 == 0 }
                ?: invalid("width must be even, 2 to 4096")
            val height = intIn(args["height"], 2, 4096)?.takeIf { it % 2 == 0 }
                ?: invalid("height must be even, 2 to 4096")
            val frameRate = intIn(args["frameRate"], 1, 120) ?: invalid("frameRate must be 1 to 120")
            val dropFrames = when (val value = args["dropFrames"]) {
                null -> false
                is Boolean -> value
                else -> invalid("dropFrames must be a boolean")
            }
            val audioBitrate = intIn(args["audioBitrate"], 32_000, 512_000)
                ?: invalid("audioBitrate must be 32000 to 512000")
            return Transcode(width, height, frameRate, dropFrames, audioBitrate)
        }

        /** Flutter sends Int or Long; a whole Double is accepted too, fractions are not. */
        private fun wholeNumber(value: Any?): Long? = when (value) {
            is Int -> value.toLong()
            is Long -> value
            is Short -> value.toLong()
            is Byte -> value.toLong()
            is Double, is Float -> {
                val number = (value as Number).toDouble()
                if (number.isFinite() && number == Math.floor(number) && Math.abs(number) < 9.0e15) {
                    number.toLong()
                } else {
                    null
                }
            }
            else -> null
        }

        private fun intIn(value: Any?, min: Int, max: Int): Int? =
            wholeNumber(value)?.takeIf { it in min.toLong()..max.toLong() }?.toInt()

        private fun invalid(reason: String): Nothing = throw InvalidException(reason)
    }
}

/** Text the cutter sends to Flutter: short, and never a file path or name. */
@OptIn(UnstableApi::class)
internal object ClipCutText {
    const val MAX_MESSAGE_LENGTH = 200

    private val uriPattern = Regex("""\b(?:file|content|https?)://\S*""", RegexOption.IGNORE_CASE)

    // An absolute path that does not continue a word, a number or a MIME type
    // such as video/avc.
    private val pathPattern = Regex("""(?<![\w./])/[^\s,;'"()\[\]{}<>]+""")
    private val spacePattern = Regex("""\s+""")

    /** Media3's trim optimization outcome without the OPTIMIZATION_ prefix. */
    fun optimizationName(value: Int): String = when (value) {
        ExportResult.OPTIMIZATION_NONE -> "NONE"
        ExportResult.OPTIMIZATION_SUCCEEDED -> "SUCCEEDED"
        ExportResult.OPTIMIZATION_ABANDONED_KEYFRAME_PLACEMENT_OPTIMAL_FOR_TRIM ->
            "ABANDONED_KEYFRAME_PLACEMENT_OPTIMAL_FOR_TRIM"
        ExportResult.OPTIMIZATION_ABANDONED_TRIM_AND_TRANSCODING_TRANSFORMATION_REQUESTED ->
            "ABANDONED_TRIM_AND_TRANSCODING_TRANSFORMATION_REQUESTED"
        ExportResult.OPTIMIZATION_ABANDONED_OTHER -> "ABANDONED_OTHER"
        ExportResult.OPTIMIZATION_FAILED_EXTRACTION_FAILED -> "FAILED_EXTRACTION_FAILED"
        ExportResult.OPTIMIZATION_FAILED_FORMAT_MISMATCH -> "FAILED_FORMAT_MISMATCH"
        else -> "OTHER_$value"
    }

    /** The error and its first cause, with [sensitive] text, URIs and paths removed. */
    fun safeMessage(error: Throwable, sensitive: List<String>): String {
        val cause = error.cause?.takeIf { it !== error }
        val raw = buildString {
            append(error.message ?: error.javaClass.simpleName)
            if (cause != null) {
                append(" (").append(cause.javaClass.simpleName)
                cause.message?.let { append(": ").append(it) }
                append(')')
            }
        }
        return safeText(raw, sensitive)
    }

    fun safeText(raw: String, sensitive: List<String>): String {
        var text = raw
        // Very short names would also erase ordinary words from the message.
        sensitive
            .filter { it.length >= 3 }
            .sortedByDescending { it.length }
            .forEach { text = text.replace(it, "<file>") }
        text = uriPattern.replace(text, "<uri>")
        text = pathPattern.replace(text, "<path>")
        return spacePattern.replace(text, " ").trim().take(MAX_MESSAGE_LENGTH)
    }
}
