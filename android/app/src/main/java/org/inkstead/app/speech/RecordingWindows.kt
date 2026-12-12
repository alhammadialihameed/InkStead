// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Looper
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Called synchronously by the overview scan on its IO thread. Never stage a copy of the recording. */
internal fun recordingWindows(file: String, count: UInt): List<List<Float>> = runCatching {
    require(count in 1u..32u && Looper.myLooper() != Looper.getMainLooper())
    val extractor = MediaExtractor()
    try {
        extractor.setDataSource(file)
        val track = (0 until extractor.trackCount).first {
            extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
        }
        extractor.selectTrack(track)
        val format = extractor.getTrackFormat(track)
        val duration = format.getLong(MediaFormat.KEY_DURATION)
        require(duration > 0)
        val codec = MediaCodec.createDecoderByType(checkNotNull(format.getString(MediaFormat.KEY_MIME)))
        try {
            codec.configure(format, null, null, 0)
            codec.start()
            List(count.toInt()) { index ->
                if (index > 0) codec.flush()
                val target = duration * index / count.toInt()
                extractor.seekTo(target, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
                decodeWindow(extractor, codec, target)
            }
        } finally {
            codec.release()
        }
    } finally {
        extractor.release()
    }
}.getOrDefault(emptyList())

private fun decodeWindow(extractor: MediaExtractor, codec: MediaCodec, target: Long): List<Float> {
    val info = MediaCodec.BufferInfo()
    var ended = false
    // Bound the wait even on corrupt streams or a decoder that stops making progress.
    repeat(100) {
        if (!ended) {
            val input = codec.dequeueInputBuffer(5_000)
            if (input >= 0) {
                val n = extractor.readSampleData(checkNotNull(codec.getInputBuffer(input)), 0)
                ended = n < 0
                if (ended) codec.queueInputBuffer(input, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                else {
                    codec.queueInputBuffer(input, 0, n, extractor.sampleTime, 0)
                    extractor.advance()
                }
            }
        }
        val output = codec.dequeueOutputBuffer(info, 5_000)
        if (output >= 0) {
            try {
                if (info.size > 0) {
                    val format = codec.getOutputFormat(output)
                    val rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                    val channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    val encoding = if (format.containsKey(MediaFormat.KEY_PCM_ENCODING)) format.getInteger(MediaFormat.KEY_PCM_ENCODING)
                        else AudioFormat.ENCODING_PCM_16BIT
                    require(encoding == AudioFormat.ENCODING_PCM_FLOAT || encoding == AudioFormat.ENCODING_PCM_16BIT)
                    val pcm = checkNotNull(codec.getOutputBuffer(output)).order(ByteOrder.nativeOrder())
                    val skip = (target - info.presentationTimeUs).coerceAtLeast(0) * rate / 1_000_000L
                    val samples = monoWindow(pcm, channels, encoding == AudioFormat.ENCODING_PCM_FLOAT, skip)
                    if (samples.isNotEmpty()) return samples
                }
            } finally {
                codec.releaseOutputBuffer(output, false)
            }
            if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) error("No audio at seek position")
        }
    }
    error("Decoder timed out")
}

internal fun monoWindow(pcm: ByteBuffer, channels: Int, floats: Boolean, skip: Long): List<Float> {
    require(channels in 1..64 && skip >= 0)
    val stride = channels * if (floats) 4 else 2
    if (skip >= pcm.remaining() / stride) return emptyList()
    pcm.position(pcm.position() + skip.toInt() * stride)
    return List(minOf(2048, pcm.remaining() / stride)) {
        var sum = 0.0
        repeat(channels) { sum += if (floats) pcm.float.toDouble() else pcm.short / 32768.0 }
        require(sum.isFinite())
        (sum / channels).coerceIn(-1.0, 1.0).toFloat()
    }
}
