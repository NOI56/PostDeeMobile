package com.postdee.postdee_mobile

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/**
 * The `render` arguments exactly as `MediaRenderRequest.toArguments()` in
 * `native_media_render.dart` sends them through Flutter's standard codec:
 * Dart ints arrive as Int (or Long past 32 bits), doubles as Double, lists
 * and maps as java.util collections.
 */
class MediaRenderRequestTest {
    @get:Rule
    val folder = TemporaryFolder()

    private lateinit var first: File
    private lateinit var second: File
    private lateinit var logo: File
    private lateinit var output: File

    @Before
    fun createFiles() {
        first = folder.newFile("first clip.mp4").apply { writeBytes(byteArrayOf(1, 2, 3)) }
        second = folder.newFile("second.mov").apply { writeBytes(byteArrayOf(4, 5)) }
        logo = folder.newFile("logo.png").apply { writeBytes(byteArrayOf(6)) }
        output = File(folder.root, "render-1.mp4")
    }

    /** Every field `toArguments()` can send. */
    private fun fullArgs(): MutableMap<String, Any?> = mutableMapOf(
        "id" to "render-1",
        "outputPath" to output.path,
        "items" to listOf(
            mapOf("inputPath" to first.path, "startUs" to 0, "endUs" to 5_000_000),
            mapOf(
                "inputPath" to second.path,
                "startUs" to 1_500_000,
                "endUs" to 3_000_000_000L,
                "crop" to mapOf("left" to 0.125, "top" to 0.0, "width" to 0.75, "height" to 1.0),
            ),
        ),
        "fit" to "fit",
        "width" to 1080,
        "height" to 1080,
        "canvasWidth" to 1080,
        "canvasHeight" to 1920,
        "frameRate" to 30,
        "videoBitrate" to 8_000_000,
        "audio" to mapOf(
            "mode" to "aac",
            "bitrate" to 192_000,
            "sampleRate" to 48_000,
            "channels" to 2,
            "silenceForSilentItems" to true,
        ),
        "overlay" to mapOf(
            "pngPath" to logo.path,
            "widthPx" to 240,
            "marginRightPx" to 32,
            "marginBottomPx" to 32,
            "alpha" to 0.72,
        ),
    )

    /** Only what `toArguments()` always sends. */
    private fun minimalArgs(): MutableMap<String, Any?> = mutableMapOf(
        "id" to "render-2",
        "outputPath" to output.path,
        "items" to listOf(mapOf("inputPath" to first.path, "startUs" to 0, "endUs" to 59_000_000)),
        "fit" to "stretch",
        "width" to 1080,
        "height" to 1920,
        "frameRate" to 60,
        "videoBitrate" to 12_000_000,
        "audio" to mapOf("mode" to "copy", "bitrate" to 192_000, "silenceForSilentItems" to false),
    )

    private fun MutableMap<String, Any?>.withAudio(change: MutableMap<String, Any?>.() -> Unit) = apply {
        put("audio", (get("audio") as Map<*, *>).entries.associate { it.key as String to it.value }.toMutableMap().apply(change))
    }

    private fun MutableMap<String, Any?>.withOverlay(change: MutableMap<String, Any?>.() -> Unit) = apply {
        put("overlay", (get("overlay") as Map<*, *>).entries.associate { it.key as String to it.value }.toMutableMap().apply(change))
    }

    private fun MutableMap<String, Any?>.withItem(index: Int, change: MutableMap<String, Any?>.() -> Unit) = apply {
        val items = (get("items") as List<*>).map { item ->
            (item as Map<*, *>).entries.associate { it.key as String to it.value }.toMutableMap()
        }
        items[index].change()
        put("items", items)
    }

    private fun assertInvalid(arguments: Any?, reasonPart: String) {
        try {
            MediaRenderRequest.parse(arguments)
            fail("Expected the arguments to be rejected: $reasonPart")
        } catch (error: MediaRenderRequest.InvalidException) {
            assertTrue(error.message.orEmpty(), error.message.orEmpty().contains(reasonPart))
        }
    }

    @Test
    fun readsEveryFieldOfAFullRequest() {
        val request = MediaRenderRequest.parse(fullArgs())

        assertEquals("render-1", request.id)
        assertEquals(output.path, request.outputPath)
        assertEquals(
            listOf(
                MediaRenderRequest.Item(first.path, 0, 5_000_000, null),
                MediaRenderRequest.Item(
                    second.path,
                    1_500_000,
                    3_000_000_000L,
                    MediaRenderRequest.Crop(0.125, 0.0, 0.75, 1.0),
                ),
            ),
            request.items,
        )
        assertEquals(MediaRenderRequest.Fit.FIT, request.fit)
        assertEquals(1080, request.width)
        assertEquals(1080, request.height)
        assertEquals(1080, request.canvasWidth)
        assertEquals(1920, request.canvasHeight)
        assertEquals(1080, request.outputWidth)
        assertEquals(1920, request.outputHeight)
        assertEquals(30, request.frameRate)
        assertEquals(8_000_000, request.videoBitrate)
        assertEquals(
            MediaRenderRequest.Audio(MediaRenderRequest.AudioMode.AAC, 192_000, 48_000, 2, true),
            request.audio,
        )
        assertEquals(MediaRenderRequest.Overlay(logo.path, 240, 32, 32, 0.72), request.overlay)
    }

    @Test
    fun readsAMinimalRequest() {
        val request = MediaRenderRequest.parse(minimalArgs())

        assertEquals(MediaRenderRequest.Fit.STRETCH, request.fit)
        assertNull(request.canvasWidth)
        assertNull(request.canvasHeight)
        assertEquals(1080, request.outputWidth)
        assertEquals(1920, request.outputHeight)
        assertNull(request.overlay)
        assertNull(request.items.single().crop)
        assertEquals(
            MediaRenderRequest.Audio(MediaRenderRequest.AudioMode.COPY, 192_000, null, null, false),
            request.audio,
        )
    }

    @Test
    fun readsSilenceAndAudioNone() {
        val request = MediaRenderRequest.parse(
            minimalArgs().withAudio {
                put("mode", "none")
                remove("silenceForSilentItems")
            },
        )

        assertEquals(MediaRenderRequest.AudioMode.NONE, request.audio.mode)
        assertFalse(request.audio.silenceForSilentItems)
    }

    @Test
    fun acceptsWholeDoublesAndIntegerFractions() {
        val request = MediaRenderRequest.parse(
            fullArgs()
                .withItem(0) { put("endUs", 5_000_000.0) }
                .withItem(1) { put("crop", mapOf("left" to 0, "top" to 0, "width" to 1, "height" to 1)) }
                .withOverlay { put("alpha", 1) },
        )

        assertEquals(5_000_000L, request.items[0].endUs)
        assertEquals(MediaRenderRequest.Crop(0.0, 0.0, 1.0, 1.0), request.items[1].crop)
        assertEquals(1.0, request.overlay!!.alpha, 0.0)
        assertInvalid(fullArgs().withItem(0) { put("startUs", 1.5) }, "startUs")
        assertInvalid(fullArgs().withItem(0) { put("endUs", Double.NaN) }, "endUs")
        assertInvalid(fullArgs().withItem(0) { put("endUs", "5000000") }, "endUs")
    }

    @Test
    fun rejectsBadIds() {
        assertInvalid(null, "map")
        assertInvalid(listOf("render-1"), "map")
        assertInvalid(fullArgs().apply { remove("id") }, "id")
        assertInvalid(fullArgs().apply { put("id", "") }, "id")
        assertInvalid(fullArgs().apply { put("id", "x".repeat(65)) }, "id")
        assertEquals("x".repeat(64), MediaRenderRequest.parse(fullArgs().apply { put("id", "x".repeat(64)) }).id)
    }

    @Test
    fun rejectsUnsafeOutputs() {
        assertInvalid(fullArgs().apply { put("outputPath", "render-1.mp4") }, "absolute")
        assertInvalid(fullArgs().apply { put("outputPath", File(folder.root, "render-1.mov").path) }, ".mp4")
        assertInvalid(fullArgs().apply { put("outputPath", first.path.replace(".mp4", ".mp4")) }, "already exists")
        assertInvalid(
            fullArgs().apply { put("outputPath", File(folder.root, "missing/render-1.mp4").path) },
            "folder",
        )
    }

    @Test
    fun rejectsBadItemLists() {
        assertInvalid(fullArgs().apply { remove("items") }, "items")
        assertInvalid(fullArgs().apply { put("items", emptyList<Any>()) }, "items")
        val piece = mapOf("inputPath" to first.path, "startUs" to 0, "endUs" to 1_000_000)
        assertInvalid(minimalArgs().withAudio { put("mode", "aac") }.apply { put("items", List(33) { piece }) }, "items")
        assertEquals(32, MediaRenderRequest.parse(fullArgs().apply { put("items", List(32) { piece }) }).items.size)
        assertInvalid(fullArgs().apply { put("items", listOf("piece")) }, "items[0]")
    }

    @Test
    fun rejectsMissingOrRelativeInputs() {
        assertInvalid(fullArgs().withItem(1) { put("inputPath", "clips/second.mov") }, "items[1].inputPath")
        assertInvalid(fullArgs().withItem(0) { put("inputPath", File(folder.root, "missing.mp4").path) }, "items[0].inputPath")
        assertInvalid(fullArgs().withItem(0) { put("inputPath", folder.root.path) }, "items[0].inputPath")
        assertInvalid(fullArgs().withItem(0) { remove("inputPath") }, "items[0].inputPath")
    }

    @Test
    fun rejectsBadTimes() {
        assertInvalid(fullArgs().withItem(0) { put("startUs", -1) }, "startUs")
        assertInvalid(fullArgs().withItem(0) { put("startUs", 5_000_000) }, "startUs")
        assertInvalid(fullArgs().withItem(0) { put("startUs", 6_000_000) }, "startUs")
        assertInvalid(fullArgs().withItem(0) { remove("endUs") }, "endUs")
    }

    @Test
    fun rejectsCropsOutsideThePicture() {
        fun crop(left: Any?, top: Any?, width: Any?, height: Any?) =
            fullArgs().withItem(1) { put("crop", mapOf("left" to left, "top" to top, "width" to width, "height" to height)) }

        assertInvalid(crop(-0.1, 0.0, 0.5, 0.5), "crop.left")
        assertInvalid(crop(0.0, 1.5, 0.5, 0.5), "crop.top")
        assertInvalid(crop(0.0, 0.0, 0.0, 0.5), "crop.width")
        assertInvalid(crop(0.0, 0.0, 0.5, 0.0), "crop.height")
        assertInvalid(crop(0.6, 0.0, 0.5, 0.5), "inside")
        assertInvalid(crop(0.0, 0.6, 0.5, 0.5), "inside")
        assertInvalid(crop(0.0, 0.0, Double.NaN, 0.5), "crop.width")
        assertInvalid(crop("0", 0.0, 0.5, 0.5), "crop.left")
        assertInvalid(fullArgs().withItem(1) { put("crop", "full") }, "crop")
        // Float noise at the edge is fine.
        assertEquals(
            0.5000000001,
            MediaRenderRequest.parse(crop(0.5, 0.0, 0.5000000001, 1.0)).items[1].crop!!.width,
            0.0,
        )
    }

    @Test
    fun rejectsBadFitAndSizes() {
        assertInvalid(fullArgs().apply { put("fit", "FIT") }, "fit")
        assertInvalid(fullArgs().apply { remove("fit") }, "fit")
        assertInvalid(fullArgs().apply { put("width", 1081) }, "width")
        assertInvalid(fullArgs().apply { put("width", 0) }, "width")
        assertInvalid(fullArgs().apply { put("height", 4098) }, "height")
        assertInvalid(fullArgs().apply { remove("height") }, "height")
        assertEquals(2, MediaRenderRequest.parse(minimalArgs().apply { put("width", 2) }).width)
        assertEquals(4096, MediaRenderRequest.parse(minimalArgs().apply { put("height", 4096) }).height)
    }

    @Test
    fun rejectsBadCanvases() {
        assertInvalid(fullArgs().apply { remove("canvasHeight") }, "together")
        assertInvalid(fullArgs().apply { remove("canvasWidth") }, "together")
        assertInvalid(fullArgs().apply { put("canvasWidth", 1078) }, "canvasWidth")
        assertInvalid(fullArgs().apply { put("canvasHeight", 1078) }, "canvasHeight")
        assertInvalid(fullArgs().apply { put("canvasHeight", 1921) }, "canvasHeight")
        assertInvalid(fullArgs().apply { put("canvasHeight", 4098) }, "canvasHeight")
        val same = MediaRenderRequest.parse(fullArgs().apply { put("canvasHeight", 1080) })
        assertEquals(1080, same.outputHeight)
    }

    @Test
    fun rejectsBadRatesAndBitrates() {
        assertInvalid(fullArgs().apply { put("frameRate", 0) }, "frameRate")
        assertInvalid(fullArgs().apply { put("frameRate", 121) }, "frameRate")
        assertInvalid(fullArgs().apply { put("frameRate", 29.97) }, "frameRate")
        assertEquals(120, MediaRenderRequest.parse(fullArgs().apply { put("frameRate", 120) }).frameRate)
        assertInvalid(fullArgs().apply { put("videoBitrate", 99_999) }, "videoBitrate")
        assertInvalid(fullArgs().apply { put("videoBitrate", 100_000_001) }, "videoBitrate")
    }

    @Test
    fun rejectsBadAudio() {
        assertInvalid(fullArgs().apply { remove("audio") }, "audio")
        assertInvalid(fullArgs().withAudio { put("mode", "AAC") }, "audio.mode")
        assertInvalid(fullArgs().withAudio { put("bitrate", 31_999) }, "audio.bitrate")
        assertInvalid(fullArgs().withAudio { put("bitrate", 512_001) }, "audio.bitrate")
        assertInvalid(fullArgs().withAudio { remove("bitrate") }, "audio.bitrate")
        assertInvalid(fullArgs().withAudio { put("sampleRate", 22_050) }, "audio.sampleRate")
        assertInvalid(fullArgs().withAudio { put("channels", 6) }, "audio.channels")
        assertInvalid(fullArgs().withAudio { put("channels", 0) }, "audio.channels")
        assertInvalid(fullArgs().withAudio { put("silenceForSilentItems", "yes") }, "silenceForSilentItems")
        assertEquals(16_000, MediaRenderRequest.parse(fullArgs().withAudio { put("sampleRate", 16_000) }).audio.sampleRate)
        assertEquals(44_100, MediaRenderRequest.parse(fullArgs().withAudio { put("sampleRate", 44_100) }).audio.sampleRate)
        assertEquals(1, MediaRenderRequest.parse(fullArgs().withAudio { put("channels", 1) }).audio.channels)
    }

    @Test
    fun copiedSoundNeedsExactlyOnePiece() {
        assertInvalid(fullArgs().withAudio { put("mode", "copy") }, "exactly one item")
        assertEquals(
            MediaRenderRequest.AudioMode.COPY,
            MediaRenderRequest.parse(minimalArgs()).audio.mode,
        )
    }

    @Test
    fun rejectsBadOverlays() {
        assertInvalid(fullArgs().apply { put("overlay", "logo") }, "overlay")
        assertInvalid(fullArgs().withOverlay { put("pngPath", "logo.png") }, "overlay.pngPath")
        assertInvalid(fullArgs().withOverlay { put("pngPath", File(folder.root, "none.png").path) }, "overlay.pngPath")
        assertInvalid(fullArgs().withOverlay { put("widthPx", 0) }, "overlay.widthPx")
        assertInvalid(fullArgs().withOverlay { put("widthPx", 4097) }, "overlay.widthPx")
        assertInvalid(fullArgs().withOverlay { put("marginRightPx", -1) }, "overlay.marginRightPx")
        assertInvalid(fullArgs().withOverlay { put("marginBottomPx", 4097) }, "overlay.marginBottomPx")
        assertInvalid(fullArgs().withOverlay { put("alpha", 1.01) }, "overlay.alpha")
        assertInvalid(fullArgs().withOverlay { put("alpha", -0.01) }, "overlay.alpha")
        assertInvalid(fullArgs().withOverlay { remove("alpha") }, "overlay.alpha")
    }

    @Test
    fun cropsBecomeMedia3NormalisedCoordinates() {
        val ndc = MediaRenderRequest.Crop(0.1, 0.2, 0.5, 0.6).toNdc()

        // Crop(left, right, bottom, top), y up.
        assertEquals(-0.8f, ndc[0], 1e-6f)
        assertEquals(0.2f, ndc[1], 1e-6f)
        assertEquals(-0.6f, ndc[2], 1e-6f)
        assertEquals(0.6f, ndc[3], 1e-6f)
        val whole = MediaRenderRequest.Crop(0.0, 0.0, 1.0, 1.0).toNdc()
        assertEquals(listOf(-1f, 1f, -1f, 1f), whole.toList())
    }

    @Test
    fun messagesNeverCarryPathsOrFileNames() {
        val inputPath = "/data/user/0/com.postdee.postdee_mobile.staging/cache/picked_clips/My Holiday.mp4"
        val text = MediaRenderText.safeText(
            "open failed for $inputPath and file:///storage/emulated/0/x.mp4; codec video/avc 1920/1080",
            listOf(inputPath, "My Holiday.mp4"),
        )

        assertFalse(text, text.contains("/data"))
        assertFalse(text, text.contains("Holiday"))
        assertTrue(text, text.contains("video/avc"))
        assertTrue(text.length <= 200)
    }
}
