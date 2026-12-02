package com.postdee.postdee_mobile

import android.content.Context
import android.opengl.GLES20
import androidx.annotation.OptIn
import androidx.media3.common.GlObjectsProvider
import androidx.media3.common.GlTextureInfo
import androidx.media3.common.VideoFrameProcessingException
import androidx.media3.common.util.GlProgram
import androidx.media3.common.util.GlUtil
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.GlEffect
import androidx.media3.effect.GlShaderProgram
import java.util.ArrayDeque
import java.util.concurrent.Executor

/**
 * Where every output picture of a constant-frame-rate render comes from.
 *
 * Output picture k is shown at exactly k / [frameRate] seconds and is the
 * source frame nearest to that moment (a tie goes to the later frame), as
 * with FFmpeg's `fps` filter: a slow or variable source has frames repeated,
 * a fast one has frames dropped, and the output always has exactly
 * round(duration x [frameRate]) pictures. A frame's ticks are known once the
 * next frame arrives: they end at the first tick past the midpoint of the
 * two frames' times.
 *
 * The pieces of a sequence are joined on the same grid: each piece's last
 * frame is held up to the tick where the piece ends (its length, from the
 * request, added up), the next piece's first frame starts there, and the last
 * piece's last frame is held to the end of the whole output.
 *
 * Pure Kotlin, so plain JVM unit tests cover it. Media3 runs it on its
 * single video processing thread.
 */
class ConstantFrameRateGrid(val frameRate: Int, itemDurationsUs: List<Long>) {
    /** The tick each piece ends at, counted from the start of the output. */
    private val itemEndTicks: LongArray

    /** Pictures in the whole output: round(total duration x frame rate). */
    val totalFrames: Long

    /** The next output tick that has not been given a source frame yet. */
    var nextTick = 0L
        private set

    /** Which piece the frames now arriving belong to. */
    var itemIndex = 0
        private set

    /** True while a source frame of the current piece waits for its ticks. */
    var holding = false
        private set

    /** The waiting frame's time on the output timeline. */
    private var heldTimeUs = 0L

    init {
        require(frameRate in 1..MAX_FRAME_RATE) { "frameRate must be 1 to $MAX_FRAME_RATE" }
        require(itemDurationsUs.isNotEmpty()) { "at least one piece is required" }
        require(itemDurationsUs.all { it > 0 }) { "every piece needs a positive length" }
        var endUs = 0L
        itemEndTicks = LongArray(itemDurationsUs.size) { index ->
            endUs += itemDurationsUs[index]
            tickOf(endUs)
        }
        totalFrames = itemEndTicks.last()
    }

    /** The output tick nearest to [timeUs] (halves round up), never below 0. */
    fun tickOf(timeUs: Long): Long {
        if (timeUs <= 0) return 0
        return roundDivide(timeUs * frameRate, MICROS_PER_SECOND)
    }

    /** The presentation time of output [tick], rounded to the microsecond. */
    fun timeUsOf(tick: Long): Long = roundDivide(tick * MICROS_PER_SECOND, frameRate.toLong())

    /** The tick the current piece ends at. */
    fun currentItemEndTick(): Long = itemEndTicks[itemIndex]

    /**
     * A source frame of the current piece arrived at [presentationTimeUs] (on
     * the output timeline). Returns the ticks the frame held before it now
     * covers, possibly none (that frame is dropped); the new frame is held.
     * The first frame of a piece returns no ticks: it starts at [nextTick].
     */
    fun onFrame(presentationTimeUs: Long): LongRange {
        if (!holding) {
            holding = true
            heldTimeUs = presentationTimeUs
            return LongRange.EMPTY
        }
        // The first tick at or past the midpoint of the two frames is nearer
        // to (or as near to) the new frame.
        val twiceMidpointUs = heldTimeUs + presentationTimeUs
        val boundary = if (twiceMidpointUs <= 0) 0L else ceilDivide(twiceMidpointUs * frameRate, 2 * MICROS_PER_SECOND)
        val from = nextTick
        val to = maxOf(from, minOf(boundary, currentItemEndTick()))
        nextTick = to
        heldTimeUs = presentationTimeUs
        return from until to
    }

    /**
     * The current piece ended. Returns the ticks its held frame covers up to
     * the piece's end tick (none when the piece had no frame, so the next
     * piece's first frame fills them). Later frames belong to the next piece.
     */
    fun onEndOfItem(): LongRange {
        val end = currentItemEndTick()
        val from = nextTick
        val to = if (holding) maxOf(from, end) else from
        nextTick = to
        holding = false
        if (itemIndex < itemEndTicks.size - 1) itemIndex++
        return from until to
    }

    companion object {
        const val MAX_FRAME_RATE = 240
        private const val MICROS_PER_SECOND = 1_000_000L

        /** [numerator] / [denominator] rounded half up, for non-negative numbers. */
        private fun roundDivide(numerator: Long, denominator: Long): Long =
            (numerator + denominator / 2) / denominator

        /** [numerator] / [denominator] rounded up, for non-negative numbers. */
        private fun ceilDivide(numerator: Long, denominator: Long): Long =
            (numerator + denominator - 1) / denominator
    }
}

/**
 * A Media3 video effect that makes the frame rate exactly constant, which
 * Media3 1.9.2 cannot do itself ([androidx.media3.effect.FrameDropEffect] only
 * drops frames and keeps their source times). See [ConstantFrameRateGrid].
 *
 * The grid lives here rather than in the shader program because Media3
 * builds new shader programs between pieces whose effects differ; this one
 * effect object, shared by every piece, keeps the place on the grid.
 */
@OptIn(UnstableApi::class)
class ConstantFrameRateEffect(val grid: ConstantFrameRateGrid) : GlEffect {
    override fun toGlShaderProgram(context: Context, useHdr: Boolean): GlShaderProgram =
        ConstantFrameRateShaderProgram(grid, useHdr)

    override fun isNoOp(inputWidth: Int, inputHeight: Int): Boolean = false
}

/**
 * Copies each source frame into one of two textures of its own, then hands a
 * held copy downstream once per output tick it covers, with that tick's time.
 *
 * One copy is the frame held until the next frame shows how many ticks it
 * covers; the other is the frame being sent, one tick at a time (each send
 * waits until downstream gives the texture back). A new source frame is
 * taken only when a texture is free, so the frames go out in order and
 * upstream is never kept waiting on a frame it already sent.
 *
 * Every method runs on Media3's video processing thread.
 */
@OptIn(UnstableApi::class)
internal class ConstantFrameRateShaderProgram(
    private val grid: ConstantFrameRateGrid,
    private val useHighPrecisionColorComponents: Boolean,
) : GlShaderProgram {
    private var inputListener: GlShaderProgram.InputListener = object : GlShaderProgram.InputListener {}
    private var outputListener: GlShaderProgram.OutputListener = object : GlShaderProgram.OutputListener {}
    private var errorListener: GlShaderProgram.ErrorListener = GlShaderProgram.ErrorListener {}
    private var errorListenerExecutor: Executor = Executor { it.run() }

    private val copyProgram: GlProgram = try {
        GlProgram(VERTEX_SHADER, FRAGMENT_SHADER).apply {
            setBufferAttribute("aFramePosition", GlUtil.getNormalizedCoordinateBounds(), 4)
        }
    } catch (error: GlUtil.GlException) {
        throw VideoFrameProcessingException(error)
    }

    private val allTextures = ArrayList<GlTextureInfo>(TEXTURE_COUNT)
    private val freeTextures = ArrayDeque<GlTextureInfo>(TEXTURE_COUNT)

    /** The newest source frame, waiting to learn how many ticks it covers. */
    private var held: GlTextureInfo? = null

    /** The frame being sent, its next tick and the tick after its last one. */
    private var sending: GlTextureInfo? = null
    private var sendTick = 0L
    private var sendEnd = 0L

    /** Upstream ended the current piece while a frame was still being sent. */
    private var endPending = false

    /** The held frame of an ended piece is being sent; then the end is passed on. */
    private var ending = false

    /** Times we said a frame can come that upstream has not used yet. */
    private var readySignals = 0
    private var released = false

    override fun setInputListener(inputListener: GlShaderProgram.InputListener) {
        this.inputListener = inputListener
        readySignals = 0
        signalReadiness()
    }

    override fun setOutputListener(outputListener: GlShaderProgram.OutputListener) {
        this.outputListener = outputListener
    }

    override fun setErrorListener(executor: Executor, errorListener: GlShaderProgram.ErrorListener) {
        errorListenerExecutor = executor
        this.errorListener = errorListener
    }

    override fun queueInputFrame(
        glObjectsProvider: GlObjectsProvider,
        inputTexture: GlTextureInfo,
        presentationTimeUs: Long,
    ) {
        if (readySignals > 0) readySignals--
        if (released) return
        try {
            val target = takeFreeTexture(glObjectsProvider, inputTexture.width, inputTexture.height)
            copy(inputTexture, target)
            inputListener.onInputFrameProcessed(inputTexture)
            val ticks = grid.onFrame(presentationTimeUs)
            val previous = held
            held = target
            if (previous != null) {
                startSending(previous, ticks)
            } else {
                signalReadiness()
            }
        } catch (error: Exception) {
            reportError(error)
        }
    }

    override fun releaseOutputFrame(outputTexture: GlTextureInfo) {
        if (released || outputTexture !== sending) return
        if (sendTick < sendEnd) {
            sendNextTick()
        } else {
            freeTextures.addLast(outputTexture)
            sending = null
            afterSending()
        }
    }

    override fun signalEndOfCurrentInputStream() {
        if (released) return
        if (sending != null) {
            endPending = true
        } else {
            beginEnd()
        }
    }

    override fun flush() {
        held = null
        sending = null
        endPending = false
        ending = false
        freeTextures.clear()
        freeTextures.addAll(allTextures)
        readySignals = 0
        inputListener.onFlush()
        signalReadiness()
    }

    override fun release() {
        released = true
        held = null
        sending = null
        freeTextures.clear()
        try {
            for (texture in allTextures) texture.release()
            allTextures.clear()
            copyProgram.delete()
        } catch (error: GlUtil.GlException) {
            throw VideoFrameProcessingException(error)
        }
    }

    /** A free copy texture of the frame's size, made on first use. */
    private fun takeFreeTexture(provider: GlObjectsProvider, width: Int, height: Int): GlTextureInfo {
        var texture = freeTextures.pollFirst()
        if (texture != null && (texture.width != width || texture.height != height)) {
            // Every piece is scaled to one size first, so this only happens
            // if Media3 changes that; make the texture again at the new size.
            allTextures.remove(texture)
            texture.release()
            texture = null
        }
        if (texture == null) {
            check(allTextures.size < TEXTURE_COUNT) { "No free frame copy" }
            val texId = GlUtil.createTexture(width, height, useHighPrecisionColorComponents)
            texture = provider.createBuffersForTexture(texId, width, height)
            allTextures.add(texture)
        }
        return texture
    }

    private fun copy(input: GlTextureInfo, target: GlTextureInfo) {
        GlUtil.focusFramebufferUsingCurrentContext(target.fboId, target.width, target.height)
        GlUtil.clearFocusedBuffers()
        copyProgram.use()
        copyProgram.setSamplerTexIdUniform("uTexSampler", input.texId, 0)
        copyProgram.bindAttributesAndUniforms()
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        GlUtil.checkGlError()
    }

    private fun startSending(texture: GlTextureInfo, ticks: LongRange) {
        if (ticks.isEmpty()) {
            // Dropped: a later frame is nearer to every tick this one had.
            freeTextures.addLast(texture)
            afterSending()
            return
        }
        sending = texture
        sendTick = ticks.first
        sendEnd = ticks.last + 1
        sendNextTick()
    }

    private fun sendNextTick() {
        val texture = sending ?: return
        val tick = sendTick++
        outputListener.onOutputFrameAvailable(texture, grid.timeUsOf(tick))
    }

    private fun afterSending() {
        when {
            ending -> finishEnd()
            endPending -> beginEnd()
            else -> signalReadiness()
        }
    }

    /** Sends the ended piece's held frame up to the piece's end tick. */
    private fun beginEnd() {
        endPending = false
        val ticks = grid.onEndOfItem()
        val last = held
        held = null
        ending = true
        if (last == null) {
            finishEnd()
        } else {
            startSending(last, ticks)
        }
    }

    private fun finishEnd() {
        ending = false
        outputListener.onCurrentOutputStreamEnded()
        signalReadiness()
    }

    /**
     * Tells upstream it may send one more frame for every free texture. While
     * a frame is being sent nothing new is taken: the next frame would start
     * sending the held one, which has to wait its turn.
     */
    private fun signalReadiness() {
        if (released || ending || endPending) return
        val free = freeTextures.size + (TEXTURE_COUNT - allTextures.size)
        val available = if (sending != null) 0 else free
        while (readySignals < available) {
            readySignals++
            inputListener.onReadyToAcceptInputFrame()
        }
    }

    private fun reportError(error: Exception) {
        val wrapped = if (error is VideoFrameProcessingException) error else VideoFrameProcessingException.from(error)
        errorListenerExecutor.execute { errorListener.onError(wrapped) }
    }

    private companion object {
        const val TEXTURE_COUNT = 2

        const val VERTEX_SHADER = """
attribute vec4 aFramePosition;
varying vec2 vTexSamplingCoord;
void main() {
  gl_Position = aFramePosition;
  vTexSamplingCoord = vec2(aFramePosition.x * 0.5 + 0.5, aFramePosition.y * 0.5 + 0.5);
}
"""

        // A plain copy: high precision where the GPU has it, so the sampling
        // stays on texel centres on 4K frames.
        const val FRAGMENT_SHADER = """
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
uniform sampler2D uTexSampler;
varying vec2 vTexSamplingCoord;
void main() {
  gl_FragColor = texture2D(uTexSampler, vTexSamplingCoord);
}
"""
    }
}
