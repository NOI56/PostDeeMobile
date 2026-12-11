package com.postdee.postdee_mobile

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.metrics.LogSessionId
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.Effect
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.ChannelMixingAudioProcessor
import androidx.media3.common.audio.ChannelMixingMatrix
import androidx.media3.common.audio.SonicAudioProcessor
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.Crop
import androidx.media3.effect.GlMatrixTransformation
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.Presentation
import androidx.media3.effect.StaticOverlaySettings
import androidx.media3.transformer.AudioEncoderSettings
import androidx.media3.transformer.Codec
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Renders a video with Media3 Transformer on the phone's video hardware and
 * GPU: one or more clipped pieces of SDR sources, each optionally cropped,
 * scaled to one size, at an exactly constant frame rate
 * ([ConstantFrameRateEffect]), with an optional logo and black padding,
 * encoded as H.264 without B-frames.
 *
 * The contract is `lib/features/uploader/native_media_render.dart`. Flutter
 * checks every output itself and falls back to FFmpeg on any failure, so this
 * class never throws back to Flutter: each `render` call is answered exactly
 * once, with a success or failure map, and a failed or cancelled render's
 * partial file is deleted.
 *
 * The quick source checks (HDR, codec support) run on a background thread;
 * everything else runs on the main thread, where MethodChannel calls arrive
 * and where each Transformer is built, so its listener runs there too.
 */
@OptIn(UnstableApi::class)
class MediaRenderer(context: Context) {
    companion object {
        const val CHANNEL = "com.postdee.postdee_mobile/media_render"
        private const val TAG = "PostDeeMediaRender"
        const val CAPABILITIES_VERSION = 1

        /** Source checks are short; one thread for every render is enough. */
        private val preflightExecutor: ExecutorService = Executors.newSingleThreadExecutor { runnable ->
            Thread(runnable, "PostDeeMediaRenderCheck").apply { isDaemon = true }
        }
    }

    private class Job(
        val request: MediaRenderRequest,
        val output: File,
        val sensitiveText: List<String>,
        private var result: MethodChannel.Result?,
        val startedAtMs: Long,
    ) {
        var transformer: Transformer? = null
        var expectedFrames = 0L
        private val answered = AtomicBoolean(false)

        val id: String get() = request.id
        val isAnswered: Boolean get() = answered.get()

        /** True for the one caller allowed to answer this job's `render` call. */
        fun claimAnswer(): Boolean = answered.compareAndSet(false, true)

        fun takeResult(): MethodChannel.Result? = result.also { result = null }
    }

    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val jobs = LinkedHashMap<String, Job>()

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "capabilities" -> result.success(
                mapOf("version" to CAPABILITIES_VERSION, "cfr" to true, "overlay" to true),
            )
            "render" -> render(call.arguments, result)
            "progress" -> result.success(progress(jobIdOf(call.arguments)))
            "cancel" -> {
                jobIdOf(call.arguments)?.let { jobs[it] }?.let(::cancelJob)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Stops every running render and answers each one as cancelled. */
    fun cancelAll() {
        jobs.values.toList().forEach(::cancelJob)
    }

    private fun jobIdOf(arguments: Any?): String? = (arguments as? Map<*, *>)?.get("id") as? String

    private fun render(arguments: Any?, result: MethodChannel.Result) {
        val request = try {
            MediaRenderRequest.parse(arguments)
        } catch (error: MediaRenderRequest.InvalidException) {
            answerDirectly(result, failure("bad_args", error.message ?: "Invalid arguments", emptyList()))
            return
        }
        if (jobs.containsKey(request.id)) {
            answerDirectly(result, failure("bad_args", "id is already running", emptyList()))
            return
        }
        val output = File(request.outputPath)
        if (jobs.values.any { it.output.path == output.path }) {
            answerDirectly(result, failure("bad_args", "outputPath is already being written", emptyList()))
            return
        }
        val job = Job(request, output, sensitiveTextOf(request), result, SystemClock.elapsedRealtime())
        jobs[request.id] = job
        try {
            preflightExecutor.execute { prepare(job) }
        } catch (error: RuntimeException) {
            finish(job, failure("start_failed", "The render could not be queued", job.sensitiveText), true, false)
        }
    }

    /** Background thread: checks the sources, then starts the render on the main thread. */
    private fun prepare(job: Job) {
        if (job.isAnswered) return
        val prepared = try {
            MediaRenderPreflight.check(job.request)
        } catch (refusal: MediaRenderPreflight.Refusal) {
            // Codec names and sizes only, never paths.
            Log.i(TAG, "A render was refused: ${refusal.code} (${refusal.message})")
            mainHandler.post {
                finish(job, failure(refusal.code, refusal.message ?: refusal.code, job.sensitiveText), true, false)
            }
            return
        } catch (error: Throwable) {
            if (error is VirtualMachineError) throw error
            Log.w(TAG, "A render's source check failed (${error.javaClass.simpleName})")
            mainHandler.post {
                finish(
                    job,
                    failure("start_failed", MediaRenderText.safeMessage(error, job.sensitiveText), job.sensitiveText),
                    true,
                    false,
                )
            }
            return
        }
        // Off the main thread: the first call lists the phone's codecs.
        val keepsSize = Media3EncoderSize.keepsExactSizeLogged(TAG, job.request.outputWidth, job.request.outputHeight)
        mainHandler.post { start(job, prepared, keepsSize) }
    }

    private fun start(job: Job, prepared: MediaRenderPreflight.Prepared, keepsSize: Boolean) {
        if (job.isAnswered) return
        try {
            val grid = ConstantFrameRateGrid(job.request.frameRate, prepared.itemDurationsUs)
            job.expectedFrames = grid.totalFrames
            val transformer = buildTransformer(job, keepsSize)
            job.transformer = transformer
            transformer.start(composition(job.request, prepared, grid), job.request.outputPath)
        } catch (error: Throwable) {
            if (error is VirtualMachineError) throw error
            Log.w(TAG, "A render could not start (${error.javaClass.simpleName})")
            Log.d(TAG, "Render start failure", error)
            finish(
                job,
                failure("start_failed", MediaRenderText.safeMessage(error, job.sensitiveText), job.sensitiveText),
                deleteOutput = true,
                stopTransformer = true,
            )
        }
    }

    /**
     * [keepsSize]: whether some encoder keeps the output size, so Media3 may
     * adjust the picture's size (see Media3EncoderSize).
     */
    private fun buildTransformer(job: Job, keepsSize: Boolean): Transformer {
        val request = job.request
        fun encoders(enableFallback: Boolean) = DefaultEncoderFactory.Builder(appContext)
            .setRequestedVideoEncoderSettings(
                VideoEncoderSettings.Builder()
                    .setBitrate(request.videoBitrate)
                    // Platforms and the FFmpeg path expect no reordered frames.
                    .setMaxBFrames(0)
                    .build(),
            )
            .setRequestedAudioEncoderSettings(
                AudioEncoderSettings.Builder().setBitrate(request.audio.bitrate).build(),
            )
            .setEnableFallback(enableFallback)
            .build()
        // Sound keeps its fallback either way.
        val encoderFactory = SplitEncoderFactory(audio = encoders(true), video = encoders(keepsSize))
        val builder = Transformer.Builder(appContext)
            .setEncoderFactory(ConstantRateEncoderFactory(encoderFactory, request.frameRate))
            .setVideoMimeType(MimeTypes.VIDEO_H264)
            // No export metrics to the platform's media metrics service.
            .setUsePlatformDiagnostics(false)
            // Encode portrait frames upright, as FFmpeg renders are, rather
            // than landscape with a rotation tag.
            .setPortraitEncodingEnabled(true)
            .addListener(listenerFor(job))
        if (request.audio.mode == MediaRenderRequest.AudioMode.AAC) {
            builder.setAudioMimeType(MimeTypes.AUDIO_AAC)
        }
        return builder.build()
    }

    // The list constructor keeps Media3's "tracks as the items have them"
    // sequence; the newer track-type constructor has no such mode in 1.9.2.
    @Suppress("DEPRECATION")
    private fun composition(
        request: MediaRenderRequest,
        prepared: MediaRenderPreflight.Prepared,
        grid: ConstantFrameRateGrid,
    ): Composition {
        // Effects every piece shares, in this order after its own crop and
        // scale: the constant rate, the logo, then the black canvas. One
        // instance of each for all pieces, so the frame grid carries across
        // the joins.
        val shared = buildList<Effect> {
            add(ConstantFrameRateEffect(grid))
            prepared.logo?.let { logo ->
                add(OverlayEffect(listOf(logoOverlay(request, logo))))
            }
            val canvasWidth = request.canvasWidth
            val canvasHeight = request.canvasHeight
            if (canvasWidth != null && canvasHeight != null &&
                (canvasWidth != request.width || canvasHeight != request.height)
            ) {
                add(CanvasPadding(canvasWidth, canvasHeight))
            }
        }
        // Transformer applies each source's rotation (and widens non-square
        // pixels) first, so these sizes and crops are of the upright picture.
        val presentation: GlMatrixTransformation = when (request.fit) {
            MediaRenderRequest.Fit.STRETCH -> Presentation.createForWidthAndHeight(
                request.width,
                request.height,
                Presentation.LAYOUT_STRETCH_TO_FIT,
            )
            MediaRenderRequest.Fit.FIT -> Presentation.createForWidthAndHeight(
                request.width,
                request.height,
                Presentation.LAYOUT_SCALE_TO_FIT,
            )
            MediaRenderRequest.Fit.FIT_WHEN_SHAPE_DIFFERS -> ShapeKeepingResize(request.width, request.height)
        }
        // Equal crops share one effect, so pieces with the same effects keep
        // the same shader programs across the join.
        val crops = HashMap<MediaRenderRequest.Crop, Crop>()
        val audioMode = request.audio.mode
        val editedItems = request.items.mapIndexed { index, item ->
            val mediaItem = MediaItem.Builder()
                .setUri(Uri.fromFile(File(item.inputPath)))
                .setClippingConfiguration(
                    MediaItem.ClippingConfiguration.Builder()
                        .setStartPositionUs(item.startUs)
                        .setEndPositionUs(item.startUs + prepared.itemDurationsUs[index])
                        .build(),
                )
                .build()
            val videoEffects = buildList<Effect> {
                item.crop?.let { crop ->
                    add(
                        crops.getOrPut(crop) {
                            val ndc = crop.toNdc()
                            Crop(ndc[0], ndc[1], ndc[2], ndc[3])
                        },
                    )
                }
                add(presentation)
                addAll(shared)
            }
            val audioProcessors = if (audioMode == MediaRenderRequest.AudioMode.AAC) {
                audioProcessors(request.audio)
            } else {
                emptyList()
            }
            EditedMediaItem.Builder(mediaItem)
                .setRemoveAudio(audioMode == MediaRenderRequest.AudioMode.NONE)
                .setEffects(Effects(audioProcessors, videoEffects))
                .build()
        }
        val sequence = EditedMediaItemSequence.Builder(editedItems)
        if (audioMode == MediaRenderRequest.AudioMode.AAC && request.audio.silenceForSilentItems) {
            // A piece without sound gets silence, so the output has one
            // continuous sound track.
            sequence.experimentalSetForceAudioTrack(true)
        }
        return Composition.Builder(listOf(sequence.build()))
            .setTransmuxAudio(audioMode == MediaRenderRequest.AudioMode.COPY)
            .build()
    }

    /** Per piece (processors keep state): channel count, then sample rate. */
    private fun audioProcessors(audio: MediaRenderRequest.Audio): List<AudioProcessor> = buildList {
        audio.channels?.let { channels ->
            val mixer = ChannelMixingAudioProcessor()
            for (inputChannels in 1..8) {
                try {
                    mixer.putChannelMixingMatrix(ChannelMixingMatrix.createForConstantGain(inputChannels, channels))
                } catch (_: RuntimeException) {
                    // No standard mix for this layout; such a source fails
                    // the render and goes to FFmpeg.
                }
            }
            add(mixer)
        }
        audio.sampleRate?.let { rate ->
            add(SonicAudioProcessor().apply { setOutputSampleRateHz(rate) })
        }
    }

    private fun logoOverlay(request: MediaRenderRequest, logo: Bitmap): BitmapOverlay {
        val overlay = request.overlay!!
        val anchors = OverlayPlacement.anchors(
            request.width,
            request.height,
            overlay.marginRightPx,
            overlay.marginBottomPx,
        )
        val settings = StaticOverlaySettings.Builder()
            .setAlphaScale(overlay.alpha.toFloat())
            .setBackgroundFrameAnchor(anchors.backgroundX, anchors.backgroundY)
            .setOverlayFrameAnchor(anchors.overlayX, anchors.overlayY)
            .build()
        return BitmapOverlay.createStaticBitmapOverlay(logo, settings)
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
            Log.w(TAG, "A render failed: $code")
            Log.d(TAG, "Render failure", exportException)
            finish(
                job,
                failure(code, MediaRenderText.safeMessage(exportException, job.sensitiveText), job.sensitiveText),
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
            Log.w(TAG, "A render finished without an output file")
            finish(
                job,
                failure("empty_output", "The export finished without writing the video", emptyList()),
                deleteOutput = true,
                stopTransformer = false,
            )
            return
        }
        if (exportResult.videoFrameCount.toLong() != job.expectedFrames) {
            // Flutter's checks decide; this only helps reading a device log.
            Log.w(TAG, "Render wrote ${exportResult.videoFrameCount} pictures, planned ${job.expectedFrames}")
        }
        finish(
            job,
            mapOf(
                "ok" to true,
                "videoEncoder" to exportResult.videoEncoderName,
                "frames" to exportResult.videoFrameCount,
                "elapsedMs" to (SystemClock.elapsedRealtime() - job.startedAtMs).toInt(),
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
        finish(job, failure("cancelled", "The render was cancelled", emptyList()), true, true)
    }

    private fun failure(code: String, message: String, sensitive: List<String>): Map<String, Any?> = mapOf(
        "ok" to false,
        "error" to MediaRenderText.safeText(code, sensitive).take(80),
        "message" to MediaRenderText.safeText(message, sensitive),
    )

    private fun answerDirectly(result: MethodChannel.Result, reply: Map<String, Any?>) {
        try {
            result.success(reply)
        } catch (error: RuntimeException) {
            Log.w(TAG, "A render answer was not delivered (${error.javaClass.simpleName})")
        }
    }

    /**
     * Answers [job]'s `render` call with [reply] unless it was already
     * answered. The answer is claimed first, so a cancel and a completion that
     * race cannot both reply, and a cancelled render's file is never reported.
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
                // Blocks until Transformer has released its codecs, GL objects
                // and muxer, so the partial file is closed before it is deleted.
                transformer.cancel()
            } catch (error: RuntimeException) {
                Log.w(TAG, "Stopping a render failed (${error.javaClass.simpleName})")
            }
        }
        if (deleteOutput) deleteQuietly(job.output)
        try {
            job.takeResult()?.success(reply)
        } catch (error: RuntimeException) {
            // The Flutter engine may already be gone when the activity closes.
            Log.w(TAG, "A render answer was not delivered (${error.javaClass.simpleName})")
        }
    }

    private fun deleteQuietly(file: File) {
        try {
            if (file.exists() && !file.delete()) {
                Log.w(TAG, "A partial render could not be deleted")
            }
        } catch (_: SecurityException) {
            Log.w(TAG, "A partial render could not be deleted")
        }
    }

    private fun sensitiveTextOf(request: MediaRenderRequest): List<String> = buildList {
        val paths = request.items.map { it.inputPath } + listOfNotNull(request.outputPath, request.overlay?.pngPath)
        for (path in paths.distinct()) {
            val file = File(path)
            add(path)
            add(Uri.fromFile(file).toString())
            add(file.name)
        }
    }
}

/** Sets the frame rate the encoder plans its bitrate for to the output's rate. */
@OptIn(UnstableApi::class)
private class ConstantRateEncoderFactory(
    private val delegate: Codec.EncoderFactory,
    private val frameRate: Int,
) : Codec.EncoderFactory {
    override fun createForAudioEncoding(format: Format, logSessionId: LogSessionId?): Codec =
        delegate.createForAudioEncoding(format, logSessionId)

    override fun createForVideoEncoding(format: Format, logSessionId: LogSessionId?): Codec =
        delegate.createForVideoEncoding(
            format.buildUpon().setFrameRate(frameRate.toFloat()).build(),
            logSessionId,
        )

    override fun audioNeedsEncoding(): Boolean = delegate.audioNeedsEncoding()

    override fun videoNeedsEncoding(): Boolean = delegate.videoNeedsEncoding()
}

/**
 * Puts the picture on a black canvas of [canvasWidth] x [canvasHeight]
 * without scaling it, exactly where FFmpeg's `pad=W:H:(ow-iw)/2:(oh-ih)/2`
 * does (see [canvasPaddingMatrix]).
 */
@OptIn(UnstableApi::class)
class CanvasPadding(private val canvasWidth: Int, private val canvasHeight: Int) : GlMatrixTransformation {
    private var matrix = canvasPaddingMatrix(canvasWidth, canvasHeight, canvasWidth, canvasHeight)

    override fun configure(inputWidth: Int, inputHeight: Int): Size {
        matrix = canvasPaddingMatrix(inputWidth, inputHeight, canvasWidth, canvasHeight)
        return Size(canvasWidth, canvasHeight)
    }

    override fun getGlMatrixArray(presentationTimeUs: Long): FloatArray = matrix

    override fun isNoOp(inputWidth: Int, inputHeight: Int): Boolean =
        inputWidth == canvasWidth && inputHeight == canvasHeight
}

/**
 * Shapes (width / height) this close count as the same: Flutter's
 * `publishPictureShapeTolerance`, used by FFmpeg's publish filter.
 */
const val PICTURE_SHAPE_TOLERANCE = 0.01

/**
 * Scales every frame to [width] x [height]. A frame of that shape (within
 * [PICTURE_SHAPE_TOLERANCE]) fills it exactly, as FFmpeg's `scale=W:H`; a
 * frame of any other shape is fitted inside it, centred on black, so a
 * source whose shape was read wrongly is never squeezed (see
 * [shapeKeepingResizeMatrix]).
 */
@OptIn(UnstableApi::class)
class ShapeKeepingResize(private val width: Int, private val height: Int) : GlMatrixTransformation {
    private var matrix = shapeKeepingResizeMatrix(width, height, width, height)

    override fun configure(inputWidth: Int, inputHeight: Int): Size {
        matrix = shapeKeepingResizeMatrix(inputWidth, inputHeight, width, height)
        return Size(width, height)
    }

    override fun getGlMatrixArray(presentationTimeUs: Long): FloatArray = matrix

    override fun isNoOp(inputWidth: Int, inputHeight: Int): Boolean =
        inputWidth == width && inputHeight == height
}

/**
 * The column-major 4x4 matrix (normalised device coordinates) that draws an
 * [inputWidth] x [inputHeight] frame into a [width] x [height] box: the
 * identity (fill the box) when the shapes agree within
 * [PICTURE_SHAPE_TOLERANCE], else the full-frame quad shrunk on one axis so
 * the frame keeps its shape, centred, with black around it.
 */
fun shapeKeepingResizeMatrix(inputWidth: Int, inputHeight: Int, width: Int, height: Int): FloatArray {
    val inputShape = inputWidth.toDouble() / inputHeight
    val boxShape = width.toDouble() / height
    var scaleX = 1f
    var scaleY = 1f
    if (kotlin.math.abs(inputShape / boxShape - 1) > PICTURE_SHAPE_TOLERANCE) {
        if (inputShape > boxShape) {
            scaleY = (boxShape / inputShape).toFloat()
        } else {
            scaleX = (inputShape / boxShape).toFloat()
        }
    }
    return floatArrayOf(
        scaleX, 0f, 0f, 0f,
        0f, scaleY, 0f, 0f,
        0f, 0f, 1f, 0f,
        0f, 0f, 0f, 1f,
    )
}

/**
 * The picture's top-left corner on the canvas: FFmpeg's pad offsets
 * `(canvas - picture) / 2`, rounded down to an even number as FFmpeg does for
 * 4:2:0 video (a 1080x810 picture on 1080x1920 sits at y 554, not 555).
 */
fun canvasPaddingOffset(picture: Int, canvas: Int): Int {
    val offset = maxOf(0, (canvas - picture) / 2)
    return offset - offset % 2
}

/**
 * The column-major 4x4 matrix that shrinks the full-frame quad (normalised
 * device coordinates, y up) so an input of [inputWidth] x [inputHeight] keeps
 * its pixel size on a canvas of [canvasWidth] x [canvasHeight], with its
 * top-left corner at [canvasPaddingOffset].
 */
fun canvasPaddingMatrix(inputWidth: Int, inputHeight: Int, canvasWidth: Int, canvasHeight: Int): FloatArray {
    // Centred, the picture's left edge would be at (canvas - input) / 2
    // pixels; move it left (and up) to FFmpeg's even offset.
    val centredLeft = (canvasWidth - inputWidth) / 2.0
    val centredTop = (canvasHeight - inputHeight) / 2.0
    val shiftLeftPx = centredLeft - canvasPaddingOffset(inputWidth, canvasWidth)
    val shiftUpPx = centredTop - canvasPaddingOffset(inputHeight, canvasHeight)
    return floatArrayOf(
        inputWidth.toFloat() / canvasWidth, 0f, 0f, 0f,
        0f, inputHeight.toFloat() / canvasHeight, 0f, 0f,
        0f, 0f, 1f, 0f,
        (-2.0 * shiftLeftPx / canvasWidth).toFloat(), (2.0 * shiftUpPx / canvasHeight).toFloat(), 0f, 1f,
    )
}

/**
 * Where the logo goes. Media3 draws an overlay at its own pixel size,
 * relative to the frame: its anchor point (in its own normalised coordinates,
 * -1 to 1, y up) is placed on the frame's anchor point. Anchoring the logo's
 * bottom-right corner to the point [marginRightPx] in from the right and
 * [marginBottomPx] up from the bottom puts its top-left corner where FFmpeg's
 * `overlay=W-w-right:H-h-bottom` does.
 */
object OverlayPlacement {
    data class Anchors(
        val backgroundX: Float,
        val backgroundY: Float,
        val overlayX: Float,
        val overlayY: Float,
    )

    /** The drawn logo height for [widthPx] wide: FFmpeg's `scale=W:-1` (rounded). */
    fun drawnHeight(pngWidth: Int, pngHeight: Int, widthPx: Int): Int {
        require(pngWidth > 0 && pngHeight > 0 && widthPx > 0)
        val height = (widthPx.toLong() * pngHeight * 2 + pngWidth) / (2L * pngWidth)
        return height.coerceIn(1, Int.MAX_VALUE.toLong()).toInt()
    }

    fun anchors(frameWidth: Int, frameHeight: Int, marginRightPx: Int, marginBottomPx: Int): Anchors =
        Anchors(
            backgroundX = -1f + 2f * (frameWidth - marginRightPx) / frameWidth,
            backgroundY = -1f + 2f * marginBottomPx / frameHeight,
            overlayX = 1f,
            overlayY = -1f,
        )

    /**
     * The logo's top-left pixel (from the frame's top-left) that [anchors]
     * give for a logo of [logoWidth] x [logoHeight], by Media3's placement.
     */
    fun topLeftPixel(frameWidth: Int, frameHeight: Int, logoWidth: Int, logoHeight: Int, anchors: Anchors): Pair<Double, Double> {
        // The overlay anchor lands on the background anchor; the logo spans
        // its own pixel size from there.
        val anchorX = (anchors.backgroundX.toDouble() + 1) / 2 * frameWidth
        val anchorYFromTop = (1 - anchors.backgroundY.toDouble()) / 2 * frameHeight
        val left = anchorX - (anchors.overlayX + 1) / 2 * logoWidth
        val top = anchorYFromTop - (1 - anchors.overlayY) / 2 * logoHeight
        return left to top
    }
}

/** Text the renderer sends to Flutter: short, and never a file path or name. */
internal object MediaRenderText {
    fun safeMessage(error: Throwable, sensitive: List<String>): String = ClipCutText.safeMessage(error, sensitive)

    fun safeText(raw: String, sensitive: List<String>): String = ClipCutText.safeText(raw, sensitive)
}

/**
 * The quick checks before a render: each source is read with MediaExtractor
 * (no decoding) and the phone's codec list is asked whether it can decode
 * the sources and encode the output, so an HDR source or an impossible size
 * is refused in moments instead of failing a minute in. Runs on a
 * background thread.
 */
@OptIn(UnstableApi::class)
internal object MediaRenderPreflight {
    class Refusal(val code: String, message: String) : Exception(message)

    class Prepared(
        /** Each piece's length after clamping its end to its source. */
        val itemDurationsUs: List<Long>,
        /** The logo at its drawn size, or null without one. */
        val logo: Bitmap?,
    )

    private class Source(
        val videoMime: String,
        val width: Int,
        val height: Int,
        val frameRate: Float?,
        val hdr: Boolean,
        val durationUs: Long?,
        val audioMime: String?,
    )

    // MediaFormat.COLOR_TRANSFER_ST2084 and COLOR_TRANSFER_HLG.
    private const val TRANSFER_PQ = 6
    private const val TRANSFER_HLG = 7

    // MediaCodecInfo.CodecProfileLevel HDR profiles of HEVC, VP9 and AV1.
    private val hdrProfiles = mapOf(
        MediaFormat.MIMETYPE_VIDEO_HEVC to setOf(0x1000, 0x2000),
        MediaFormat.MIMETYPE_VIDEO_VP9 to setOf(0x1000, 0x2000, 0x4000, 0x8000),
        "video/av01" to setOf(0x1000, 0x2000),
    )

    fun check(request: MediaRenderRequest): Prepared {
        val sources = request.items.map { it.inputPath }.distinct().associateWith(::inspect)
        val codecs = try {
            MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos
        } catch (_: RuntimeException) {
            null
        }
        for (source in sources.values) {
            if (source.hdr) throw Refusal("unsupported_hdr", "An HDR source goes to the other engine")
            if (codecs != null && !videoCodecSupports(codecs, source.videoMime, false, source.width, source.height, source.frameRate)) {
                throw Refusal("unsupported_format", "No decoder for ${source.videoMime} ${source.width}x${source.height}")
            }
        }
        if (codecs != null &&
            !videoCodecSupports(
                codecs,
                MediaFormat.MIMETYPE_VIDEO_AVC,
                true,
                request.outputWidth,
                request.outputHeight,
                request.frameRate.toFloat(),
            )
        ) {
            throw Refusal(
                "unsupported_format",
                "No H.264 encoder for ${request.outputWidth}x${request.outputHeight} at ${request.frameRate} fps",
            )
        }
        checkAudio(request, sources)
        // A whole-file piece may end a little past the source (its probed
        // length rounded up): Media3's clipping stops at the source's end, so
        // the frame grid plans the same, shorter length. Flutter's duration
        // check still judges the result.
        val durations = request.items.map { item ->
            val sourceDuration = sources.getValue(item.inputPath).durationUs
            val end = if (sourceDuration != null && sourceDuration > 0) {
                minOf(item.endUs, sourceDuration)
            } else {
                item.endUs
            }
            if (end <= item.startUs) throw Refusal("bad_args", "A piece starts after its source ends")
            end - item.startUs
        }
        val logo = request.overlay?.let(::loadLogo)
        return Prepared(durations, logo)
    }

    private fun checkAudio(request: MediaRenderRequest, sources: Map<String, Source>) {
        val audio = request.audio
        when (audio.mode) {
            MediaRenderRequest.AudioMode.COPY -> {
                val mime = sources.getValue(request.items.single().inputPath).audioMime
                if (mime != null && mime != MimeTypes.AUDIO_AAC) {
                    throw Refusal("unsupported_format", "Only AAC sound can be copied")
                }
            }
            MediaRenderRequest.AudioMode.AAC -> {
                val withSound = request.items.count { sources.getValue(it.inputPath).audioMime != null }
                if (!audio.silenceForSilentItems && withSound in 1 until request.items.size) {
                    throw Refusal("unsupported_format", "Some pieces have no sound")
                }
            }
            MediaRenderRequest.AudioMode.NONE -> Unit
        }
    }

    private fun inspect(path: String): Source {
        val extractor = MediaExtractor()
        try {
            try {
                extractor.setDataSource(path)
            } catch (_: Exception) {
                throw Refusal("unsupported_format", "A source could not be read")
            }
            var video: MediaFormat? = null
            var audioMime: String? = null
            var durationUs: Long? = null
            for (index in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(index)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
                longOf(format, MediaFormat.KEY_DURATION)?.let { durationUs = maxOf(durationUs ?: 0L, it) }
                if (mime.startsWith("video/") && video == null) {
                    video = format
                } else if (mime.startsWith("audio/") && audioMime == null) {
                    audioMime = mime
                }
            }
            val format = video ?: throw Refusal("unsupported_format", "A source has no video")
            val mime = format.getString(MediaFormat.KEY_MIME)!!
            val width = intOf(format, MediaFormat.KEY_WIDTH) ?: 0
            val height = intOf(format, MediaFormat.KEY_HEIGHT) ?: 0
            if (width <= 0 || height <= 0) throw Refusal("unsupported_format", "A source has no picture size")
            val transfer = intOf(format, MediaFormat.KEY_COLOR_TRANSFER)
            val profile = intOf(format, MediaFormat.KEY_PROFILE)
            val hdr = transfer == TRANSFER_PQ ||
                transfer == TRANSFER_HLG ||
                mime == MediaFormat.MIMETYPE_VIDEO_DOLBY_VISION ||
                (profile != null && hdrProfiles[mime]?.contains(profile) == true)
            return Source(mime, width, height, rateOf(format), hdr, durationUs, audioMime)
        } finally {
            extractor.release()
        }
    }

    /**
     * True when some decoder (or encoder) of [mime] takes [width] x [height]
     * (either way round: some list only landscape sizes; rounded up to the
     * codec's grid) at [frameRate].
     */
    private fun videoCodecSupports(
        codecs: Array<MediaCodecInfo>,
        mime: String,
        encoder: Boolean,
        width: Int,
        height: Int,
        frameRate: Float?,
    ): Boolean {
        for (info in codecs) {
            if (info.isEncoder != encoder) continue
            if (info.supportedTypes.none { it.equals(mime, ignoreCase = true) }) continue
            val capabilities = try {
                info.getCapabilitiesForType(mime).videoCapabilities
            } catch (_: RuntimeException) {
                null
            } ?: continue
            if (fits(capabilities, width, height, frameRate) || fits(capabilities, height, width, frameRate)) {
                return true
            }
        }
        return false
    }

    private fun fits(capabilities: MediaCodecInfo.VideoCapabilities, width: Int, height: Int, frameRate: Float?): Boolean {
        return try {
            // A codec that lists a 16-pixel grid takes 1080 as 1088, as phone
            // camera recordings and FFmpeg's requests to the same encoder show.
            val alignedWidth = Media3EncoderSize.alignedUp(width, capabilities.widthAlignment)
            val alignedHeight = Media3EncoderSize.alignedUp(height, capabilities.heightAlignment)
            if (!capabilities.isSizeSupported(alignedWidth, alignedHeight)) return false
            if (frameRate == null || frameRate <= 0f) return true
            // Listed rates are often conservative; only a clear shortfall refuses.
            capabilities.getSupportedFrameRatesFor(alignedWidth, alignedHeight).upper >= frameRate * 0.9
        } catch (_: RuntimeException) {
            true
        }
    }

    private fun loadLogo(overlay: MediaRenderRequest.Overlay): Bitmap {
        val options = BitmapFactory.Options().apply { inPreferredConfig = Bitmap.Config.ARGB_8888 }
        val source = BitmapFactory.decodeFile(overlay.pngPath, options)
            ?: throw Refusal("bad_args", "The logo image could not be read")
        val height = OverlayPlacement.drawnHeight(source.width, source.height, overlay.widthPx)
        return scaled(source, overlay.widthPx, height)
    }

    /** Halves the logo while it is twice too big, then scales to the exact size, so it stays smooth. */
    private fun scaled(source: Bitmap, width: Int, height: Int): Bitmap {
        var current = source
        while (current.width >= width * 2 && current.height >= height * 2) {
            val next = Bitmap.createScaledBitmap(current, current.width / 2, current.height / 2, true)
            if (current !== source) current.recycle()
            current = next
        }
        if (current.width == width && current.height == height) return current
        val result = Bitmap.createScaledBitmap(current, width, height, true)
        if (current !== source && current !== result) current.recycle()
        return result
    }

    private fun intOf(format: MediaFormat, key: String): Int? = try {
        if (format.containsKey(key)) format.getInteger(key) else null
    } catch (_: RuntimeException) {
        null
    }

    private fun longOf(format: MediaFormat, key: String): Long? = try {
        if (format.containsKey(key)) format.getLong(key) else null
    } catch (_: RuntimeException) {
        null
    }

    private fun rateOf(format: MediaFormat): Float? {
        if (!format.containsKey(MediaFormat.KEY_FRAME_RATE)) return null
        return try {
            format.getInteger(MediaFormat.KEY_FRAME_RATE).toFloat()
        } catch (_: RuntimeException) {
            try {
                format.getFloat(MediaFormat.KEY_FRAME_RATE)
            } catch (_: RuntimeException) {
                null
            }
        }
    }
}

/**
 * A validated `render` call: exactly the map of `MediaRenderRequest.toArguments()`
 * in `native_media_render.dart`. Uses only Kotlin and java.io.File, so plain
 * JVM unit tests can cover it.
 */
class MediaRenderRequest private constructor(
    val id: String,
    val outputPath: String,
    val items: List<Item>,
    val fit: Fit,
    val width: Int,
    val height: Int,
    val canvasWidth: Int?,
    val canvasHeight: Int?,
    val frameRate: Int,
    val videoBitrate: Int,
    val audio: Audio,
    val overlay: Overlay?,
) {
    enum class Fit { STRETCH, FIT, FIT_WHEN_SHAPE_DIFFERS }

    enum class AudioMode { COPY, AAC, NONE }

    /** Fractions (0 to 1) of the upright picture, from its top-left corner. */
    data class Crop(val left: Double, val top: Double, val width: Double, val height: Double) {
        /** Media3 `Crop(left, right, bottom, top)` in normalised device coordinates (y up). */
        fun toNdc(): FloatArray = floatArrayOf(
            (-1.0 + 2.0 * left).toFloat(),
            (-1.0 + 2.0 * minOf(1.0, left + width)).toFloat(),
            (1.0 - 2.0 * minOf(1.0, top + height)).toFloat(),
            (1.0 - 2.0 * top).toFloat(),
        )
    }

    data class Item(val inputPath: String, val startUs: Long, val endUs: Long, val crop: Crop?)

    data class Audio(
        val mode: AudioMode,
        val bitrate: Int,
        val sampleRate: Int?,
        val channels: Int?,
        val silenceForSilentItems: Boolean,
    )

    data class Overlay(
        val pngPath: String,
        val widthPx: Int,
        val marginRightPx: Int,
        val marginBottomPx: Int,
        val alpha: Double,
    )

    /** The output frame: the canvas when there is one. */
    val outputWidth: Int get() = canvasWidth ?: width
    val outputHeight: Int get() = canvasHeight ?: height

    class InvalidException(reason: String) : Exception(reason)

    companion object {
        const val MAX_ID_LENGTH = 64
        const val MAX_ITEMS = 32
        const val MAX_SIZE = 4096
        private const val FRACTION_SLACK = 1e-6
        private val sampleRates = setOf(16_000, 44_100, 48_000)

        /** Reads a `render` call's arguments, or throws [InvalidException] with a short reason. */
        fun parse(arguments: Any?): MediaRenderRequest {
            val args = arguments as? Map<*, *> ?: invalid("arguments must be a map")
            val id = args["id"] as? String ?: invalid("id is required")
            if (id.isEmpty() || id.length > MAX_ID_LENGTH) invalid("id must be 1 to $MAX_ID_LENGTH characters")

            val outputPath = args["outputPath"] as? String ?: invalid("outputPath is required")
            val output = File(outputPath)
            if (!output.isAbsolute) invalid("outputPath must be absolute")
            if (!outputPath.endsWith(".mp4", ignoreCase = true)) invalid("outputPath must end in .mp4")
            if (output.exists()) invalid("outputPath already exists")
            if (output.parentFile?.isDirectory != true) invalid("outputPath folder does not exist")

            val rawItems = args["items"] as? List<*> ?: invalid("items must be a list")
            if (rawItems.isEmpty() || rawItems.size > MAX_ITEMS) invalid("items must hold 1 to $MAX_ITEMS pieces")
            val items = rawItems.mapIndexed { index, raw -> parseItem(raw, index) }

            val fit = when (args["fit"]) {
                "stretch" -> Fit.STRETCH
                "fit" -> Fit.FIT
                "fitWhenShapeDiffers" -> Fit.FIT_WHEN_SHAPE_DIFFERS
                else -> invalid("fit must be stretch, fit or fitWhenShapeDiffers")
            }
            val width = evenSize(args["width"]) ?: invalid("width must be even, 2 to $MAX_SIZE")
            val height = evenSize(args["height"]) ?: invalid("height must be even, 2 to $MAX_SIZE")
            val hasCanvasWidth = args["canvasWidth"] != null
            val hasCanvasHeight = args["canvasHeight"] != null
            if (hasCanvasWidth != hasCanvasHeight) invalid("canvasWidth and canvasHeight go together")
            val canvasWidth = if (hasCanvasWidth) {
                evenSize(args["canvasWidth"])?.takeIf { it >= width }
                    ?: invalid("canvasWidth must be even, at least width, at most $MAX_SIZE")
            } else {
                null
            }
            val canvasHeight = if (hasCanvasHeight) {
                evenSize(args["canvasHeight"])?.takeIf { it >= height }
                    ?: invalid("canvasHeight must be even, at least height, at most $MAX_SIZE")
            } else {
                null
            }
            val frameRate = intIn(args["frameRate"], 1, 120) ?: invalid("frameRate must be 1 to 120")
            val videoBitrate = intIn(args["videoBitrate"], 100_000, 100_000_000)
                ?: invalid("videoBitrate must be 100000 to 100000000")
            val audio = parseAudio(args["audio"])
            if (audio.mode == AudioMode.COPY && items.size != 1) invalid("audio copy needs exactly one item")
            val overlay = args["overlay"]?.let(::parseOverlay)

            return MediaRenderRequest(
                id,
                outputPath,
                items,
                fit,
                width,
                height,
                canvasWidth,
                canvasHeight,
                frameRate,
                videoBitrate,
                audio,
                overlay,
            )
        }

        private fun parseItem(raw: Any?, index: Int): Item {
            val item = raw as? Map<*, *> ?: invalid("items[$index] must be a map")
            val inputPath = item["inputPath"] as? String ?: invalid("items[$index].inputPath is required")
            val input = File(inputPath)
            if (!input.isAbsolute) invalid("items[$index].inputPath must be absolute")
            if (!input.isFile) invalid("items[$index].inputPath is not an existing file")
            val startUs = wholeNumber(item["startUs"]) ?: invalid("items[$index].startUs must be an integer")
            val endUs = wholeNumber(item["endUs"]) ?: invalid("items[$index].endUs must be an integer")
            if (startUs < 0 || startUs >= endUs) {
                invalid("items[$index].startUs and endUs must satisfy 0 <= startUs < endUs")
            }
            val crop = item["crop"]?.let { parseCrop(it, index) }
            return Item(inputPath, startUs, endUs, crop)
        }

        private fun parseCrop(raw: Any, index: Int): Crop {
            val crop = raw as? Map<*, *> ?: invalid("items[$index].crop must be a map")
            val left = fraction(crop["left"]) ?: invalid("items[$index].crop.left must be 0 to 1")
            val top = fraction(crop["top"]) ?: invalid("items[$index].crop.top must be 0 to 1")
            val width = fraction(crop["width"])?.takeIf { it > 0 }
                ?: invalid("items[$index].crop.width must be above 0, at most 1")
            val height = fraction(crop["height"])?.takeIf { it > 0 }
                ?: invalid("items[$index].crop.height must be above 0, at most 1")
            if (left + width > 1 + FRACTION_SLACK || top + height > 1 + FRACTION_SLACK) {
                invalid("items[$index].crop must stay inside the picture")
            }
            return Crop(left, top, width, height)
        }

        private fun parseAudio(raw: Any?): Audio {
            val audio = raw as? Map<*, *> ?: invalid("audio must be a map")
            val mode = when (audio["mode"]) {
                "copy" -> AudioMode.COPY
                "aac" -> AudioMode.AAC
                "none" -> AudioMode.NONE
                else -> invalid("audio.mode must be copy, aac or none")
            }
            val bitrate = intIn(audio["bitrate"], 32_000, 512_000) ?: invalid("audio.bitrate must be 32000 to 512000")
            val sampleRate = audio["sampleRate"]?.let { value ->
                wholeNumber(value)?.toInt()?.takeIf { it in sampleRates }
                    ?: invalid("audio.sampleRate must be 16000, 44100 or 48000")
            }
            val channels = audio["channels"]?.let { value ->
                intIn(value, 1, 2) ?: invalid("audio.channels must be 1 or 2")
            }
            val silence = when (val value = audio["silenceForSilentItems"]) {
                null -> false
                is Boolean -> value
                else -> invalid("audio.silenceForSilentItems must be a boolean")
            }
            return Audio(mode, bitrate, sampleRate, channels, silence)
        }

        private fun parseOverlay(raw: Any): Overlay {
            val overlay = raw as? Map<*, *> ?: invalid("overlay must be a map")
            val pngPath = overlay["pngPath"] as? String ?: invalid("overlay.pngPath is required")
            val png = File(pngPath)
            if (!png.isAbsolute) invalid("overlay.pngPath must be absolute")
            if (!png.isFile) invalid("overlay.pngPath is not an existing file")
            val widthPx = intIn(overlay["widthPx"], 1, MAX_SIZE) ?: invalid("overlay.widthPx must be 1 to $MAX_SIZE")
            val marginRight = intIn(overlay["marginRightPx"], 0, MAX_SIZE)
                ?: invalid("overlay.marginRightPx must be 0 to $MAX_SIZE")
            val marginBottom = intIn(overlay["marginBottomPx"], 0, MAX_SIZE)
                ?: invalid("overlay.marginBottomPx must be 0 to $MAX_SIZE")
            val alpha = fraction(overlay["alpha"]) ?: invalid("overlay.alpha must be 0 to 1")
            return Overlay(pngPath, widthPx, marginRight, marginBottom, alpha)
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

        /** A number from 0 to 1 (Dart doubles arrive as Double; 0 and 1 may arrive as Int). */
        private fun fraction(value: Any?): Double? {
            val number = when (value) {
                is Double -> value
                is Float -> value.toDouble()
                is Int -> value.toDouble()
                is Long -> value.toDouble()
                else -> return null
            }
            return number.takeIf { it.isFinite() && it >= 0.0 && it <= 1.0 }
        }

        private fun intIn(value: Any?, min: Int, max: Int): Int? =
            wholeNumber(value)?.takeIf { it in min.toLong()..max.toLong() }?.toInt()

        private fun evenSize(value: Any?): Int? = intIn(value, 2, MAX_SIZE)?.takeIf { it % 2 == 0 }

        private fun invalid(reason: String): Nothing = throw InvalidException(reason)
    }
}
