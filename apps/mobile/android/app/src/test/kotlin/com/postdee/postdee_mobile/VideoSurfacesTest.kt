package com.postdee.postdee_mobile

import io.flutter.plugins.videoplayer.DecoderReport
import io.flutter.plugins.videoplayer.VideoSurfaces
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Which phones get the older video surface (owner report 2026-12-19, OPPO A15). */
class VideoSurfacesTest {
    @Test
    fun aMediaTekPhoneOnAndroid10GetsASurfaceTexture() {
        assertTrue(VideoSurfaces.needsSurfaceTexture(29, "mt6765", "MT6765"))
        assertTrue(VideoSurfaces.needsSurfaceTexture(29, "unknown", "MT6785"))
        // The property may be hidden from the app: the A15's chip is known.
        assertTrue(VideoSurfaces.needsSurfaceTexture(29, "MT6765", ""))
        assertTrue(VideoSurfaces.needsSurfaceTexture(29, "mt6765", null))
    }

    @Test
    fun otherPhonesKeepFluttersOwnChoice() {
        // Flutter may draw these with Vulkan, which cannot show a SurfaceTexture.
        assertFalse(VideoSurfaces.needsSurfaceTexture(29, "qcom", ""))
        assertFalse(VideoSurfaces.needsSurfaceTexture(29, "mt6785", null))
        assertFalse(VideoSurfaces.needsSurfaceTexture(29, null, null))
        assertFalse(VideoSurfaces.needsSurfaceTexture(28, "mt6765", "MT6765"))
        assertFalse(VideoSurfaces.needsSurfaceTexture(30, "mt6765", "MT6765"))
        assertFalse(VideoSurfaces.needsSurfaceTexture(31, "mt6765", "MT6765"))
    }

    @Test
    fun softwareDecodersAreKnownByName() {
        for (name in listOf("OMX.google.h264.decoder", "c2.android.avc.decoder")) {
            assertTrue(name, DecoderReport.isSoftware(name))
        }
        for (name in listOf("OMX.MTK.VIDEO.DECODER.AVC", "c2.mtk.avc.decoder", "OMX.qcom.video.decoder.avc", null)) {
            assertFalse("$name", DecoderReport.isSoftware(name))
        }
    }
}
