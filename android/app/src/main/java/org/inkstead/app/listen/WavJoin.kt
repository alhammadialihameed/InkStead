// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.listen

import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Joins the WAV pieces TextToSpeech wrote for "Save as recording" (AUD-26) into one mono 16-bit
 * WAV, with a pause after each piece. Pieces in another sample rate (another voice) are resampled
 * to the first one's rate. Without Android imports, so the JVM tests run it.
 */
object WavJoin {
    class Pcm(val rate: Int, val samples: ShortArray)

    /** The PCM of a WAV file (8 or 16-bit, any channel count, mixed to mono). */
    fun read(bytes: ByteArray): Pcm {
        val b = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        require(bytes.size >= 12 && String(bytes, 0, 4) == "RIFF" && String(bytes, 8, 4) == "WAVE") { "not a WAV file" }
        var at = 12
        var rate = 0
        var channels = 1
        var bits = 16
        while (at + 8 <= bytes.size) {
            val id = String(bytes, at, 4)
            val size = b.getInt(at + 4)
            val body = at + 8
            if (id == "fmt ") {
                require(b.getShort(body).toInt() == 1) { "only PCM WAV" }
                channels = b.getShort(body + 2).toInt().coerceAtLeast(1)
                rate = b.getInt(body + 4)
                bits = b.getShort(body + 14).toInt()
            } else if (id == "data") {
                require(rate > 0) { "no format before the data" }
                val end = (body + size.coerceAtLeast(0)).coerceAtMost(bytes.size)
                val frameBytes = channels * (bits / 8)
                val frames = (end - body) / frameBytes
                val out = ShortArray(frames)
                for (f in 0 until frames) {
                    var sum = 0
                    for (c in 0 until channels) {
                        val p = body + f * frameBytes + c * (bits / 8)
                        sum += if (bits == 8) ((bytes[p].toInt() and 0xff) - 128) shl 8 else b.getShort(p).toInt()
                    }
                    out[f] = (sum / channels).toShort()
                }
                return Pcm(rate, out)
            }
            at = body + size + (size and 1)
        }
        throw IllegalArgumentException("the WAV file has no data")
    }

    /** [p] at [rate], by linear interpolation. */
    fun resample(p: Pcm, rate: Int): ShortArray {
        if (p.rate == rate || p.samples.isEmpty()) return p.samples
        val n = (p.samples.size.toLong() * rate / p.rate).toInt()
        return ShortArray(n) { i ->
            val x = i.toDouble() * p.rate / rate
            val i0 = x.toInt().coerceAtMost(p.samples.size - 1)
            val i1 = (i0 + 1).coerceAtMost(p.samples.size - 1)
            val t = x - i0
            (p.samples[i0] * (1 - t) + p.samples[i1] * t).toInt().toShort()
        }
    }

    /** One WAV of [pieces] in order, [pausesMs] of silence after each (missing pauses are 0). */
    fun join(pieces: List<ByteArray>, pausesMs: List<Long>): ByteArray {
        require(pieces.isNotEmpty()) { "nothing to join" }
        val pcm = pieces.map(::read)
        val rate = pcm.first().rate
        val data = ByteArrayOutputStream()
        val two = ByteBuffer.allocate(2).order(ByteOrder.LITTLE_ENDIAN)
        pcm.forEachIndexed { i, p ->
            for (s in resample(p, rate)) {
                two.clear()
                two.putShort(s)
                data.write(two.array())
            }
            val silence = (pausesMs.getOrElse(i) { 0L } * rate / 1000).toInt()
            data.write(ByteArray(silence * 2))
        }
        return header(rate, data.size()) + data.toByteArray()
    }

    /** The 44-byte header of a mono 16-bit PCM WAV. */
    fun header(rate: Int, dataBytes: Int): ByteArray {
        val b = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        b.put("RIFF".toByteArray()).putInt(36 + dataBytes).put("WAVE".toByteArray())
        b.put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(1).putInt(rate).putInt(rate * 2).putShort(2).putShort(16)
        b.put("data".toByteArray()).putInt(dataBytes)
        return b.array()
    }
}
