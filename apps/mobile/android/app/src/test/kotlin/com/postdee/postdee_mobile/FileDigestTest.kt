package com.postdee.postdee_mobile

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

class FileDigestTest {
    private fun fileWith(bytes: ByteArray): File =
        File.createTempFile("postdee-digest", ".bin").apply {
            deleteOnExit()
            writeBytes(bytes)
        }

    @Test
    fun emptyFileHasTheStandardEmptyDigest() {
        assertEquals(
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
            FileDigest.sha256Hex(fileWith(ByteArray(0))),
        )
    }

    @Test
    fun textMatchesTheKnownSha256() {
        assertEquals(
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
            FileDigest.sha256Hex(fileWith("abc".toByteArray())),
        )
    }

    @Test
    fun filesLargerThanTheBufferAreHashedWhole() {
        // 3 MiB of a repeating pattern crosses the 1 MiB read buffer twice.
        val bytes = ByteArray(3 * 1024 * 1024 + 17) { (it % 251).toByte() }
        val expected = java.security.MessageDigest.getInstance("SHA-256")
            .digest(bytes)
            .joinToString("") { "%02x".format(it) }
        assertEquals(expected, FileDigest.sha256Hex(fileWith(bytes)))
    }
}
