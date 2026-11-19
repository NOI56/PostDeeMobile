package com.postdee.postdee_mobile

import android.content.Intent
import android.provider.MediaStore
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalVideoPickerTest {
    @Test
    fun recognizesVideoGalleryRequestsForTheLocalThumbnailPicker() {
        for (action in listOf(Intent.ACTION_GET_CONTENT, MediaStore.ACTION_PICK_IMAGES, Intent.ACTION_OPEN_DOCUMENT)) {
            assertTrue(isVideoGalleryRequest(action, "video/*"))
        }
    }

    @Test
    fun leavesImageSelectionCaptureAndExternalIntentsAlone() {
        assertFalse(isVideoGalleryRequest(Intent.ACTION_GET_CONTENT, "image/*"))
        assertFalse(isVideoGalleryRequest(Intent.ACTION_GET_CONTENT, "*/*"))
        assertFalse(isVideoGalleryRequest(MediaStore.ACTION_VIDEO_CAPTURE, "video/*"))
        assertFalse(isVideoGalleryRequest(Intent.ACTION_VIEW, "video/*"))
    }
}
