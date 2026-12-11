package com.postdee.postdee_mobile

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** When Media3 may change the encoded size, and how codec sizes are rounded. */
class Media3EncoderSizeTest {
    @Test
    fun fallbackStaysWhenAnEncoderKeepsTheExactSize() {
        // Galaxy A06, POCO M6 Pro: Media3's own sizing keeps 1080x1920.
        assertTrue(Media3EncoderSize.keepsExactSize(1080, 1920, listOf(1080 to 1920)))
        assertTrue(Media3EncoderSize.keepsExactSize(1080, 1920, listOf(null, 816 to 1440, 1080 to 1920)))
    }

    @Test
    fun fallbackGoesWhenMedia3WouldShrinkThePicture() {
        // OPPO A79 5G and A38 (816x1440), Galaxy A10 (594x1056), Test Lab 2026-12-11.
        assertFalse(Media3EncoderSize.keepsExactSize(1080, 1920, listOf(816 to 1440)))
        assertFalse(Media3EncoderSize.keepsExactSize(1080, 1920, listOf(594 to 1056)))
        // A 16-pixel grid makes 1080 into 1088: still not the size asked for.
        assertFalse(Media3EncoderSize.keepsExactSize(1080, 1920, listOf(1088 to 1920)))
        // An encoder with no size at all, or no encoder.
        assertFalse(Media3EncoderSize.keepsExactSize(1080, 1920, listOf(null)))
        assertFalse(Media3EncoderSize.keepsExactSize(1080, 1920, emptyList()))
    }

    @Test
    fun landscapeIsJudgedTheWayItIsEncoded() {
        assertTrue(Media3EncoderSize.keepsExactSize(1920, 1080, listOf(1920 to 1080)))
        assertFalse(Media3EncoderSize.keepsExactSize(1080, 1920, listOf(1920 to 1080)))
    }

    @Test
    fun sizesRoundUpToTheCodecGrid() {
        assertEquals(1088, Media3EncoderSize.alignedUp(1080, 16))
        assertEquals(1920, Media3EncoderSize.alignedUp(1920, 16))
        assertEquals(1080, Media3EncoderSize.alignedUp(1080, 2))
        assertEquals(1081, Media3EncoderSize.alignedUp(1081, 1))
        assertEquals(1081, Media3EncoderSize.alignedUp(1081, 0))
        assertEquals(1082, Media3EncoderSize.alignedUp(1081, 2))
    }
}
