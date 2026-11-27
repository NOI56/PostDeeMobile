package com.postdee.postdee_mobile

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * SHA-256 of a whole file with the platform's digest, which uses the CPU's
 * SHA instructions and runs far faster than the Dart implementation on
 * large videos. Flutter compares the result's form and falls back to Dart
 * on any error, so the digest must be byte-for-byte the same SHA-256.
 */
class FileDigest {
    companion object {
        const val CHANNEL = "com.postdee.postdee_mobile/file_digest"
        private const val BUFFER_BYTES = 1 shl 20
        private val HEX = "0123456789abcdef".toCharArray()

        /** Lowercase hex SHA-256 of [file]. Plain JVM, so unit tests can run it. */
        fun sha256Hex(file: File): String {
            val digest = MessageDigest.getInstance("SHA-256")
            val buffer = ByteArray(BUFFER_BYTES)
            FileInputStream(file).use { input ->
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    digest.update(buffer, 0, read)
                }
            }
            val bytes = digest.digest()
            val out = CharArray(bytes.size * 2)
            for (index in bytes.indices) {
                val value = bytes[index].toInt() and 0xff
                out[index * 2] = HEX[value ushr 4]
                out[index * 2 + 1] = HEX[value and 0x0f]
            }
            return String(out)
        }
    }

    // One file at a time: hashing is disk-bound, and parallel reads of
    // several large videos only slow each other down.
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "sha256" -> {
                val path = (call.arguments as? Map<*, *>)?.get("path") as? String
                val file = path?.let(::File)
                if (file == null || !file.isAbsolute || !file.isFile) {
                    result.error("bad_args", "path must be an existing absolute file", null)
                    return
                }
                executor.execute {
                    val hex = try {
                        sha256Hex(file)
                    } catch (error: Exception) {
                        null
                    }
                    main.post {
                        try {
                            if (hex == null) {
                                result.error("digest_failed", "The file could not be read", null)
                            } else {
                                result.success(hex)
                            }
                        } catch (_: RuntimeException) {
                            // The Flutter engine may already be gone.
                        }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        executor.shutdownNow()
    }
}
