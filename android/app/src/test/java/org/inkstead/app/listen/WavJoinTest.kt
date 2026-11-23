// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.listen

import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

class WavJoinTest {
    private fun wav(rate: Int, samples: ShortArray, channels: Int = 1): ByteArray {
        val data = ByteBuffer.allocate(samples.size * 2 * channels).order(ByteOrder.LITTLE_ENDIAN)
        samples.forEach { s -> repeat(channels) { data.putShort(s) } }
        val h = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        h.put("RIFF".toByteArray()).putInt(36 + data.capacity()).put("WAVE".toByteArray())
        h.put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(channels.toShort()).putInt(rate)
            .putInt(rate * 2 * channels).putShort((2 * channels).toShort()).putShort(16)
        h.put("data".toByteArray()).putInt(data.capacity())
        return h.array() + data.array()
    }

    @Test
    fun readsMonoAndMixesStereo() {
        val mono = WavJoin.read(wav(16_000, shortArrayOf(1, 2, 3)))
        assertEquals(16_000, mono.rate)
        assertArrayEquals(shortArrayOf(1, 2, 3), mono.samples)
        val stereo = WavJoin.read(wav(22_050, shortArrayOf(100, -100), channels = 2))
        assertArrayEquals(shortArrayOf(100, -100), stereo.samples)
    }

    @Test
    fun joinsWithPausesAtTheFirstRate() {
        val a = wav(16_000, ShortArray(160) { 1000 })
        val b = wav(32_000, ShortArray(320) { -1000 })
        val joined = WavJoin.read(WavJoin.join(listOf(a, b), listOf(250L, 0L)))
        assertEquals(16_000, joined.rate)
        // 10 ms + 250 ms of silence + 10 ms at 16 kHz.
        assertEquals(160 + 4000 + 160, joined.samples.size)
        assertEquals(1000.toShort(), joined.samples[0])
        assertEquals(0.toShort(), joined.samples[160 + 100])
        assertEquals((-1000).toShort(), joined.samples.last())
    }

    @Test(expected = IllegalArgumentException::class)
    fun refusesWhatIsNotWav() {
        WavJoin.read(ByteArray(20))
    }
}
