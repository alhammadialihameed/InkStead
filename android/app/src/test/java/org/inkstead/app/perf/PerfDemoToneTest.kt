// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.perf

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

/** The performance recording's tone is a plain 16-bit mono WAV that MediaExtractor reads. */
class PerfDemoToneTest {
    @Test
    fun toneIsAPlainWav() {
        val file = File.createTempFile("tone", ".wav")
        try {
            PerfDemo.writeTone(file, seconds = 2, rate = 8_000)
            val bytes = file.readBytes()
            assertEquals(44 + 2 * 8_000 * 2, bytes.size)
            assertEquals("RIFF", String(bytes, 0, 4))
            assertEquals("WAVE", String(bytes, 8, 4))
            assertEquals("data", String(bytes, 36, 4))
            // The sample rate, little endian, at byte 24.
            val rate = (bytes[24].toInt() and 0xff) or ((bytes[25].toInt() and 0xff) shl 8) or ((bytes[26].toInt() and 0xff) shl 16)
            assertEquals(8_000, rate)
        } finally {
            file.delete()
        }
    }
}
