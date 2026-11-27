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

class ClipCutRequestTest {
    @get:Rule
    val folder = TemporaryFolder()

    private lateinit var input: File
    private lateinit var output: File

    @Before
    fun createFiles() {
        input = folder.newFile("source clip.mp4").apply { writeBytes(byteArrayOf(1, 2, 3)) }
        output = File(folder.root, "part_1.mp4")
    }

    private fun copyArgs(): MutableMap<String, Any?> = mutableMapOf(
        "id" to "cut-1",
        "inputPath" to input.path,
        "outputPath" to output.path,
        "startUs" to 0,
        "endUs" to 59_000_000L,
        "mode" to "copy",
        "videoBitrate" to 8_000_000,
    )

    private fun transcodeArgs(): MutableMap<String, Any?> = copyArgs().apply {
        putAll(
            mapOf(
                "mode" to "transcode",
                "width" to 1080,
                "height" to 1920,
                "frameRate" to 30,
                "dropFrames" to true,
                "audioBitrate" to 128_000,
            ),
        )
    }

    private fun assertInvalid(arguments: Any?, reasonPart: String) {
        try {
            ClipCutRequest.parse(arguments)
            fail("Expected the arguments to be rejected: $reasonPart")
        } catch (error: ClipCutRequest.InvalidException) {
            assertTrue(error.message.orEmpty(), error.message.orEmpty().contains(reasonPart))
        }
    }

    @Test
    fun readsACopyCutWithIntAndLongTimes() {
        val request = ClipCutRequest.parse(copyArgs())

        assertEquals("cut-1", request.id)
        assertEquals(input.path, request.inputPath)
        assertEquals(output.path, request.outputPath)
        assertEquals(0L, request.startUs)
        assertEquals(59_000_000L, request.endUs)
        assertEquals(8_000_000, request.videoBitrate)
        assertNull(request.transcode)
    }

    @Test
    fun copyModeIgnoresTranscodeOnlyValues() {
        val request = ClipCutRequest.parse(copyArgs().apply { put("width", 3) })

        assertNull(request.transcode)
    }

    @Test
    fun readsATranscodeCut() {
        val request = ClipCutRequest.parse(transcodeArgs())

        assertEquals(ClipCutRequest.Transcode(1080, 1920, 30, true, 128_000), request.transcode)
    }

    @Test
    fun missingDropFramesMeansKeepEveryFrame() {
        val request = ClipCutRequest.parse(transcodeArgs().apply { remove("dropFrames") })

        assertFalse(request.transcode!!.dropFrames)
    }

    @Test
    fun acceptsWholeDoublesButNotFractions() {
        assertEquals(2_000_000L, ClipCutRequest.parse(copyArgs().apply { put("startUs", 2_000_000.0) }).startUs)
        assertInvalid(copyArgs().apply { put("startUs", 1.5) }, "startUs")
        assertInvalid(copyArgs().apply { put("endUs", Double.NaN) }, "endUs")
        assertInvalid(copyArgs().apply { put("endUs", "59000000") }, "endUs")
    }

    @Test
    fun rejectsBadIds() {
        assertInvalid(null, "map")
        assertInvalid(listOf("cut-1"), "map")
        assertInvalid(copyArgs().apply { remove("id") }, "id")
        assertInvalid(copyArgs().apply { put("id", "") }, "id")
        assertInvalid(copyArgs().apply { put("id", "x".repeat(65)) }, "id")
        assertEquals("x".repeat(64), ClipCutRequest.parse(copyArgs().apply { put("id", "x".repeat(64)) }).id)
    }

    @Test
    fun rejectsMissingOrRelativeInput() {
        assertInvalid(copyArgs().apply { put("inputPath", "clips/source.mp4") }, "inputPath")
        assertInvalid(copyArgs().apply { put("inputPath", File(folder.root, "missing.mp4").path) }, "inputPath")
        assertInvalid(copyArgs().apply { put("inputPath", folder.root.path) }, "inputPath")
    }

    @Test
    fun rejectsUnsafeOutputs() {
        assertInvalid(copyArgs().apply { put("outputPath", "part_1.mp4") }, "absolute")
        assertInvalid(copyArgs().apply { put("outputPath", File(folder.root, "part_1.mov").path) }, ".mp4")
        assertInvalid(copyArgs().apply { put("outputPath", input.path) }, "already exists")
        assertInvalid(
            copyArgs().apply { put("outputPath", File(folder.root, "missing/part_1.mp4").path) },
            "folder",
        )
    }

    @Test
    fun rejectsBadTimes() {
        assertInvalid(copyArgs().apply { put("startUs", -1) }, "startUs")
        assertInvalid(copyArgs().apply { put("startUs", 59_000_000L) }, "startUs")
        assertInvalid(copyArgs().apply { put("startUs", 60_000_000L) }, "startUs")
    }

    @Test
    fun rejectsBadModeAndBitrates() {
        assertInvalid(copyArgs().apply { put("mode", "COPY") }, "mode")
        assertInvalid(copyArgs().apply { remove("mode") }, "mode")
        assertInvalid(copyArgs().apply { put("videoBitrate", 99_999) }, "videoBitrate")
        assertInvalid(copyArgs().apply { put("videoBitrate", 100_000_001) }, "videoBitrate")
        assertInvalid(transcodeArgs().apply { put("audioBitrate", 31_999) }, "audioBitrate")
        assertInvalid(transcodeArgs().apply { put("audioBitrate", 512_001) }, "audioBitrate")
        assertInvalid(transcodeArgs().apply { remove("audioBitrate") }, "audioBitrate")
    }

    @Test
    fun rejectsBadTranscodeSizes() {
        assertInvalid(transcodeArgs().apply { put("width", 1081) }, "width")
        assertInvalid(transcodeArgs().apply { put("width", 0) }, "width")
        assertInvalid(transcodeArgs().apply { put("height", 4098) }, "height")
        assertInvalid(transcodeArgs().apply { remove("height") }, "height")
        assertInvalid(transcodeArgs().apply { put("frameRate", 0) }, "frameRate")
        assertInvalid(transcodeArgs().apply { put("frameRate", 121) }, "frameRate")
        assertInvalid(transcodeArgs().apply { put("dropFrames", "true") }, "dropFrames")
        assertEquals(2, ClipCutRequest.parse(transcodeArgs().apply { put("width", 2) }).transcode!!.width)
        assertEquals(4096, ClipCutRequest.parse(transcodeArgs().apply { put("height", 4096) }).transcode!!.height)
    }

    @Test
    fun namesEveryTrimOptimizationOutcome() {
        assertEquals("NONE", ClipCutText.optimizationName(0))
        assertEquals("SUCCEEDED", ClipCutText.optimizationName(1))
        assertEquals("ABANDONED_KEYFRAME_PLACEMENT_OPTIMAL_FOR_TRIM", ClipCutText.optimizationName(2))
        assertEquals(
            "ABANDONED_TRIM_AND_TRANSCODING_TRANSFORMATION_REQUESTED",
            ClipCutText.optimizationName(3),
        )
        assertEquals("ABANDONED_OTHER", ClipCutText.optimizationName(4))
        assertEquals("FAILED_EXTRACTION_FAILED", ClipCutText.optimizationName(5))
        assertEquals("FAILED_FORMAT_MISMATCH", ClipCutText.optimizationName(6))
        assertEquals("OTHER_42", ClipCutText.optimizationName(42))
    }

    @Test
    fun messagesNeverCarryPathsOrFileNames() {
        val inputPath = "/data/user/0/com.postdee.postdee_mobile.staging/cache/picked_clips/My Holiday.mp4"
        val text = ClipCutText.safeText(
            "open failed for $inputPath and file:///storage/emulated/0/x.mp4, " +
                "also /data/local/tmp/other.mp4; codec video/avc 1920/1080 My Holiday.mp4",
            listOf(inputPath, "My Holiday.mp4"),
        )

        assertFalse(text, text.contains("/data"))
        assertFalse(text, text.contains("/storage"))
        assertFalse(text, text.contains("Holiday"))
        assertTrue(text, text.contains("video/avc"))
        assertTrue(text, text.contains("1920/1080"))
    }

    @Test
    fun messagesAreShortAndIncludeTheCause() {
        val error = IllegalStateException("Codec failed", RuntimeException("boom " + "x".repeat(400)))
        val text = ClipCutText.safeMessage(error, emptyList())

        assertTrue(text, text.startsWith("Codec failed (RuntimeException: boom"))
        assertEquals(ClipCutText.MAX_MESSAGE_LENGTH, text.length)
    }
}
