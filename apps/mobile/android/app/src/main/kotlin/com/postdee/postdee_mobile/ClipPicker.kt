package com.postdee.postdee_mobile

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.os.ext.SdkExtensions
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.system.ErrnoException
import android.system.OsConstants
import android.util.Log
import android.util.Size
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Picks one clip with the system photo picker and hands it to Flutter at once.
 *
 * The image_picker plugin copied the whole clip into the app, 4 KB at a time,
 * before the composer could show anything. Here the picker result returns
 * straight away with the clip's name, size and length, so the composer shows
 * the clip immediately, and the copy runs in the background with progress
 * reports, 1 MB at a time. A clip kept only online downloads during that copy.
 * Copies and stills live in the app's files folder, which Android does not
 * empty to free storage, and those from earlier runs of the app are deleted
 * when it starts (see [PickedClipCache]).
 */
class ClipPicker(
    private val activity: Activity,
    private val channel: MethodChannel,
) {
    companion object {
        const val CHANNEL = "com.postdee.postdee_mobile/clip_picker"
        private const val REQUEST_CODE = 0x7044
        private const val COPY_BUFFER_BYTES = 1 shl 20
        private const val PROGRESS_INTERVAL_MS = 120L
        private const val THUMBNAIL_EDGE = 480
        private const val TAG = "PostDeeClipPicker"
        private const val PICK_IMAGES_ACTION = "android.provider.action.PICK_IMAGES"
        private const val PLAY_SERVICES_PICK_IMAGES_ACTION =
            "androidx.activity.result.contract.action.PICK_IMAGES"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private val cancelledCopies = ConcurrentHashMap<String, AtomicBoolean>()
    private var pendingPick: MethodChannel.Result? = null
    // PostDee's own grid of the phone's videos (see ClipGallery).
    private val gallery = ClipGallery(activity)
    // In the files folder, not the cache, which Android empties when the
    // phone runs low on storage (see PickedClipCache).
    private val clipCopies =
        PickedClipCache.inAppFiles(activity.filesDir, PickedClipCache.CLIPS_FOLDER)
    private val clipStills =
        PickedClipCache.inAppFiles(activity.filesDir, PickedClipCache.STILLS_FOLDER)

    init {
        // Off the copy queue, so a clip picked right after start never waits
        // for gigabytes of old copies to be deleted.
        val cacheDir = activity.cacheDir
        Thread({
            val removed = clipCopies.removeEarlierRuns() + clipStills.removeEarlierRuns() +
                PickedClipCache.removeFromCache(cacheDir, PickedClipCache.CLIPS_FOLDER) +
                PickedClipCache.removeFromCache(cacheDir, PickedClipCache.STILLS_FOLDER)
            if (removed > 0) Log.i(TAG, "Removed $removed picked clip files from earlier runs")
        }, "PostDeePickedClipCleanup").apply { priority = Thread.MIN_PRIORITY }.start()
    }

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickVideo" -> pickVideo(result)
            "copyClip" -> copyClip(
                call.argument<String>("uri"),
                call.argument<String>("id"),
                call.argument<String>("name"),
                result,
            )
            "cancelCopy" -> {
                call.argument<String>("id")?.let { cancelledCopies[it]?.set(true) }
                result.success(null)
            }
            "thumbnail" -> thumbnail(call.argument<String>("uri"), result)
            else -> if (!gallery.onMethodCall(call, result)) result.notImplemented()
        }
    }

    fun dispose() = gallery.dispose()

    /** Returns true when the permission answer belonged to the clip gallery. */
    fun onRequestPermissionsResult(requestCode: Int): Boolean =
        gallery.onRequestPermissionsResult(requestCode)

    private fun pickVideo(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("already_active", "The clip picker is already open", null)
            return
        }
        pendingPick = result
        try {
            activity.startActivityForResult(pickerIntent(), REQUEST_CODE)
        } catch (error: ActivityNotFoundException) {
            pendingPick = null
            result.error("no_picker", "No app on this phone can pick a video", null)
        }
    }

    private fun pickerIntent(): Intent {
        if (systemPhotoPickerAvailable()) {
            return Intent(PICK_IMAGES_ACTION).setType("video/*")
        }
        // Android 10 and older: Google Play services supplies the same picker
        // (ModuleDependencies in AndroidManifest.xml).
        val playServicesPicker = Intent(PLAY_SERVICES_PICK_IMAGES_ACTION).setType("video/*")
        if (playServicesPicker.resolveActivity(activity.packageManager) != null) {
            return playServicesPicker
        }
        return Intent(Intent.ACTION_GET_CONTENT)
            .setType("video/*")
            .addCategory(Intent.CATEGORY_OPENABLE)
    }

    private fun systemPhotoPickerAvailable(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ||
            (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2)

    /** Returns true when the activity result belonged to the clip picker. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = pendingPick ?: return true
        pendingPick = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        try {
            result.success(describeClip(uri))
        } catch (error: Exception) {
            Log.w(TAG, "Could not read the picked clip", error)
            result.error("read_failed", "Could not read the picked clip", null)
        }
        return true
    }

    private fun describeClip(uri: Uri): Map<String, Any?> {
        var name: String? = null
        var size: Long? = null
        activity.contentResolver
            .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)
            ?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (nameIndex >= 0 && !cursor.isNull(nameIndex)) name = cursor.getString(nameIndex)
                    if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) size = cursor.getLong(sizeIndex)
                }
            }
        // Photo picker results answer "duration_millis"; other pickers may
        // answer MediaStore's "duration".
        val durationMs = readOptionalLong(uri, "duration_millis")
            ?: readOptionalLong(uri, MediaStore.Video.VideoColumns.DURATION)
        return mapOf(
            "uri" to uri.toString(),
            "name" to safeFileName(name, activity.contentResolver.getType(uri)),
            "size" to size?.takeIf { it > 0 },
            "durationMs" to durationMs?.takeIf { it > 0 },
        )
    }

    // Optional columns: without them Flutter reads the length after the copy.
    private fun readOptionalLong(uri: Uri, column: String): Long? = try {
        activity.contentResolver.query(uri, arrayOf(column), null, null, null)?.use { cursor ->
            val index = cursor.getColumnIndex(column)
            if (cursor.moveToFirst() && index >= 0 && !cursor.isNull(index)) cursor.getLong(index) else null
        }
    } catch (_: Exception) {
        null
    }

    private fun safeFileName(rawName: String?, mimeType: String?): String {
        val cleaned = rawName
            ?.substringAfterLast('/')
            ?.replace(Regex("[\\\\/:*?\"<>|\\u0000-\\u001f]"), "_")
            ?.trim()
            ?.take(120)
            .orEmpty()
        if (cleaned.isNotEmpty() && cleaned.contains('.')) return cleaned
        val extension = when (mimeType) {
            "video/quicktime" -> "mov"
            "video/webm" -> "webm"
            "video/3gpp" -> "3gp"
            else -> "mp4"
        }
        val base = cleaned.ifEmpty { "clip_${System.currentTimeMillis()}" }
        return "$base.$extension"
    }

    private fun copyClip(
        rawUri: String?,
        id: String?,
        name: String?,
        result: MethodChannel.Result,
    ) {
        if (rawUri.isNullOrBlank() || id.isNullOrBlank()) {
            result.error("bad_request", "A clip and a copy id are required", null)
            return
        }
        val uri = Uri.parse(rawUri)
        val cancelled = AtomicBoolean(false)
        cancelledCopies[id] = cancelled
        executor.execute {
            // Kept until the app's next start: Flutter may read it until then.
            val directory = clipCopies.newEntry(UUID.randomUUID().toString())
            val target = File(directory, safeFileName(name, null))
            val startedAt = SystemClock.elapsedRealtime()
            try {
                if (cancelled.get()) throw CopyCancelledException()
                directory.mkdirs()
                val total = sizeOf(uri)
                // Stop at once when the clip clearly cannot fit, rather than
                // after copying most of it. 0 means the space is unknown.
                if (total != null && directory.usableSpace in 1 until total) {
                    throw NoSpaceException()
                }
                val input = activity.contentResolver.openInputStream(uri)
                    ?: throw IOException("The picked clip could not be opened")
                var copied = 0L
                var lastReport = 0L
                input.use { source ->
                    FileOutputStream(target).use { sink ->
                        val buffer = ByteArray(COPY_BUFFER_BYTES)
                        while (true) {
                            if (cancelled.get()) throw CopyCancelledException()
                            val read = source.read(buffer)
                            if (read < 0) break
                            sink.write(buffer, 0, read)
                            copied += read
                            val now = SystemClock.elapsedRealtime()
                            if (now - lastReport >= PROGRESS_INTERVAL_MS) {
                                lastReport = now
                                reportProgress(id, copied, total)
                            }
                        }
                    }
                }
                if (copied <= 0L) throw IOException("The picked clip is empty")
                reportProgress(id, copied, total ?: copied)
                Log.i(
                    TAG,
                    "Copied ${copied / 1024} KB in ${SystemClock.elapsedRealtime() - startedAt} ms",
                )
                mainHandler.post {
                    result.success(mapOf("path" to target.path, "size" to copied))
                }
            } catch (error: Exception) {
                clipCopies.discard(directory)
                val wasCancelled = error is CopyCancelledException || cancelled.get()
                val noSpace = !wasCancelled && isOutOfSpace(error)
                if (!wasCancelled) Log.w(TAG, "Copying the picked clip failed", error)
                mainHandler.post {
                    when {
                        wasCancelled ->
                            result.error("cancelled", "The copy was cancelled", null)
                        // Its own code, so Flutter can say the phone is full
                        // instead of "try again".
                        noSpace ->
                            result.error("no_space", "The phone has no space left for the clip", null)
                        else ->
                            result.error("copy_failed", "The picked clip could not be copied", null)
                    }
                }
            } finally {
                cancelledCopies.remove(id)
            }
        }
    }

    /** True when [error] or one of its causes is the storage running out (ENOSPC). */
    private fun isOutOfSpace(error: Throwable): Boolean {
        var current: Throwable? = error
        var depth = 0
        while (current != null && depth < 8) {
            if (current is NoSpaceException) return true
            if (current is ErrnoException && current.errno == OsConstants.ENOSPC) return true
            val message = current.message.orEmpty()
            if (message.contains("ENOSPC") ||
                message.contains("No space left on device", ignoreCase = true)
            ) {
                return true
            }
            current = current.cause
            depth++
        }
        return false
    }

    private fun sizeOf(uri: Uri): Long? = try {
        activity.contentResolver
            .query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)
            ?.use { cursor ->
                val index = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (cursor.moveToFirst() && index >= 0 && !cursor.isNull(index)) cursor.getLong(index) else null
            }
            ?.takeIf { it > 0 }
    } catch (_: Exception) {
        null
    }

    private fun reportProgress(id: String, copied: Long, total: Long?) {
        mainHandler.post {
            channel.invokeMethod(
                "copyProgress",
                mapOf("id" to id, "copied" to copied, "total" to total),
            )
        }
    }

    private fun thumbnail(rawUri: String?, result: MethodChannel.Result) {
        if (rawUri.isNullOrBlank()) {
            result.success(null)
            return
        }
        val uri = Uri.parse(rawUri)
        // Separate from the copy queue, so the still shows while the clip copies.
        Thread {
            val path = try {
                val bitmap = systemThumbnail(uri) ?: firstFrame(uri)
                if (bitmap == null) {
                    null
                } else {
                    clipStills.root.mkdirs()
                    val file = clipStills.newEntry("${UUID.randomUUID()}.jpg")
                    FileOutputStream(file).use { bitmap.compress(Bitmap.CompressFormat.JPEG, 85, it) }
                    bitmap.recycle()
                    file.path
                }
            } catch (error: Exception) {
                Log.w(TAG, "No still for the picked clip", error)
                null
            }
            mainHandler.post { result.success(path) }
        }.start()
    }

    // The phone's own thumbnail. Some photo picker versions cannot decode one
    // for a video and answer "unimplemented".
    private fun systemThumbnail(uri: Uri): Bitmap? = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            activity.contentResolver.loadThumbnail(uri, Size(THUMBNAIL_EDGE, THUMBNAIL_EDGE), null)
        } else {
            null
        }
    } catch (_: Exception) {
        null
    }

    // The clip's first key frame, read from the start of the file only.
    private fun firstFrame(uri: Uri): Bitmap? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(activity, uri)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                retriever.getScaledFrameAtTime(
                    0,
                    MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                    THUMBNAIL_EDGE,
                    THUMBNAIL_EDGE,
                )
            } else {
                retriever.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
            }
        } catch (_: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
    }

    private class CopyCancelledException : Exception()

    private class NoSpaceException : IOException("No space left on device")
}
