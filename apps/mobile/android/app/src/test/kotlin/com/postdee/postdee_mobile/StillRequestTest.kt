package com.postdee.postdee_mobile

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Flutter's still requests and the sizes VideoStills.kt draws them at. */
class StillRequestTest {
    private fun args(
        path: Any? = "/data/user/0/com.postdee/cache/clip.mp4",
        timeMs: Any? = 1500,
        width: Any? = 72,
        height: Any? = 128,
        toleranceMs: Any? = 800,
    ): Map<String, Any?> = mapOf(
        "path" to path,
        "timeMs" to timeMs,
        "width" to width,
        "height" to height,
        "toleranceMs" to toleranceMs,
    )

    @Test
    fun readsARequest() {
        assertEquals(
            StillRequest("/data/user/0/com.postdee/cache/clip.mp4", 1500, 72, 128, 800),
            StillRequest.parse(args()),
        )
        // Dart sends large ints as Long; a missing tolerance means exact.
        assertEquals(
            StillRequest("/storage/clip.mp4", 90_000, 108, 192, 0),
            StillRequest.parse(
                args(
                    path = "/storage/clip.mp4",
                    timeMs = 90_000L,
                    width = 108,
                    height = 192,
                    toleranceMs = null,
                ),
            ),
        )
    }

    @Test
    fun refusesAnythingElse() {
        assertNull(StillRequest.parse(null))
        assertNull(StillRequest.parse("clip.mp4"))
        assertNull(StillRequest.parse(args(path = null)))
        assertNull(StillRequest.parse(args(path = "clip.mp4")))
        assertNull(StillRequest.parse(args(path = "content://media/1")))
        assertNull(StillRequest.parse(args(path = "/clip\u0000.mp4")))
        assertNull(StillRequest.parse(args(timeMs = -1)))
        assertNull(StillRequest.parse(args(timeMs = "1500")))
        assertNull(StillRequest.parse(args(width = 1)))
        assertNull(StillRequest.parse(args(height = 4096)))
        assertNull(StillRequest.parse(args(toleranceMs = -5)))
    }

    @Test
    fun oneExtractorPerFileVersionSizeAndTolerance() {
        val request = StillRequest.parse(args())!!
        val other = StillRequest.parse(args(timeMs = 9000))!!
        assertEquals(request.key(1L, 2L), other.key(1L, 2L))
        assertNotEquals(request.key(1L, 2L), request.key(3L, 2L))
        assertNotEquals(request.key(1L, 2L), request.key(1L, 4L))
        assertNotEquals(
            request.key(1L, 2L),
            StillRequest.parse(args(width = 108, height = 192))!!.key(1L, 2L),
        )
        assertNotEquals(
            request.key(1L, 2L),
            StillRequest.parse(args(toleranceMs = 0))!!.key(1L, 2L),
        )
    }

    @Test
    fun gpuDrawsTheStillDoubledUpToTheLimit() {
        assertEquals(576 to 1024, StillRequest.gpuSize(72, 128))
        assertEquals(432 to 768, StillRequest.gpuSize(108, 192))
        // The crop screen's still is already large: drawn as it is.
        assertEquals(720 to 1280, StillRequest.gpuSize(720, 1280))
        assertEquals(1280 to 720, StillRequest.gpuSize(1280, 720))
    }

    @Test
    fun halvesDownToTheStill() {
        assertEquals(
            listOf(288 to 512, 144 to 256, 72 to 128),
            StillRequest.halvingSteps(576, 1024, 72, 128),
        )
        assertEquals(
            listOf(216 to 384, 108 to 192),
            StillRequest.halvingSteps(432, 768, 108, 192),
        )
        assertEquals(emptyList<Pair<Int, Int>>(), StillRequest.halvingSteps(72, 128, 72, 128))
        // A frame that is not an exact multiple ends on the still's size.
        assertEquals(
            listOf(300 to 500, 150 to 250, 72 to 128),
            StillRequest.halvingSteps(600, 1000, 72, 128),
        )
        assertEquals(listOf(72 to 128), StillRequest.halvingSteps(100, 140, 72, 128))
    }
}
