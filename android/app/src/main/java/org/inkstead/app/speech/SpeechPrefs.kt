// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import android.content.Context

/** How the microphone button of the voice notes works (AUD-07). */
enum class RecordMode(val key: String) {
    /** Hold to talk, slide to cancel, slide up to lock. */
    Hold("hold"),

    /** Tap to start, tap to stop. */
    Tap("tap");

    companion object {
        fun of(key: String?): RecordMode = entries.firstOrNull { it.key == key } ?: Hold
    }
}

/** When recordings are transcribed (AUD-08). */
enum class TranscribeWhen(val key: String) {
    Now("now"),
    Charging("charging"),
    Manual("manual");

    companion object {
        fun of(key: String?): TranscribeWhen = entries.firstOrNull { it.key == key } ?: Now
    }
}

/** The voice note and transcription settings of this device (AUD-07 to AUD-11). */
data class SpeechSettings(
    val recordMode: RecordMode = RecordMode.Hold,
    val whenToRun: TranscribeWhen = TranscribeWhen.Now,
    /** Transcribe notebook recordings after they stop. */
    val afterRecording: Boolean = true,
    /** `auto` or a Whisper language code. */
    val language: String = "auto",
    /** Model id; empty for the recommended one. */
    val model: String = "",
    val translate: Boolean = false,
    val vocabulary: Boolean = true,
    val showTimes: Boolean = false,
    val pauseS: Int = 2,
    val wifiOnly: Boolean = true,
    /** "Identify speakers" for new transcripts (AUD-10), with a speaker model. */
    val speakers: Boolean = false,
    /** Live transcript while recording a voice note (AUD-07); off for the battery. */
    val liveTranscript: Boolean = false,
) {
    val pauseMs: Long get() = pauseS.coerceAtLeast(1) * 1000L

    fun jobOptions(again: Boolean = false, lang: String = language, speakersOnly: Boolean = false): SpeechJobOptions =
        SpeechJobOptions(
            lang = lang,
            model = model,
            translate = translate,
            vocabulary = vocabulary,
            speakers = speakers || speakersOnly,
            speakersOnly = speakersOnly,
            again = again,
        )

    companion object {
        /** The languages offered in the picker; the core takes any Whisper code. */
        val languages = listOf("auto", "en", "nl", "ar", "de", "fr", "es", "it", "pt", "tr", "pl", "uk", "ru", "zh", "ja", "ko", "hi")
        val pauses = listOf(1, 2, 3, 5)
    }
}

/** Keeps [SpeechSettings] in the app's shared preferences. */
class SpeechPrefs(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("inkstead", Context.MODE_PRIVATE)

    fun load(): SpeechSettings = SpeechSettings(
        recordMode = RecordMode.of(prefs.getString(KEY_RECORD, null)),
        whenToRun = TranscribeWhen.of(prefs.getString(KEY_WHEN, null)),
        afterRecording = prefs.getBoolean(KEY_AFTER, true),
        language = prefs.getString(KEY_LANG, null) ?: "auto",
        model = prefs.getString(KEY_MODEL, null).orEmpty(),
        translate = prefs.getBoolean(KEY_TRANSLATE, false),
        vocabulary = prefs.getBoolean(KEY_VOCABULARY, true),
        showTimes = prefs.getBoolean(KEY_TIMES, false),
        pauseS = prefs.getInt(KEY_PAUSE, 2).takeIf { it in SpeechSettings.pauses } ?: 2,
        wifiOnly = prefs.getBoolean(KEY_WIFI, true),
        speakers = prefs.getBoolean(KEY_SPEAKERS, false),
        liveTranscript = prefs.getBoolean(KEY_LIVE, false),
    )

    fun save(s: SpeechSettings) {
        prefs.edit()
            .putString(KEY_RECORD, s.recordMode.key)
            .putString(KEY_WHEN, s.whenToRun.key)
            .putBoolean(KEY_AFTER, s.afterRecording)
            .putString(KEY_LANG, s.language)
            .putString(KEY_MODEL, s.model)
            .putBoolean(KEY_TRANSLATE, s.translate)
            .putBoolean(KEY_VOCABULARY, s.vocabulary)
            .putBoolean(KEY_TIMES, s.showTimes)
            .putInt(KEY_PAUSE, s.pauseS)
            .putBoolean(KEY_WIFI, s.wifiOnly)
            .putBoolean(KEY_SPEAKERS, s.speakers)
            .putBoolean(KEY_LIVE, s.liveTranscript)
            .apply()
    }

    companion object {
        private const val KEY_RECORD = "speech.recordMode"
        private const val KEY_WHEN = "speech.when"
        private const val KEY_AFTER = "speech.afterRecording"
        private const val KEY_LANG = "speech.language"
        private const val KEY_MODEL = "speech.model"
        private const val KEY_TRANSLATE = "speech.translate"
        private const val KEY_VOCABULARY = "speech.vocabulary"
        private const val KEY_TIMES = "speech.showTimes"
        private const val KEY_PAUSE = "speech.pause"
        private const val KEY_WIFI = "speech.wifiOnly"
        private const val KEY_SPEAKERS = "speech.speakers"
        private const val KEY_LIVE = "speech.live"
    }
}
