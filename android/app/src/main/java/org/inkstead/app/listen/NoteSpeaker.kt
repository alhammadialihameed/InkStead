// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.listen

import android.content.Context
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import java.io.File
import java.util.Locale

// Listen to a note (AUD-26) with the device's own voices: the core makes the script (one
// utterance per paragraph, heading or list item, each with its language; maths as words), this
// service reads it with TextToSpeech and, for "Save as recording", synthesizes it to WAV files
// with synthesizeToFile; AudioImport.convertToAdts turns those into AAC for the core's
// importSpokenRecording. The player and its controls are AUD-05's (Phase 4).
//
// Privacy: the system voices; network voices are left out, so nothing is sent anywhere.

/** One piece the voice reads, as the core's `listenScript` gives it. */
data class ListenUtterance(val text: String, val lang: String, val speaker: Int = 0, val heading: Boolean = false)

/** A voice of this device, for the core's `aiPickVoice`. */
data class ListenVoice(val id: String, val lang: String, val quality: Int)

object ListenMath {
    /** TextToSpeech's speech rate for a player speed of 0.5 to 2.0 (1 is normal). */
    fun rate(speed: Float): Float = speed.coerceIn(0.5f, 2.0f)

    /** 1 normal, 2 high, 3 very high; voices that need the network are not offered. */
    fun quality(q: Int, needsNetwork: Boolean): Int = when {
        needsNetwork -> 0
        q >= Voice.QUALITY_VERY_HIGH -> 3
        q >= Voice.QUALITY_HIGH -> 2
        else -> 1
    }

    /** The pause after a piece, in ms. */
    fun pauseMs(u: ListenUtterance): Long = if (u.heading) 600 else 250
}

class NoteSpeaker(context: Context, onReady: (Boolean) -> Unit) {
    /** The index of the piece being read, for the player's position. */
    var onUtterance: ((Int) -> Unit)? = null
    var onFinish: (() -> Unit)? = null
    private var count = 0

    private val tts: TextToSpeech = TextToSpeech(context.applicationContext) { status ->
        onReady(status == TextToSpeech.SUCCESS)
    }

    /** Reports the piece being read; "Save as recording" sets its own listener and puts this one back. */
    private val speaking = object : UtteranceProgressListener() {
        override fun onStart(utteranceId: String?) {
            utteranceId?.substringAfter("u-", "")?.toIntOrNull()?.let { onUtterance?.invoke(it) }
        }

        override fun onDone(utteranceId: String?) {
            val i = utteranceId?.substringAfter("u-", "")?.toIntOrNull() ?: return
            if (i == count - 1) onFinish?.invoke()
        }

        @Deprecated("Deprecated in Java")
        override fun onError(utteranceId: String?) = Unit
    }

    init {
        tts.setOnUtteranceProgressListener(speaking)
    }

    /** The voices of this device that work offline. */
    fun voices(): List<ListenVoice> = tts.voices.orEmpty()
        .filter { !it.isNetworkConnectionRequired }
        .map { ListenVoice(it.name, it.locale.toLanguageTag(), ListenMath.quality(it.quality, it.isNetworkConnectionRequired)) }

    private fun voiceFor(id: String): Voice? = tts.voices.orEmpty().firstOrNull { it.name == id }

    /**
     * Reads [script]; [voice] gives the voice id per language and speaker (from the core's
     * `aiPickVoice`). Throws [NoVoice] for a language without one.
     */
    fun speak(script: List<ListenUtterance>, speed: Float, voice: (String, Int) -> String?) {
        stop()
        count = script.size
        tts.setSpeechRate(ListenMath.rate(speed))
        script.forEachIndexed { i, u ->
            val v = voice(u.lang, u.speaker)?.let(::voiceFor) ?: throw NoVoice(u.lang)
            tts.voice = v
            tts.speak(u.text, TextToSpeech.QUEUE_ADD, Bundle(), "u-$i")
            tts.playSilentUtterance(ListenMath.pauseMs(u), TextToSpeech.QUEUE_ADD, "p-$i")
        }
    }

    fun stop() {
        tts.stop()
    }

    /**
     * "Save as recording": synthesizes each piece into a WAV file in [dir], one after another,
     * and calls [done] with the files in order. Join them with AudioImport before handing them
     * to the core.
     */
    fun write(script: List<ListenUtterance>, speed: Float, voice: (String, Int) -> String?, dir: File, done: (Result<List<File>>) -> Unit) {
        val files = script.indices.map { File(dir, "spoken-$it.wav") }
        tts.setSpeechRate(ListenMath.rate(speed))
        var left = script.size
        tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) = Unit

            override fun onDone(utteranceId: String?) {
                left -= 1
                if (left == 0) {
                    tts.setOnUtteranceProgressListener(speaking)
                    done(Result.success(files))
                }
            }

            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
                tts.stop()
                tts.setOnUtteranceProgressListener(speaking)
                failed(files, IllegalStateException("The spoken version could not be saved."), done)
            }
        })
        try {
            script.forEachIndexed { i, u ->
                tts.voice = voice(u.lang, u.speaker)?.let(::voiceFor) ?: throw NoVoice(u.lang)
                tts.synthesizeToFile(u.text, Bundle(), files[i], "w-$i")
            }
        } catch (e: NoVoice) {
            tts.setOnUtteranceProgressListener(speaking)
            failed(files, e, done)
        }
    }

    fun shutdown() = tts.shutdown()

    /** No voice is installed for [lang]: link to the system's voice settings. */
    class NoVoice(val lang: String) : Exception("No voice is installed for $lang.")

    companion object {
        /**
         * A save that failed: the pieces written so far are deleted (they hold the note's text as
         * audio, outside any encryption), then [done] hears of it.
         */
        internal fun failed(files: List<File>, e: Throwable, done: (Result<List<File>>) -> Unit) {
            for (f in files) f.delete()
            done(Result.failure(e))
        }

        /** The system's text-to-speech settings, for "No voice for this language". */
        const val VOICE_SETTINGS_ACTION = "com.android.settings.TTS_SETTINGS"

        fun regionOf(locale: Locale = Locale.getDefault()): String = locale.country
    }
}
