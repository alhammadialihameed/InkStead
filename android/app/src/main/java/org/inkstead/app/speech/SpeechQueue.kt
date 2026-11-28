// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.BatteryManager
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

/**
 * Runs the core's transcription queue on this device (AUD-08): one job at a time on a
 * low-priority thread. For each job it decodes the recording to the 16 kHz PCM file the core
 * names, then the core runs whisper.cpp and writes the transcript. It holds back on a hot device
 * or a low battery that is not charging and goes on where it stopped; the core keeps the progress.
 * Call it on the main thread.
 */
object SpeechQueue {
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor { r ->
        Thread({
            android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND)
            r.run()
        }, "inkstead-speech").apply { isDaemon = true }
    }

    private val _revision = MutableStateFlow(0)

    /** Bumped when a job changed, so screens reload what they show. */
    val revision: StateFlow<Int> = _revision.asStateFlow()

    private val _running = MutableStateFlow<SpeechJob?>(null)
    val running: StateFlow<SpeechJob?> = _running.asStateFlow()

    private val _heldBack = MutableStateFlow(false)

    /** Paused for heat or battery, not by the person. */
    val heldBack: StateFlow<Boolean> = _heldBack.asStateFlow()

    private val _notice = MutableStateFlow<String?>(null)

    /** A message (English from the core, or a string resource's text) for the screen on top. */
    val notice: StateFlow<String?> = _notice.asStateFlow()

    private var lib: SpeechLibrary? = null
    private var app: Context? = null
    private var working = false
    private var receiver: BroadcastReceiver? = null

    fun attach(context: Context, library: SpeechLibrary) {
        app = context.applicationContext
        lib = library
        if (receiver == null) observe(context.applicationContext)
        kick()
    }

    fun consumeNotice() {
        _notice.value = null
    }

    fun changed() {
        _revision.value += 1
    }

    /** Adds a recording; it starts at once when the settings allow it. */
    fun queue(audioPath: String, options: SpeechJobOptions, user: Boolean) {
        val l = lib ?: return
        worker.execute {
            val job = runCatching { l.queueTranscription(audioPath, options, user) }
                .onFailure { Log.w(TAG, "Queueing failed", it) }.getOrNull()
            main.post {
                changed()
                if (job?.state == SpeechJobState.WaitingModel && user) {
                    app?.let { _notice.value = it.getString(org.inkstead.app.R.string.speech_waiting_model) }
                }
                kick(force = user)
            }
        }
    }

    fun cancel(job: SpeechJob) {
        val l = lib ?: return
        worker.execute {
            runCatching { l.cancelSpeechJob(job.id) }
            main.post { changed() }
        }
    }

    /** A model was installed: jobs that waited for it can go. */
    fun modelsChanged() {
        val l = lib ?: return
        worker.execute {
            runCatching {
                l.speechJobs().filter { it.state == SpeechJobState.WaitingModel }.forEach { l.queueTranscription(it.audioPath, it.options, it.user) }
            }
            main.post {
                changed()
                kick()
            }
        }
    }

    /** Runs the next job when nothing runs. [force] ignores "While charging" for a job the person asked for. */
    fun kick(force: Boolean = false) {
        val l = lib ?: return
        val ctx = app ?: return
        if (working) return
        val settings = SpeechPrefs(ctx).load()
        if (!force && settings.whenToRun == TranscribeWhen.Charging && !isCharging(ctx)) return
        working = true
        worker.execute {
            if (mustHoldBack(ctx)) {
                l.pauseSpeechJobs()
                main.post {
                    working = false
                    _heldBack.value = true
                }
                return@execute
            }
            if (_heldBack.value) l.resumeSpeechJobs()
            val job = runCatching { l.nextSpeechJob() }.getOrNull()
            if (job == null || (!force && settings.whenToRun == TranscribeWhen.Manual && !job.user)) {
                main.post {
                    working = false
                    _heldBack.value = false
                }
                return@execute
            }
            main.post {
                _heldBack.value = false
                _running.value = job
            }
            val result = runCatching {
                val input = l.speechJobInput(job.id)
                decode(input)
                l.runSpeechJob(job.id)
            }
            main.post {
                working = false
                _running.value = null
                changed()
                result.onSuccess { done ->
                    // AUD-25: questions asked during the recording go into its new transcript.
                    if (done.state == SpeechJobState.Done) {
                        worker.execute {
                            runCatching {
                                org.inkstead.app.ai.PendingRecordingQuestions.transcriptMade(done.audioPath, org.inkstead.app.ai.AiBridge.shared())
                            }
                        }
                    }
                    if (done.state == SpeechJobState.Failed && done.user && done.message.isNotEmpty()) {
                        _notice.value = ctx.getString(org.inkstead.app.R.string.speech_failed_reason, SpeechErrors.clean(done.message))
                    }
                }.onFailure { e ->
                    Log.w(TAG, "Transcription failed", e)
                    worker.execute { runCatching { l.cancelSpeechJob(job.id) } }
                    _notice.value = ctx.getString(org.inkstead.app.R.string.speech_failed_reason, SpeechErrors.clean(e.message ?: e.javaClass.simpleName))
                }
                kick()
            }
        }
    }

    private fun mustHoldBack(context: Context): Boolean {
        val power = context.getSystemService(PowerManager::class.java)
        if (power != null && power.currentThermalStatus >= PowerManager.THERMAL_STATUS_SEVERE) return true
        val battery = context.getSystemService(BatteryManager::class.java)
        val level = battery?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY) ?: 100
        return level in 0 until 20 && !isCharging(context)
    }

    private fun isCharging(context: Context): Boolean =
        context.getSystemService(BatteryManager::class.java)?.isCharging == true

    private fun observe(context: Context) {
        val r = object : BroadcastReceiver() {
            override fun onReceive(c: Context?, intent: Intent?) {
                kick()
            }
        }
        receiver = r
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_POWER_CONNECTED)
            addAction(Intent.ACTION_POWER_DISCONNECTED)
            addAction(Intent.ACTION_BATTERY_OKAY)
        }
        androidx.core.content.ContextCompat.registerReceiver(context, r, filter, androidx.core.content.ContextCompat.RECEIVER_NOT_EXPORTED)
        context.getSystemService(PowerManager::class.java)?.addThermalStatusListener(context.mainExecutor) { kick() }
    }

    /**
     * Writes the recording from [SpeechJobInput.fromMs] as 16 kHz mono signed 16-bit
     * little-endian PCM to [SpeechJobInput.pcmFile], with MediaExtractor and MediaCodec.
     */
    fun decode(input: SpeechJobInput) {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(input.audioFile)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            } ?: error("No audio track in ${input.audioFile}")
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            val fromUs = input.fromMs * 1000
            if (fromUs > 0) extractor.seekTo(fromUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            codec.configure(format, null, null, 0)
            codec.start()
            var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            var floatOut = false
            BufferedOutputStream(FileOutputStream(File(input.pcmFile)), 1 shl 16).use { out ->
                val info = MediaCodec.BufferInfo()
                var inputDone = false
                var outputDone = false
                while (!outputDone) {
                    if (!inputDone) {
                        val i = codec.dequeueInputBuffer(10_000)
                        if (i >= 0) {
                            val buf = codec.getInputBuffer(i)!!
                            val n = extractor.readSampleData(buf, 0)
                            if (n < 0) {
                                codec.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                inputDone = true
                            } else {
                                codec.queueInputBuffer(i, 0, n, extractor.sampleTime, 0)
                                extractor.advance()
                            }
                        }
                    }
                    val o = codec.dequeueOutputBuffer(info, 10_000)
                    when {
                        o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                            val f = codec.outputFormat
                            rate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                            floatOut = f.containsKey(MediaFormat.KEY_PCM_ENCODING) && f.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
                        }
                        o >= 0 -> {
                            if (info.size > 0 && info.presentationTimeUs >= fromUs - 1) {
                                val buf = codec.getOutputBuffer(o)!!.order(ByteOrder.LITTLE_ENDIAN)
                                buf.position(info.offset)
                                buf.limit(info.offset + info.size)
                                val pcm = shorts(buf, floatOut)
                                val mono = SpeechLogic.downmix(pcm, channels)
                                write(out, SpeechLogic.resample(mono, rate, input.sampleRate))
                            }
                            codec.releaseOutputBuffer(o, false)
                            if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                        }
                    }
                }
            }
            codec.stop()
            codec.release()
        } finally {
            extractor.release()
        }
    }

    private fun shorts(buf: ByteBuffer, float: Boolean): ShortArray =
        if (float) {
            val f = buf.asFloatBuffer()
            ShortArray(f.remaining()) { (f.get().coerceIn(-1f, 1f) * Short.MAX_VALUE).toInt().toShort() }
        } else {
            val s = buf.asShortBuffer()
            ShortArray(s.remaining()).also { s.get(it) }
        }

    private fun write(out: BufferedOutputStream, samples: ShortArray) {
        val bytes = ByteArray(samples.size * 2)
        for (i in samples.indices) {
            val v = samples[i].toInt()
            bytes[2 * i] = (v and 0xFF).toByte()
            bytes[2 * i + 1] = ((v shr 8) and 0xFF).toByte()
        }
        out.write(bytes)
    }

    private const val TAG = "SpeechQueue"
}
