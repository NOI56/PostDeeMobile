package com.postdee.postdee_mobile

import java.io.File
import java.util.concurrent.ConcurrentHashMap

/**
 * One folder of picked-clip copies (or their stills), cleaned by run.
 *
 * Only Flutter's memory points at these files: a saved draft keeps its own
 * copy of the video under the app's files folder, and nothing written to
 * storage names a picked copy. Flutter's memory ends with the app's process,
 * so a copy made before the process started cannot be in use any more and
 * [removeEarlierRuns] deletes it. Every copy made since the process started
 * stays, because an open composer, the clip editor, a clip split or trimming
 * at send may still read it; the next start removes it.
 *
 * The folders live in the app's files folder ([inAppFiles]) since
 * 2026-12-12. Before, they were in the cache folder, which Android empties
 * whenever the phone runs low on storage: the clip vanished while the seller
 * was still writing the post, a caption already charged for could not be
 * applied and the draft could not be saved. [removeFromCache] deletes what
 * those builds left there.
 *
 * Before 2026-12-02 successful copies were never removed, so a phone kept
 * every clip ever picked (67 copies, about 10.9 GB, on one test phone).
 */
class PickedClipCache(
    val root: File,
    private val madeThisRun: MutableSet<String> = processEntries,
) {
    companion object {
        /** The copies of picked clips. */
        const val CLIPS_FOLDER = "picked_clips"

        /** The stills shown while a picked clip is copied. */
        const val STILLS_FOLDER = "picked_clip_thumbnails"

        /** Entries made by this app process, shared by every engine in it. */
        private val processEntries: MutableSet<String> = ConcurrentHashMap.newKeySet()

        /**
         * The folder [name] in [filesDir], the app's own files folder, which
         * Android never empties to free storage (only "Clear storage" or
         * removing the app does).
         */
        fun inAppFiles(filesDir: File, name: String): PickedClipCache =
            PickedClipCache(File(filesDir, name))

        /**
         * Deletes the folder [name] in [cacheDir], where builds before
         * 2026-12-12 kept picked copies and stills, and returns how many
         * entries it held. This build never writes there, so everything in it
         * is from an earlier run. Never throws: what cannot be removed now is
         * tried again at the next start.
         */
        fun removeFromCache(cacheDir: File, name: String): Int {
            val folder = File(cacheDir, name)
            val removed = PickedClipCache(folder, HashSet()).removeEarlierRuns()
            try {
                folder.delete()
            } catch (_: Exception) {
                // Left for the next start.
            }
            return removed
        }
    }

    /**
     * Reserves [name] in [root] for this run and returns it, still uncreated.
     * It is recorded before the caller creates it, so a cleanup running at
     * the same time never removes it.
     */
    fun newEntry(name: String): File {
        val entry = File(root, name)
        madeThisRun.add(key(entry))
        return entry
    }

    /** Deletes [entry], such as a copy that failed, and forgets it. */
    fun discard(entry: File) {
        entry.deleteRecursively()
        madeThisRun.remove(key(entry))
    }

    /**
     * Deletes every entry in [root] that this run did not make and returns how
     * many it removed. Never throws: an entry that cannot be removed now is
     * tried again at the next start.
     */
    fun removeEarlierRuns(): Int {
        val entries = try {
            root.listFiles()
        } catch (_: SecurityException) {
            null
        } ?: return 0
        var removed = 0
        for (entry in entries) {
            if (key(entry) in madeThisRun) continue
            try {
                if (entry.deleteRecursively()) removed++
            } catch (_: Exception) {
                // Left for the next start.
            }
        }
        return removed
    }

    private fun key(entry: File): String = entry.absolutePath
}
