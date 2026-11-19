package com.postdee.postdee_mobile

import android.content.Intent
import android.content.pm.PackageManager
import android.provider.MediaStore

internal fun isVideoGalleryRequest(action: String?, mimeType: String?): Boolean =
    mimeType == "video/*" && (action == Intent.ACTION_GET_CONTENT ||
        action == MediaStore.ACTION_PICK_IMAGES || action == Intent.ACTION_OPEN_DOCUMENT)

internal fun localVideoGallery(packages: PackageManager): Intent {
    // The picker bundled with the device media provider shows local albums.
    // A separate cloud picker can also handle PICK_IMAGES with higher priority.
    val mediaPackage = packages.resolveContentProvider(MediaStore.AUTHORITY, 0)?.packageName
    val systemPicker = mediaPackage?.let {
        Intent(MediaStore.ACTION_PICK_IMAGES).setPackage(it).setType("video/*")
    }
    val gallery = if (systemPicker != null && systemPicker.resolveActivity(packages) != null) {
        systemPicker
    } else {
        // Older devices can pick one item from the local video collection.
        Intent(Intent.ACTION_PICK, MediaStore.Video.Media.EXTERNAL_CONTENT_URI)
    }
    return gallery.putExtra(Intent.EXTRA_LOCAL_ONLY, true)
}
