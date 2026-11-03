// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioRecordingConfiguration
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaRecorder
import android.media.audiofx.NoiseSuppressor
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import java.io.File
import java.io.FileOutputStream
import kotlin.math.log10
import kotlin.math.sqrt

/**
 * The microphone and the AAC encoder (AUD-01): AudioRecord at 48 kHz mono, MediaCodec AAC-LC,
 * and an ADTS header in front of every frame, written straight to the chunk file the core
 * names. Each frame goes to the file as it comes out of the encoder, so a crash or a killed app
 * loses at most the frames still inside the encoder. Runs on its own thread.
 */
class MicEncoder(
    context: Context,
    private val settings: AudioSettings,
    private val listener: Listener,
) : Microphone {

    interface Listener {
        /** 0 to 1, about 47 times a second, on the encoder thread. */
        fun onLevel(level: Float)

        /** Another app or a call took the microphone, or gave it back (main thread). */
        fun onSilenced(silenced: Boolean, reason: String)

        /** The input moved to another microphone (main thread). */
        fun onRoute(to: String)

        /** Less than [AudioChoices.STOP_FREE_BYTES] left; the recording should stop (encoder thread). */
        fun onLowStorage()

        /** Recording failed; the chunk is closed (encoder thread). */
        fun onError(e: Throwable)

        /** The recorded audio, 16-bit mono at [SAMPLE_RATE], [bytes] of [pcm] (encoder thread). */
        fun onPcm(pcm: ByteArray, bytes: Int) {}
    }

    private enum class State { Running, Paused, Held, Stopping }

    private val app = context.applicationContext
    private val audioManager = app.getSystemService(AudioManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private val lock = Object()

    @Volatile private var state = State.Running
    private var record: AudioRecord? = null
    private var codec: MediaCodec? = null
    private var suppressor: NoiseSuppressor? = null
    private var out: FileOutputStream? = null
    private var chunkDir: File? = null
    private var chunkClock = ChunkClock(DEFAULT_CHUNK_MS)
    private var nextChunk: () -> String = { error("No recording") }
    private var thread: Thread? = null
    private var samples = 0L
    private var silenced = false
    private var lastRoute: String? = null

    private val recordingCallback = object : AudioManager.AudioRecordingCallback() {
        override fun onRecordingConfigChanged(configs: MutableList<AudioRecordingConfiguration>) {
            val session = record?.audioSessionId ?: return
            val mine = configs.firstOrNull { it.clientAudioSessionId == session } ?: return
            val now = mine.isClientSilenced
            if (now == silenced) return
            silenced = now
            val mode = audioManager.mode
            val reason = if (mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_IN_COMMUNICATION || mode == AudioManager.MODE_RINGTONE) "call" else "other-app"
            listener.onSilenced(now, reason)
        }
    }

    private val routingListener = android.media.AudioRouting.OnRoutingChangedListener { routing ->
        val to = routeName(routing.routedDevice)
        if (to != lastRoute) {
            val first = lastRoute == null
            lastRoute = to
            if (!first) listener.onRoute(to)
        }
    }

    /** Where the input goes now: `built-in`, `bluetooth`, `usb`, `wired` or `other`. */
    val route: String get() = lastRoute ?: routeName(record?.routedDevice)

    @SuppressLint("MissingPermission") // The editor asks for RECORD_AUDIO before it starts a recording.
    override fun start(chunkPath: String, chunkMs: Long, bitrate: Int, nextChunk: () -> String) {
        this.nextChunk = nextChunk
        chunkClock = ChunkClock(chunkMs, SAMPLE_RATE)
        chunkDir = File(chunkPath).parentFile
        val minBuf = AudioRecord.getMinBufferSize(SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        check(minBuf > 0) { "No 48 kHz microphone" }
        val source = if (audioManager.getProperty(AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED) == "true") {
            MediaRecorder.AudioSource.UNPROCESSED
        } else {
            MediaRecorder.AudioSource.VOICE_RECOGNITION
        }
        val rec = AudioRecord.Builder()
            .setAudioSource(source)
            .setAudioFormat(
                AudioFormat.Builder()
                    .setSampleRate(SAMPLE_RATE)
                    .setChannelMask(AudioFormat.CHANNEL_IN_MONO)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .build(),
            )
            .setBufferSizeInBytes(maxOf(minBuf * 4, FRAME_BYTES * 8))
            .build()
        if (rec.state != AudioRecord.STATE_INITIALIZED) {
            rec.release()
            error("The microphone could not be opened")
        }
        preferredDevice(settings.micSource)?.let { rec.setPreferredDevice(it) }
        if (settings.noiseSuppression && NoiseSuppressor.isAvailable()) {
            suppressor = runCatching { NoiseSuppressor.create(rec.audioSessionId)?.apply { enabled = true } }.getOrNull()
        }
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, SAMPLE_RATE, 1).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, bitrate)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, FRAME_BYTES * 4)
        }
        val enc = try {
            MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC).apply {
                configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                start()
            }
        } catch (e: Exception) {
            rec.release()
            throw e
        }
        try {
            out = FileOutputStream(chunkPath, true)
            rec.startRecording()
            check(rec.recordingState == AudioRecord.RECORDSTATE_RECORDING) { "The microphone is in use" }
        } catch (e: Exception) {
            runCatching { out?.close() }
            enc.release()
            rec.release()
            throw e
        }
        record = rec
        codec = enc
        state = State.Running
        lastRoute = routeName(rec.routedDevice)
        rec.addOnRoutingChangedListener(routingListener, main)
        audioManager.registerAudioRecordingCallback(recordingCallback, main)
        thread = Thread(::run, "inkstead-mic").apply {
            priority = Thread.MAX_PRIORITY
            start()
        }
    }

    override fun pause() = setState(State.Paused)

    override fun hold() = setState(State.Held)

    override fun resume() = setState(State.Running)

    private fun setState(s: State) {
        synchronized(lock) {
            if (state == State.Stopping) return
            state = s
            lock.notifyAll()
        }
    }

    override fun stop() {
        synchronized(lock) {
            state = State.Stopping
            lock.notifyAll()
        }
        thread?.join(STOP_WAIT_MS)
        thread = null
        cleanUp()
    }

    private fun run() {
        val rec = record ?: return
        val enc = codec ?: return
        val pcm = ByteArray(FRAME_BYTES)
        val info = MediaCodec.BufferInfo()
        var micOpen = true
        var lastStorageCheck = SystemClock.elapsedRealtime()
        try {
            while (true) {
                val s = state
                if (s == State.Stopping) break
                if (s == State.Paused) {
                    if (micOpen) {
                        rec.stop()
                        micOpen = false
                        listener.onLevel(0f)
                    }
                    drain(enc, info, endOfStream = false)
                    synchronized(lock) { while (state == State.Paused) lock.wait(250) }
                    continue
                }
                if (!micOpen) {
                    rec.startRecording()
                    micOpen = true
                }
                val n = rec.read(pcm, 0, pcm.size)
                if (n == AudioRecord.ERROR_DEAD_OBJECT) error("The microphone went away")
                if (n <= 0) continue
                listener.onLevel(if (state == State.Held) 0f else levelOf(pcm, n))
                if (state != State.Running) {
                    // Held: the microphone stays open so the callback says when it is ours again.
                    drain(enc, info, endOfStream = false)
                    continue
                }
                val idx = enc.dequeueInputBuffer(INPUT_WAIT_US)
                if (idx >= 0) {
                    val buf = enc.getInputBuffer(idx)!!
                    buf.clear()
                    buf.put(pcm, 0, n)
                    enc.queueInputBuffer(idx, 0, n, samples * 1_000_000L / SAMPLE_RATE, 0)
                    samples += n / 2
                    listener.onPcm(pcm, n)
                }
                drain(enc, info, endOfStream = false)
                val now = SystemClock.elapsedRealtime()
                if (now - lastStorageCheck > STORAGE_CHECK_MS) {
                    lastStorageCheck = now
                    val free = chunkDir?.usableSpace ?: Long.MAX_VALUE
                    if (free < AudioChoices.STOP_FREE_BYTES) {
                        listener.onLowStorage()
                        break
                    }
                }
            }
            val idx = enc.dequeueInputBuffer(EOS_WAIT_US)
            if (idx >= 0) enc.queueInputBuffer(idx, 0, 0, samples * 1_000_000L / SAMPLE_RATE, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            drain(enc, info, endOfStream = true)
        } catch (e: Throwable) {
            Log.e(TAG, "Recording failed", e)
            runCatching { out?.close() }
            out = null
            listener.onError(e)
        } finally {
            runCatching { out?.flush() }
        }
    }

    private fun drain(enc: MediaCodec, info: MediaCodec.BufferInfo, endOfStream: Boolean) {
        var waits = 0
        while (true) {
            val idx = enc.dequeueOutputBuffer(info, if (endOfStream) OUTPUT_WAIT_US else 0)
            when {
                idx == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                    if (!endOfStream || ++waits > EOS_TRIES) return
                }
                idx < 0 -> Unit // format or buffers changed
                else -> {
                    if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0 && info.size > 0) {
                        val buf = enc.getOutputBuffer(idx)!!
                        buf.position(info.offset)
                        buf.limit(info.offset + info.size)
                        writeFrame(buf, info.size)
                    }
                    enc.releaseOutputBuffer(idx, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }
            }
        }
    }

    private var frame = ByteArray(2048)

    private fun writeFrame(buf: java.nio.ByteBuffer, size: Int) {
        val total = size + Adts.HEADER_SIZE
        if (frame.size < total) frame = ByteArray(total)
        Adts.header(size, SAMPLE_RATE, 1).copyInto(frame)
        buf.get(frame, Adts.HEADER_SIZE, size)
        val stream = out ?: return
        stream.write(frame, 0, total)
        if (chunkClock.frame()) {
            stream.close()
            out = FileOutputStream(nextChunk(), true)
        }
    }

    private fun cleanUp() {
        runCatching { audioManager.unregisterAudioRecordingCallback(recordingCallback) }
        record?.let { rec ->
            runCatching { rec.removeOnRoutingChangedListener(routingListener) }
            runCatching { rec.stop() }
            rec.release()
        }
        record = null
        suppressor?.release()
        suppressor = null
        codec?.let { runCatching { it.stop() }; it.release() }
        codec = null
        runCatching { out?.close() }
        out = null
    }

    private fun preferredDevice(source: MicSource): AudioDeviceInfo? {
        if (source == MicSource.Automatic) return null
        val inputs = audioManager.getDevices(AudioManager.GET_DEVICES_INPUTS)
        return when (source) {
            MicSource.BuiltIn -> inputs.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_MIC }
            MicSource.External -> inputs.firstOrNull { routeName(it) in listOf("usb", "bluetooth", "wired") }
            MicSource.Automatic -> null
        }
    }

    companion object {
        private const val TAG = "MicEncoder"
        const val SAMPLE_RATE = 48_000

        /** One AAC frame of 16-bit mono samples. */
        private const val FRAME_BYTES = ChunkClock.SAMPLES_PER_FRAME * 2
        private const val DEFAULT_CHUNK_MS = 30L * 60 * 1000
        private const val INPUT_WAIT_US = 10_000L
        private const val OUTPUT_WAIT_US = 10_000L
        private const val EOS_WAIT_US = 100_000L
        private const val EOS_TRIES = 50
        private const val STOP_WAIT_MS = 4_000L
        private const val STORAGE_CHECK_MS = 5_000L

        fun routeName(d: AudioDeviceInfo?): String = when (d?.type) {
            null, AudioDeviceInfo.TYPE_BUILTIN_MIC, AudioDeviceInfo.TYPE_TELEPHONY -> "built-in"
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO, AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLE_HEADSET -> "bluetooth"
            AudioDeviceInfo.TYPE_USB_DEVICE, AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_USB_ACCESSORY -> "usb"
            AudioDeviceInfo.TYPE_WIRED_HEADSET -> "wired"
            else -> "other"
        }

        /** RMS in dBFS, mapped from -60..0 dB to 0..1. */
        fun levelOf(pcm: ByteArray, n: Int): Float {
            var sum = 0.0
            var i = 0
            while (i + 1 < n) {
                val v = ((pcm[i + 1].toInt() shl 8) or (pcm[i].toInt() and 0xFF)).toShort().toDouble()
                sum += v * v
                i += 2
            }
            val count = n / 2
            if (count == 0) return 0f
            val rms = sqrt(sum / count) / 32768.0
            if (rms <= 0.0) return 0f
            val db = 20 * log10(rms)
            return ((db + 60) / 60).toFloat().coerceIn(0f, 1f)
        }
    }
}
