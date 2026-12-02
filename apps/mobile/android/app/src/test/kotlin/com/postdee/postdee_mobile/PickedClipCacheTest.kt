package com.postdee.postdee_mobile

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File
import java.nio.file.Files
import java.util.concurrent.ConcurrentHashMap

class PickedClipCacheTest {
    private lateinit var cacheDir: File
    private lateinit var root: File

    @Before
    fun setUp() {
        cacheDir = Files.createTempDirectory("postdee-picked-clips").toFile()
        root = File(cacheDir, "picked_clips")
    }

    @After
    fun tearDown() {
        cacheDir.deleteRecursively()
    }

    /** A cache for one app process; each new set stands for a new start. */
    private fun run(): PickedClipCache =
        PickedClipCache(root, ConcurrentHashMap.newKeySet())

    private fun copyInto(cache: PickedClipCache, bytes: Int = 64): File {
        val directory = cache.newEntry(java.util.UUID.randomUUID().toString())
        directory.mkdirs()
        File(directory, "My Holiday.mp4").writeBytes(ByteArray(bytes) { it.toByte() })
        return directory
    }

    @Test
    fun aNewStartRemovesEveryCopyFromEarlierRuns() {
        val earlier = run()
        val first = copyInto(earlier)
        val second = copyInto(earlier)

        assertEquals(2, run().removeEarlierRuns())

        assertFalse(first.exists())
        assertFalse(second.exists())
        assertTrue(root.exists())
    }

    @Test
    fun copiesMadeInThisRunStayForTheScreensStillUsingThem() {
        val earlierCopy = copyInto(run())
        val current = run()
        val inComposer = copyInto(current)
        val inEditor = copyInto(current)

        assertEquals(1, current.removeEarlierRuns())

        assertFalse(earlierCopy.exists())
        assertTrue(File(inComposer, "My Holiday.mp4").isFile)
        assertTrue(File(inEditor, "My Holiday.mp4").isFile)
        // A second engine in the same process shares the run's record.
        assertEquals(0, current.removeEarlierRuns())
        assertTrue(inComposer.exists())
    }

    @Test
    fun aCopyReservedButNotYetWrittenIsNeverRemoved() {
        val current = run()
        val reserved = current.newEntry("copy-in-progress")

        current.removeEarlierRuns()
        reserved.mkdirs()
        File(reserved, "clip.mp4").writeBytes(byteArrayOf(1))
        current.removeEarlierRuns()

        assertTrue(File(reserved, "clip.mp4").isFile)
    }

    @Test
    fun aDiscardedCopyIsDeletedAndForgotten() {
        val current = run()
        val failed = copyInto(current)

        current.discard(failed)

        assertFalse(failed.exists())
        assertEquals(0, current.removeEarlierRuns())
    }

    @Test
    fun strayFilesAndOldStillsAreRemovedToo() {
        val stills = PickedClipCache(File(cacheDir, "picked_clip_thumbnails"), ConcurrentHashMap.newKeySet())
        stills.root.mkdirs()
        val oldStill = File(stills.root, "old.jpg").apply { writeBytes(byteArrayOf(1)) }
        val stray = File(root.apply { mkdirs() }, "stray.tmp").apply { writeBytes(byteArrayOf(1)) }
        val newStill = stills.newEntry("new.jpg").apply { writeBytes(byteArrayOf(2)) }

        assertEquals(1, stills.removeEarlierRuns())
        assertEquals(1, run().removeEarlierRuns())

        assertFalse(oldStill.exists())
        assertFalse(stray.exists())
        assertTrue(newStill.isFile)
    }

    @Test
    fun onlyItsOwnFolderIsTouched() {
        val neighbour = File(cacheDir, "postdee-clip-edit-1").apply { mkdirs() }
        val neighbourFile = File(neighbour, "edit.mp4").apply { writeBytes(byteArrayOf(1)) }
        copyInto(run())

        run().removeEarlierRuns()

        assertTrue(neighbourFile.isFile)
    }

    @Test
    fun aMissingFolderIsNothingToRemove() {
        assertFalse(root.exists())
        assertEquals(0, run().removeEarlierRuns())
    }
}
