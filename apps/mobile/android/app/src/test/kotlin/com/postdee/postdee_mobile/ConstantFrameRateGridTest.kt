package com.postdee.postdee_mobile

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.roundToLong
import kotlin.random.Random

class ConstantFrameRateGridTest {
    /** A source frame: which piece it belongs to and its time on the output timeline. */
    private data class Frame(val index: Int, val timeUs: Long)

    /**
     * Feeds each piece's frames and its end to [grid], the way the shader
     * program does, and returns the source frame index shown at every output
     * tick, checking the ticks come out in order without gaps.
     */
    private fun shownFrames(grid: ConstantFrameRateGrid, pieces: List<List<Long>>): List<Int> {
        val shown = ArrayList<Int>()
        var next = 0
        fun emit(ticks: LongRange, frame: Int) {
            for (tick in ticks) {
                assertEquals("ticks come in order", shown.size.toLong(), tick)
                shown.add(frame)
            }
        }
        for (piece in pieces) {
            var held = -1
            for (timeUs in piece) {
                val ticks = grid.onFrame(timeUs)
                if (held < 0) assertTrue("a piece's first frame covers nothing yet", ticks.isEmpty())
                emit(ticks, held)
                held = next++
            }
            val ticks = grid.onEndOfItem()
            if (held >= 0) emit(ticks, held) else assertTrue(ticks.isEmpty())
        }
        return shown
    }

    /**
     * The source frame nearest to every output tick of one piece, found by
     * brute force (ties go to the later frame).
     */
    private fun nearestFrames(frames: List<Long>, frameRate: Int, ticks: Int): List<Int> =
        (0 until ticks).map { tick ->
            val time = tick * 1_000_000.0 / frameRate
            var best = 0
            for (index in frames.indices) {
                if (Math.abs(frames[index] - time) <= Math.abs(frames[best] - time)) best = index
            }
            best
        }

    private fun evenFrames(fps: Double, fromUs: Long, untilUs: Long): List<Long> {
        val frames = ArrayList<Long>()
        var index = 0
        while (true) {
            val time = fromUs + (index * 1_000_000.0 / fps).roundToLong()
            if (time >= untilUs) return frames
            frames.add(time)
            index++
        }
    }

    @Test
    fun variableRateInputGivesExactlyRoundDurationTimesRateFrames() {
        // A phone's "60 FPS" recording: 58.9 FPS on average with jitter.
        val random = Random(7)
        val durationUs = 10_013_000L
        val frames = ArrayList<Long>()
        var time = 0.0
        while (true) {
            val jittered = (time + random.nextDouble(-3_000.0, 3_000.0)).coerceAtLeast(0.0).roundToLong()
            if (jittered >= durationUs) break
            if (frames.isEmpty() || jittered > frames.last()) frames.add(jittered)
            time += 1_000_000.0 / 58.9
        }
        val grid = ConstantFrameRateGrid(60, listOf(durationUs))

        val shown = shownFrames(grid, listOf(frames))

        assertEquals(Math.round(durationUs / 1e6 * 60), grid.totalFrames)
        assertEquals(601L, grid.totalFrames)
        assertEquals(grid.totalFrames, shown.size.toLong())
        assertEquals(grid.totalFrames, grid.nextTick)
        // Every tick shows the source frame nearest to it, never going back.
        assertEquals(nearestFrames(frames, 60, shown.size), shown)
        assertEquals(shown.sorted(), shown)
    }

    @Test
    fun outputTimesAreExactOnTheGrid() {
        val grid = ConstantFrameRateGrid(60, listOf(2_000_000))

        assertEquals(0L, grid.timeUsOf(0))
        assertEquals(16_667L, grid.timeUsOf(1))
        assertEquals(33_333L, grid.timeUsOf(2))
        assertEquals(1_000_000L, grid.timeUsOf(60))
        // The MP4 muxer keeps video in 90 kHz units: every tick lands on an
        // exact multiple of 1500 there, so the stream rate is exactly 60.
        for (tick in 0L..120L) {
            assertEquals(tick * 1500, Math.round(grid.timeUsOf(tick) * 90_000 / 1e6))
        }
        assertEquals(100_000L, ConstantFrameRateGrid(30, listOf(1)).timeUsOf(3))
    }

    @Test
    fun slowerSourcesHaveFramesRepeated() {
        // 24 FPS to 30 FPS: 48 frames become 60 pictures, none dropped.
        val grid = ConstantFrameRateGrid(30, listOf(2_000_000))
        val frames = evenFrames(24.0, 0, 2_000_000)

        val shown = shownFrames(grid, listOf(frames))

        assertEquals(60, shown.size)
        assertEquals((0 until 48).toList(), shown.distinct())
        val counts = shown.groupingBy { it }.eachCount()
        assertTrue(counts.values.all { it == 1 || it == 2 })
        assertEquals(12, counts.values.count { it == 2 })
        // A 1.25x repeat: one frame in every four shows twice.
        for (group in 0 until 12) {
            assertEquals(5, (0 until 4).sumOf { counts.getValue(group * 4 + it) })
        }
        assertEquals(nearestFrames(frames, 30, 60), shown)
    }

    @Test
    fun fasterSourcesHaveFramesDropped() {
        // 120 FPS to 60 FPS keeps every second frame, each shown once.
        val grid = ConstantFrameRateGrid(60, listOf(1_000_000))
        val frames = evenFrames(120.0, 0, 1_000_000)

        val shown = shownFrames(grid, listOf(frames))

        assertEquals(60, shown.size)
        assertEquals((0 until 120 step 2).toList(), shown)
        assertEquals(nearestFrames(frames, 60, 60), shown)
    }

    @Test
    fun nonMultipleRatesPickTheNearestFrame() {
        // 50 FPS to 30 FPS and 25 FPS to 60 FPS.
        for ((sourceFps, rate) in listOf(50.0 to 30, 25.0 to 60, 29.97 to 30, 59.94 to 60)) {
            val grid = ConstantFrameRateGrid(rate, listOf(3_000_000))
            val frames = evenFrames(sourceFps, 0, 3_000_000)

            val shown = shownFrames(grid, listOf(frames))

            assertEquals(rate * 3, shown.size)
            assertEquals("$sourceFps to $rate", nearestFrames(frames, rate, rate * 3), shown)
        }
    }

    @Test
    fun sameRateSourcesKeepEveryFrameOnce() {
        val grid = ConstantFrameRateGrid(30, listOf(3_000_000))

        val shown = shownFrames(grid, listOf(evenFrames(30.0, 0, 3_000_000)))

        assertEquals((0 until 90).toList(), shown)
    }

    @Test
    fun piecesJoinOnTheGrid() {
        // 2.5 s of 30 FPS, then 1.5 s of 25 FPS starting where the first ends.
        val grid = ConstantFrameRateGrid(30, listOf(2_500_000, 1_500_000))
        val first = evenFrames(30.0, 0, 2_500_000)
        val second = evenFrames(25.0, 2_500_000, 4_000_000)

        val shown = shownFrames(grid, listOf(first, second))

        assertEquals(120, shown.size)
        assertEquals(120L, grid.totalFrames)
        // The first piece fills ticks 0 to 74; the second starts at tick 75.
        assertTrue(shown.take(75).all { it < first.size })
        assertEquals(first.size, shown[75])
        assertEquals(first.size - 1, shown[74])
        assertTrue(shown.drop(75).all { it >= first.size })
    }

    @Test
    fun aPieceEndingEarlyHoldsItsLastFrameToItsEnd() {
        // The first piece's frames stop at 1.0 s but the piece is 2 s long.
        val grid = ConstantFrameRateGrid(30, listOf(2_000_000, 1_000_000))
        val first = evenFrames(30.0, 0, 1_000_000)
        val second = evenFrames(30.0, 2_000_000, 3_000_000)

        val shown = shownFrames(grid, listOf(first, second))

        assertEquals(90, shown.size)
        assertTrue(shown.subList(29, 60).all { it == first.size - 1 })
        assertEquals(first.size, shown[60])
    }

    @Test
    fun theLastFrameFillsToTheEnd() {
        val grid = ConstantFrameRateGrid(30, listOf(3_000_000))
        val frames = evenFrames(30.0, 0, 1_000_000)

        val shown = shownFrames(grid, listOf(frames))

        assertEquals(90, shown.size)
        assertTrue(shown.drop(29).all { it == 29 })
    }

    @Test
    fun aLateFirstFrameStillFillsFromZero() {
        val grid = ConstantFrameRateGrid(30, listOf(1_000_000))

        val shown = shownFrames(grid, listOf(evenFrames(30.0, 50_000, 1_000_000)))

        assertEquals(30, shown.size)
        assertEquals(0, shown[0])
    }

    @Test
    fun aPieceWithoutFramesLeavesItsTicksToTheNextPiece() {
        val grid = ConstantFrameRateGrid(30, listOf(1_000_000, 1_000_000))

        val shown = shownFrames(grid, listOf(emptyList(), evenFrames(30.0, 1_000_000, 2_000_000)))

        assertEquals(60, shown.size)
        assertTrue(shown.take(31).all { it == 0 })
    }

    @Test
    fun framesPastAPieceEndDoNotRunIntoTheNextPiece() {
        val grid = ConstantFrameRateGrid(30, listOf(1_000_000, 1_000_000))
        // A stray frame stamped after the first piece's end.
        val first = evenFrames(30.0, 0, 1_000_000) + 1_400_000L
        val second = evenFrames(30.0, 1_000_000, 2_000_000)

        val shown = shownFrames(grid, listOf(first, second))

        assertEquals(60, shown.size)
        assertEquals(first.size, shown[30])
    }

    @Test
    fun repeatedOrBackwardsTimesDropTheEarlierFrame() {
        val grid = ConstantFrameRateGrid(30, listOf(1_000_000))
        val frames = listOf(0L, 33_333L, 33_333L, 20_000L, 66_667L) + evenFrames(30.0, 100_000, 1_000_000)

        val shown = shownFrames(grid, listOf(frames))

        assertEquals(30, shown.size)
        assertEquals(shown.sorted(), shown)
        // Frames 1 and 2 never show: frame 3 (stamped earlier) replaced them.
        assertEquals(listOf(0, 3, 4), shown.take(3))
    }

    @Test
    fun totalFramesRoundsTheWholeLength() {
        assertEquals(128L, ConstantFrameRateGrid(30, listOf(2_500_000, 1_750_000)).totalFrames)
        assertEquals(1L, ConstantFrameRateGrid(30, listOf(20_000)).totalFrames)
        assertEquals(3_540L, ConstantFrameRateGrid(60, listOf(59_000_000)).totalFrames)
    }

    @Test(expected = IllegalArgumentException::class)
    fun rejectsAZeroFrameRate() {
        ConstantFrameRateGrid(0, listOf(1_000_000))
    }

    @Test(expected = IllegalArgumentException::class)
    fun rejectsNoPieces() {
        ConstantFrameRateGrid(30, emptyList())
    }

    @Test(expected = IllegalArgumentException::class)
    fun rejectsAnEmptyPiece() {
        ConstantFrameRateGrid(30, listOf(1_000_000, 0))
    }
}
