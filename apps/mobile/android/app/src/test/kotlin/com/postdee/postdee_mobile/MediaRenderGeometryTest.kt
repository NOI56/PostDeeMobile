package com.postdee.postdee_mobile

import org.junit.Assert.assertEquals
import org.junit.Test

/** Where the logo and the black canvas put the picture, against FFmpeg's filters. */
class MediaRenderGeometryTest {
    @Test
    fun logoHeightRoundsLikeFfmpegScaleMinusOne() {
        assertEquals(69, OverlayPlacement.drawnHeight(1000, 287, 240))
        assertEquals(120, OverlayPlacement.drawnHeight(500, 250, 240))
        assertEquals(240, OverlayPlacement.drawnHeight(240, 240, 240))
        // Halves round up (FFmpeg's av_rescale rounds them away from zero).
        assertEquals(1, OverlayPlacement.drawnHeight(4, 1, 2))
        assertEquals(1, OverlayPlacement.drawnHeight(1000, 1, 240))
    }

    @Test
    fun logoAnchorsPutItsTopLeftWhereFfmpegOverlayDoes() {
        for ((frame, logo) in listOf(
            (1080 to 1920) to (240 to 69),
            (1920 to 1080) to (240 to 69),
            (720 to 1280) to (240 to 240),
            (1080 to 1080) to (240 to 31),
        )) {
            val (width, height) = frame
            val (logoWidth, logoHeight) = logo
            val anchors = OverlayPlacement.anchors(width, height, 32, 32)

            val (left, top) = OverlayPlacement.topLeftPixel(width, height, logoWidth, logoHeight, anchors)

            // FFmpeg: overlay=W-w-32:H-h-32.
            assertEquals((width - logoWidth - 32).toDouble(), left, 1e-3)
            assertEquals((height - logoHeight - 32).toDouble(), top, 1e-3)
        }
    }

    @Test
    fun logoAnchorsAreTheBottomRightCorners() {
        val anchors = OverlayPlacement.anchors(1080, 1920, 32, 32)

        assertEquals(-1f + 2f * 1048 / 1080, anchors.backgroundX, 1e-6f)
        assertEquals(-1f + 2f * 32 / 1920, anchors.backgroundY, 1e-6f)
        assertEquals(1f, anchors.overlayX, 0f)
        assertEquals(-1f, anchors.overlayY, 0f)
        val noMargin = OverlayPlacement.anchors(1080, 1920, 0, 0)
        assertEquals(1f, noMargin.backgroundX, 0f)
        assertEquals(-1f, noMargin.backgroundY, 0f)
    }

    /** The picture's left and top pixel on the canvas that [matrix] gives. */
    private fun placement(matrix: FloatArray, canvasWidth: Int, canvasHeight: Int): Pair<Float, Float> {
        // The quad's left edge x = -1 maps to -sx + tx; its top y = 1 to sy + ty.
        val leftNdc = -matrix[0] + matrix[12]
        val topNdc = matrix[5] + matrix[13]
        return (leftNdc + 1) / 2 * canvasWidth to (1 - topNdc) / 2 * canvasHeight
    }

    @Test
    fun canvasKeepsThePicturePixelSizeWhereFfmpegPadPutsIt() {
        val matrix = canvasPaddingMatrix(1080, 608, 1080, 1920)

        assertEquals(1f, matrix[0], 0f)
        assertEquals(608f / 1920f, matrix[5], 1e-7f)
        assertEquals(1f, matrix[10], 0f)
        assertEquals(1f, matrix[15], 0f)
        // FFmpeg: pad=1080:1920:(ow-iw)/2:(oh-ih)/2 puts the picture at y 656.
        val (left, top) = placement(matrix, 1080, 1920)
        assertEquals(0f, left, 1e-3f)
        assertEquals(656f, top, 1e-3f)
        val (narrowLeft, narrowTop) = placement(canvasPaddingMatrix(608, 1080, 1080, 1920), 1080, 1920)
        assertEquals(236f, narrowLeft, 1e-3f)
        assertEquals(420f, narrowTop, 1e-3f)
    }

    @Test
    fun canvasOffsetsRoundDownToEvenLikeFfmpegPad() {
        // (1920 - 810) / 2 = 555; FFmpeg's 4:2:0 pad puts the picture at 554.
        assertEquals(554, canvasPaddingOffset(810, 1920))
        assertEquals(656, canvasPaddingOffset(608, 1920))
        assertEquals(0, canvasPaddingOffset(1078, 1080))
        assertEquals(0, canvasPaddingOffset(1080, 1080))
        val (_, top) = placement(canvasPaddingMatrix(1080, 810, 1080, 1920), 1080, 1920)
        assertEquals(554f, top, 1e-3f)
        val (left, _) = placement(canvasPaddingMatrix(1078, 1920, 1080, 1920), 1080, 1920)
        assertEquals(0f, left, 1e-3f)
        val (oddLeft, oddTop) = placement(canvasPaddingMatrix(1050, 1530, 1080, 1920), 1080, 1920)
        // (1080 - 1050) / 2 = 15 -> 14; (1920 - 1530) / 2 = 195 -> 194.
        assertEquals(14f, oddLeft, 1e-3f)
        assertEquals(194f, oddTop, 1e-3f)
    }

    @Test
    fun shapeKeepingResizeFillsTheBoxWhenTheShapesAgree() {
        // A 1920x1080 picture into today's 1080x608 portrait box (16:9 rounded
        // to even pixels) is stretched by under 1%, exactly as FFmpeg's scale.
        val matrix = shapeKeepingResizeMatrix(1920, 1080, 1080, 608)
        assertEquals(1f, matrix[0], 0f)
        assertEquals(1f, matrix[5], 0f)
        val same = shapeKeepingResizeMatrix(1080, 1920, 1080, 1920)
        assertEquals(1f, same[0], 0f)
        assertEquals(1f, same[5], 0f)
    }

    @Test
    fun shapeKeepingResizeFitsAPictureOfAnotherShapeOnBlack() {
        // The 2026-12-10 Reel: a 2400x1080 game picture into the 864x1920
        // box planned for a clip read as 1080x2400 keeps its shape: full
        // width, 864 * 1080 / 2400 = 388.8 of 1920 rows tall, centred.
        val landscape = shapeKeepingResizeMatrix(2400, 1080, 864, 1920)
        assertEquals(1f, landscape[0], 0f)
        assertEquals(388.8f / 1920f, landscape[5], 1e-6f)
        assertEquals(0f, landscape[12], 0f)
        assertEquals(0f, landscape[13], 0f)
        // A portrait picture into a landscape box: full height, narrower.
        val portrait = shapeKeepingResizeMatrix(1080, 1920, 1920, 1080)
        assertEquals((1080.0 / 1920 / (1920.0 / 1080)).toFloat(), portrait[0], 1e-6f)
        assertEquals(1f, portrait[5], 0f)
    }
}
