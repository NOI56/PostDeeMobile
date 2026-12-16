package com.postdee.postdee_mobile

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Its own FileProvider class, so the manifest merger keeps it apart from
 * the providers plugins declare (image_picker has its own subclass too).
 */
class ReminderShareFileProvider : FileProvider()

/**
 * Hands a reminder post's clip to the Instagram or Facebook app, where the
 * member finishes the post (reminder channels, 2026-12-16). Dart copies the
 * caption to the clipboard and picks the order of the fallbacks
 * (reminder_share_channel.dart); this class only does the Android part.
 *
 * Only files in `<files>/reminder_clips` are shared, the one folder
 * res/xml/reminder_share_paths.xml exposes. Errors come back as
 * PlatformException codes or `false`, never as a crash.
 */
class ReminderShare(private val activity: Activity) {
    companion object {
        const val CHANNEL = "com.postdee.postdee_mobile/reminder_share"

        /** Keep in step with reminder_share_paths.xml and the Dart side. */
        const val SHARE_FOLDER = "reminder_clips"

        /** The apps a clip may go to; the manifest's <queries> lists them. */
        val TARGET_PACKAGES = listOf(
            "com.instagram.android",
            "com.facebook.katana",
            "com.facebook.lite",
        )

        private const val GALLERY_SUB_FOLDER = "PostDee"
        private const val MAX_NAME_LENGTH = 100
    }

    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    // `${applicationId}.reminder_share` in the manifest; the package name is
    // the application ID, Staging's `.staging` suffix included.
    private val authority get() = "${activity.packageName}.reminder_share"

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "installedTargets" -> result.success(TARGET_PACKAGES.filter(::isInstalled))
            "shareVideo" -> shareVideo(call, result)
            "saveToGallery" -> saveToGallery(call, result)
            "openApp" -> openApp(call, result)
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        executor.shutdownNow()
    }

    private fun isInstalled(packageName: String): Boolean = try {
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            activity.packageManager.getApplicationInfo(
                packageName,
                PackageManager.ApplicationInfoFlags.of(0),
            )
        } else {
            @Suppress("DEPRECATION")
            activity.packageManager.getApplicationInfo(packageName, 0)
        }
        info.enabled
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    /** The target package, or null for the system share sheet. */
    private fun readPackage(call: MethodCall, result: MethodChannel.Result): Result<String?> {
        val name = call.argument<String>("package") ?: return Result.success(null)
        if (name !in TARGET_PACKAGES) {
            result.error("unknown_package", "Not a reminder target app", null)
            return Result.failure(IllegalArgumentException(name))
        }
        return Result.success(name)
    }

    /** The shared file when it exists inside the share folder, else an error. */
    private fun readShareFile(call: MethodCall, result: MethodChannel.Result): File? {
        val path = call.argument<String>("path")
        val file = path?.let(::File)
        if (file == null || !file.isAbsolute) {
            result.error("bad_args", "path must be an absolute file path", null)
            return null
        }
        val canonical: File
        val root: File
        try {
            root = File(activity.filesDir, SHARE_FOLDER).canonicalFile
            canonical = file.canonicalFile
        } catch (_: java.io.IOException) {
            result.error("bad_args", "The clip path could not be read", null)
            return null
        }
        if (!canonical.startsWith(root) || canonical == root) {
            result.error("file_outside_share_folder", "The clip is not in $SHARE_FOLDER", null)
            return null
        }
        if (!canonical.isFile) {
            result.error("file_missing", "The clip file does not exist", null)
            return null
        }
        return canonical
    }

    private fun shareVideo(call: MethodCall, result: MethodChannel.Result) {
        val target = readPackage(call, result).getOrElse { return }
        val file = readShareFile(call, result) ?: return
        val uri = try {
            FileProvider.getUriForFile(activity, authority, file)
        } catch (_: IllegalArgumentException) {
            result.error("file_outside_share_folder", "No share path covers the clip", null)
            return
        }
        val send = Intent(Intent.ACTION_SEND)
            .setType("video/*")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        // The read grant follows ClipData; set it explicitly rather than
        // relying on Android copying EXTRA_STREAM into it.
        send.clipData = ClipData.newRawUri("", uri)
        val intent = if (target == null) {
            Intent.createChooser(send, null)
        } else {
            send.setPackage(target)
            if (send.resolveActivity(activity.packageManager) == null) {
                result.success(false)
                return
            }
            send
        }
        result.success(startSafely(intent))
    }

    private fun openApp(call: MethodCall, result: MethodChannel.Result) {
        val target = readPackage(call, result).getOrElse { return }
        if (target == null) {
            result.error("bad_args", "package is required", null)
            return
        }
        val launch = activity.packageManager.getLaunchIntentForPackage(target)
        result.success(launch != null && startSafely(launch))
    }

    private fun startSafely(intent: Intent): Boolean = try {
        activity.startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }

    /**
     * Copies the clip into Movies/PostDee so the member can pick it inside
     * the target app. Android 9 and older would need a storage permission
     * PostDee does not ask for, so they get null and Dart uses the share
     * sheet instead.
     */
    private fun saveToGallery(call: MethodCall, result: MethodChannel.Result) {
        val file = readShareFile(call, result) ?: return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.success(null)
            return
        }
        val name = galleryName(call.argument<String>("displayName"), file)
        executor.execute {
            val saved = try {
                insertVideo(file, name)
            } catch (_: Exception) {
                null
            }
            main.post {
                try {
                    if (saved == null) {
                        result.error("gallery_save_failed", "The clip could not be saved", null)
                    } else {
                        result.success(saved)
                    }
                } catch (_: RuntimeException) {
                    // The Flutter engine may already be gone.
                }
            }
        }
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun insertVideo(file: File, name: String): String {
        val resolver = activity.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, name)
            put(MediaStore.Video.Media.MIME_TYPE, mimeType(file))
            put(
                MediaStore.Video.Media.RELATIVE_PATH,
                "${Environment.DIRECTORY_MOVIES}/$GALLERY_SUB_FOLDER",
            )
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val collection =
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = resolver.insert(collection, values)
            ?: throw IllegalStateException("MediaStore refused the clip")
        try {
            val output = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("No output stream")
            output.use { out -> file.inputStream().use { it.copyTo(out) } }
            values.clear()
            values.put(MediaStore.Video.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (error: Exception) {
            // Never leave a half-written pending entry behind.
            try {
                resolver.delete(uri, null, null)
            } catch (_: Exception) {
            }
            throw error
        }
        return uri.toString()
    }

    private fun galleryName(raw: String?, file: File): String {
        val cleaned = (raw ?: "")
            .replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), "_")
            .trim()
            .take(MAX_NAME_LENGTH)
        return cleaned.ifEmpty { file.name }
    }

    private fun mimeType(file: File): String = when (file.extension.lowercase()) {
        "mov" -> "video/quicktime"
        "webm" -> "video/webm"
        "3gp" -> "video/3gpp"
        else -> "video/mp4"
    }
}
