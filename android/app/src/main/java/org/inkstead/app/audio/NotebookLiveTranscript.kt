// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.PowerManager
import android.util.Log
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit
import org.inkstead.app.speech.SpeechLibrary
import org.inkstead.app.speech.pcm16ToFloat

/**
 * AUD-25: the core's live transcript while a notebook records, so "Ask during the recording" has what was said so
 * far. Only voice notes fed it before, and Ask during a notebook recording always heard "the live transcript is off".
 * It runs only while this notebook records, Ask can be shown (AI and its switch on) and Settings › Speech › Live
 * transcript is on, and never while a voice note holds the live transcript. The microphone's samples go to the core;
 * a live pass runs once a second, with the voice notes' low-power rule. Main thread.
 */
object NotebookLiveTranscript {
    private val worker = Executors.newSingleThreadScheduledExecutor { r -> Thread(r, "inkstead-notebook-live").apply { isDaemon = true } }

    @Volatile private var lib: SpeechLibrary? = null
    private var passes: ScheduledFuture<*>? = null

    val running: Boolean get() = lib != null

    /** Whether a notebook recording feeds the live transcript. */
    fun wanted(recording: Boolean, askShown: Boolean, liveSetting: Boolean, voiceNoteRecording: Boolean): Boolean =
        recording && askShown && liveSetting && !voiceNoteRecording

    /** Starts or stops the feed; quietly off without a speech model. */
    fun update(context: Context, wanted: Boolean, speech: SpeechLibrary?, lang: String) {
        if (!wanted || speech == null) {
            stop()
            return
        }
        if (lib === speech) return
        stop()
        if (runCatching { speech.startLiveTranscript(lang, MicEncoder.SAMPLE_RATE) }.isFailure) return
        lib = speech
        AudioRecorder.pcmTap = { pcm, bytes -> lib?.pushLiveAudio(pcm16ToFloat(pcm, bytes), MicEncoder.SAMPLE_RATE) }
        val app = context.applicationContext
        passes = worker.scheduleWithFixedDelay({
            val l = lib ?: return@scheduleWithFixedDelay
            l.setLiveLowPower(lowPower(app))
            runCatching { l.stepLiveTranscript() }.onFailure {
                Log.w(TAG, "Live transcript stopped", it)
                stop()
            }
        }, 1, 1, TimeUnit.SECONDS)
    }

    fun stop() {
        val l = lib ?: return
        lib = null
        AudioRecorder.pcmTap = null
        passes?.cancel(false)
        passes = null
        runCatching { l.stopLiveTranscript() }
    }

    /** Under 20% and not charging, battery saver, or a hot device (AUD-08), as for voice notes. */
    private fun lowPower(context: Context): Boolean {
        val power = context.getSystemService(PowerManager::class.java)
        if (power?.isPowerSaveMode == true) return true
        if (android.os.Build.VERSION.SDK_INT >= 29 && (power?.currentThermalStatus ?: 0) >= PowerManager.THERMAL_STATUS_SEVERE) return true
        val battery = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED)) ?: return false
        val level = battery.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
        val scale = battery.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
        val charging = battery.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0
        return !charging && level >= 0 && scale > 0 && level * 100 / scale < 20
    }

    private const val TAG = "NotebookLive"
}
