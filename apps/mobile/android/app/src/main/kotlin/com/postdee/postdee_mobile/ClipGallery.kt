package com.postdee.postdee_mobile

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import android.util.Size
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingDeque
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/**
 * Lists the videos stored on the phone for PostDee's own clip picker
 * (owner request 2026-12-13), so a clip kept only online never shows and
 * never has to download first.
 *
 * It works only in builds whose manifest asks for the video permission:
 * Staging always, a store build only when built with
 * `ORG_GRADLE_PROJECT_postdeeClipGallery=true` (Google Play must approve the
 * permission declaration first). Without it, "galleryAvailable" answers
 * false and the app keeps the phone's own picker.
 */
class ClipGallery(private val activity: Activity) {
    companion object {
        const val PERMISSION_REQUEST_CODE = 0x7045
        private const val TAG = "PostDeeClipGallery"
        // Sharp in a quarter-width tile on a 1440 px wide screen.
        private const val THUMBNAIL_EDGE = 512
        private const val PREFS = "postdee_clip_gallery"
        private const val ASKED_KEY = "asked"
        private const val USER_SELECTED = "android.permission.READ_MEDIA_VISUAL_USER_SELECTED"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val queries = Executors.newSingleThreadExecutor()
    // Newest request first: after a fast scroll the tiles on screen get their
    // stills before the ones scrolled past.
    private val thumbnails = ThreadPoolExecutor(
        3, 3, 30, TimeUnit.SECONDS,
        object : LinkedBlockingDeque<Runnable>() {
            override fun offer(element: Runnable): Boolean {
                offerFirst(element)
                return true
            }
        },
    ).apply { allowCoreThreadTimeOut(true) }
    private val thumbnailFolder = File(activity.cacheDir, "gallery_thumbs")
    private var pendingAccess: MethodChannel.Result? = null

    /** Answers [call] and returns true when it is one of the gallery's. */
    fun onMethodCall(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "galleryAvailable" -> result.success(requestedPermissions().isNotEmpty())
            "galleryAccess" -> result.success(access())
            "requestGalleryAccess" -> requestAccess(result)
            "openAppSettings" -> openAppSettings(result)
            "galleryAlbums" -> runQuery(result) { albums() }
            "galleryVideos" -> {
                val albumId = call.argument<String>("albumId")
                val offset = call.argument<Int>("offset") ?: 0
                val limit = call.argument<Int>("limit") ?: 120
                runQuery(result) { videos(albumId, offset, limit) }
            }
            "galleryThumbnail" -> thumbnail(call.argument<String>("uri"), result)
            else -> return false
        }
        return true
    }

    /** Returns true when the permission answer belonged to the gallery. */
    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode != PERMISSION_REQUEST_CODE) return false
        val result = pendingAccess ?: return true
        pendingAccess = null
        result.success(access())
        return true
    }

    fun dispose() {
        pendingAccess?.let { pending ->
            pendingAccess = null
            pending.success(access())
        }
        queries.shutdownNow()
        thumbnails.shutdownNow()
    }

    // The permissions this phone asks for, limited to what the manifest
    // declares, so a build without them never shows a prompt.
    private fun requestedPermissions(): List<String> {
        val wanted = when {
            Build.VERSION.SDK_INT >= 34 ->
                listOf(Manifest.permission.READ_MEDIA_VIDEO, USER_SELECTED)
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ->
                listOf(Manifest.permission.READ_MEDIA_VIDEO)
            else -> listOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        val declared = try {
            @Suppress("DEPRECATION")
            activity.packageManager
                .getPackageInfo(activity.packageName, PackageManager.GET_PERMISSIONS)
                .requestedPermissions
                ?.toSet()
                .orEmpty()
        } catch (_: Exception) {
            emptySet()
        }
        // The main permission must be declared; the limited one is optional.
        return if (wanted.first() in declared) wanted.filter { it in declared } else emptyList()
    }

    private fun granted(permission: String) =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun access(): String {
        val permissions = requestedPermissions()
        if (permissions.isEmpty()) return "notGranted"
        val prefs = activity.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val main = permissions.first()
        val limited = Build.VERSION.SDK_INT >= 34 && USER_SELECTED in permissions && granted(USER_SELECTED)
        if (granted(main) || limited) {
            // Allowed once: a later refusal in Settings can be asked again.
            if (prefs.getBoolean(ASKED_KEY, false)) prefs.edit().remove(ASKED_KEY).apply()
            return if (granted(main)) "full" else "limited"
        }
        val asked = prefs.getBoolean(ASKED_KEY, false)
        // After a refusal the phone stops showing the prompt once it no
        // longer offers a rationale: only its settings can allow it then.
        return if (asked && !activity.shouldShowRequestPermissionRationale(permissions.first())) {
            "blocked"
        } else {
            "notGranted"
        }
    }

    private fun requestAccess(result: MethodChannel.Result) {
        val permissions = requestedPermissions()
        if (permissions.isEmpty()) {
            result.success("notGranted")
            return
        }
        // A prompt whose answer never came (the activity was recreated)
        // must not keep its caller waiting.
        pendingAccess?.success(access())
        pendingAccess = result
        activity.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(ASKED_KEY, true).apply()
        activity.requestPermissions(permissions.toTypedArray(), PERMISSION_REQUEST_CODE)
    }

    private fun openAppSettings(result: MethodChannel.Result) {
        try {
            activity.startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                    .setData(Uri.fromParts("package", activity.packageName, null)),
            )
        } catch (error: Exception) {
            Log.w(TAG, "Could not open the app's settings", error)
        }
        result.success(null)
    }

    private fun runQuery(result: MethodChannel.Result, query: () -> Any?) {
        queries.execute {
            try {
                val answer = query()
                mainHandler.post { result.success(answer) }
            } catch (error: Exception) {
                Log.w(TAG, "Could not list the phone's videos", error)
                mainHandler.post { result.error("query_failed", "Could not list the videos", null) }
            }
        }
    }

    private val videosUri: Uri = MediaStore.Video.Media.EXTERNAL_CONTENT_URI

    private fun albums(): List<Map<String, Any?>> {
        val counts = LinkedHashMap<String, Pair<String, Int>>()
        activity.contentResolver.query(
            videosUri,
            arrayOf(
                MediaStore.Video.VideoColumns.BUCKET_ID,
                MediaStore.Video.VideoColumns.BUCKET_DISPLAY_NAME,
            ),
            "${MediaStore.Video.VideoColumns.SIZE} > 0",
            null,
            "${MediaStore.Video.VideoColumns.DATE_ADDED} DESC",
        )?.use { cursor ->
            val idIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.VideoColumns.BUCKET_ID)
            val nameIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.VideoColumns.BUCKET_DISPLAY_NAME)
            while (cursor.moveToNext()) {
                val id = cursor.getString(idIndex) ?: continue
                val name = cursor.getString(nameIndex)?.trim().orEmpty().ifEmpty { "Videos" }
                val previous = counts[id]
                counts[id] = name to ((previous?.second ?: 0) + 1)
            }
        }
        return counts.entries
            .sortedByDescending { it.value.second }
            .map { mapOf("id" to it.key, "name" to it.value.first, "count" to it.value.second) }
    }

    private fun videos(albumId: String?, offset: Int, limit: Int): List<Map<String, Any?>> {
        val selection = StringBuilder("${MediaStore.Video.VideoColumns.SIZE} > 0")
        val arguments = mutableListOf<String>()
        if (!albumId.isNullOrEmpty()) {
            selection.append(" AND ${MediaStore.Video.VideoColumns.BUCKET_ID} = ?")
            arguments.add(albumId)
        }
        val rows = mutableListOf<Map<String, Any?>>()
        activity.contentResolver.query(
            videosUri,
            arrayOf(
                MediaStore.Video.VideoColumns._ID,
                MediaStore.Video.VideoColumns.DISPLAY_NAME,
                MediaStore.Video.VideoColumns.SIZE,
                MediaStore.Video.VideoColumns.DURATION,
            ),
            selection.toString(),
            arguments.toTypedArray(),
            "${MediaStore.Video.VideoColumns.DATE_ADDED} DESC, ${MediaStore.Video.VideoColumns._ID} DESC",
        )?.use { cursor ->
            if (offset > 0 && !cursor.moveToPosition(offset - 1)) return rows
            val idIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.VideoColumns._ID)
            val nameIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.VideoColumns.DISPLAY_NAME)
            val sizeIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.VideoColumns.SIZE)
            val durationIndex = cursor.getColumnIndexOrThrow(MediaStore.Video.VideoColumns.DURATION)
            while (rows.size < limit && cursor.moveToNext()) {
                val id = cursor.getLong(idIndex)
                rows.add(
                    mapOf(
                        "uri" to ContentUris.withAppendedId(videosUri, id).toString(),
                        "name" to cursor.getString(nameIndex),
                        "size" to cursor.getLong(sizeIndex).takeIf { it > 0 },
                        "durationMs" to (if (cursor.isNull(durationIndex)) null else cursor.getLong(durationIndex))
                            ?.takeIf { it > 0 },
                    ),
                )
            }
        }
        return rows
    }

    // Small stills for the grid, kept in the cache folder by media id so a
    // second visit shows them at once. Android may empty that folder.
    private fun thumbnail(rawUri: String?, result: MethodChannel.Result) {
        val uri = rawUri?.let(Uri::parse)
        val id = uri?.let { runCatching { ContentUris.parseId(it) }.getOrNull() }
        if (uri == null || id == null || id < 0) {
            result.success(null)
            return
        }
        thumbnails.execute {
            val path = try {
                val file = File(thumbnailFolder, "$id-$THUMBNAIL_EDGE.jpg")
                if (file.length() > 0) {
                    file.path
                } else {
                    val bitmap = load(uri, id)
                    if (bitmap == null) {
                        null
                    } else {
                        thumbnailFolder.mkdirs()
                        val partial = File(thumbnailFolder, "$id-$THUMBNAIL_EDGE.part")
                        FileOutputStream(partial).use { bitmap.compress(Bitmap.CompressFormat.JPEG, 80, it) }
                        bitmap.recycle()
                        if (partial.renameTo(file)) file.path else null
                    }
                }
            } catch (error: Exception) {
                Log.w(TAG, "No still for a video in the gallery", error)
                null
            }
            mainHandler.post { result.success(path) }
        }
    }

    // Android's own still first; when it has none (HDR clips on some phones),
    // a key frame read from the start of the file.
    private fun load(uri: Uri, id: Long): Bitmap? = systemThumbnail(uri, id) ?: firstFrame(uri)

    private fun systemThumbnail(uri: Uri, id: Long): Bitmap? = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            activity.contentResolver.loadThumbnail(uri, Size(THUMBNAIL_EDGE, THUMBNAIL_EDGE), null)
        } else {
            @Suppress("DEPRECATION")
            MediaStore.Video.Thumbnails.getThumbnail(
                activity.contentResolver,
                id,
                MediaStore.Video.Thumbnails.MINI_KIND,
                null,
            )
        }
    } catch (_: Exception) {
        null
    }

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
}
