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

/** What happens after a notebook recording stops (AUD-07, Ali 2026-11-27 R2): Ask offers Transcribe in a snackbar. */
enum class AfterStop(val key: String) {
    Ask("ask"),
    Always("always"),
    Never("never");

    companion object {
        fun of(key: String?): AfterStop? = entries.firstOrNull { it.key == key }
    }
}

/** The voice note and transcription settings of this device (AUD-07 to AUD-11). */
data class SpeechSettings(
    val recordMode: RecordMode = RecordMode.Hold,
    val afterStop: AfterStop = AfterStop.Ask,
    /** Under Always: wait for the charger before transcribing on its own. */
    val whileCharging: Boolean = false,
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

    /** When the queue runs jobs it was not asked for: Never leaves them, Always may wait for the charger. */
    val whenToRun: TranscribeWhen
        get() = when {
            afterStop == AfterStop.Never -> TranscribeWhen.Manual
            afterStop == AfterStop.Always && whileCharging -> TranscribeWhen.Charging
            else -> TranscribeWhen.Now
        }

    /** Notebook recordings are transcribed by themselves after Stop. */
    val afterRecording: Boolean get() = afterStop == AfterStop.Always

    fun jobOptions(
        again: Boolean = false,
        lang: String = language,
        model: String = this.model,
        speakersOnly: Boolean = false,
    ): SpeechJobOptions =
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
        afterStop = AfterStop.of(prefs.getString(KEY_AFTER_STOP, null)) ?: oldAfterStop(),
        whileCharging = prefs.getBoolean(KEY_CHARGING, prefs.getString(KEY_WHEN, null) == TranscribeWhen.Charging.key),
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
            .putString(KEY_AFTER_STOP, s.afterStop.key)
            .putBoolean(KEY_CHARGING, s.whileCharging)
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

    /** Before R2: "Only when I ask" or "notebook recordings too" off became Never, a chosen time Always; else Ask. */
    private fun oldAfterStop(): AfterStop {
        val old = prefs.getString(KEY_WHEN, null) ?: return AfterStop.Ask
        return if (old == TranscribeWhen.Manual.key || !prefs.getBoolean(KEY_AFTER, true)) AfterStop.Never else AfterStop.Always
    }

    companion object {
        private const val KEY_AFTER_STOP = "speech.afterStop"
        private const val KEY_CHARGING = "speech.whileCharging"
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
