package com.postdee.postdee_mobile

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** What the sending notification reads from Dart (postdee_background_send.dart). */
class BackgroundSendContentTest {
    @Test
    fun percentIsKeptBetweenZeroAndAHundred() {
        assertEquals(40, BackgroundSendService.Content.of("t", "x", 40).percent)
        assertEquals(100, BackgroundSendService.Content.of("t", "x", 140).percent)
        assertEquals(0, BackgroundSendService.Content.of("t", "x", 0).percent)
    }

    @Test
    fun aMissingOrNegativePercentShowsAMovingBar() {
        assertNull(BackgroundSendService.Content.of("t", "x", null).percent)
        // The start intent stores "no percent" as -1.
        assertNull(BackgroundSendService.Content.of("t", "x", -1).percent)
    }

    @Test
    fun missingTextsBecomeEmpty() {
        val content = BackgroundSendService.Content.of(null, null, 5)
        assertEquals("", content.title)
        assertEquals("", content.text)
    }

    @Test
    fun aNoticeNeedsATitle() {
        assertNull(BackgroundSendService.Notice.of(null, "text", true))
        assertNull(BackgroundSendService.Notice.of(" ", "text", true))
    }

    @Test
    fun aNoticeNeedsAttentionOnlyWhenDartSaysSo() {
        val failed = BackgroundSendService.Notice.of("Could not send post", "Try again", true)!!
        assertTrue(failed.needsAttention)
        assertEquals("Try again", failed.text)
        val received = BackgroundSendService.Notice.of("PostDee has your post", null, null)!!
        assertFalse(received.needsAttention)
        assertEquals("", received.text)
    }
}
