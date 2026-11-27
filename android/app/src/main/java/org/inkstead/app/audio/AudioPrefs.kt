// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import android.content.Context

/** How tappable strokes are marked while the player is open (AUD-02). */
enum class TapMarks(val key: String) {
    Dotted("dotted"),
    Glow("glow"),
    Nothing("nothing");

    companion object {
        fun of(key: String?): TapMarks = entries.firstOrNull { it.key == key } ?: Dotted
    }
}

/** The microphone to record with (AUD-01). */
enum class MicSource(val key: String) {
    Automatic("auto"),
    BuiltIn("builtin"),
    External("external");

    companion object {
        fun of(key: String?): MicSource = entries.firstOrNull { it.key == key } ?: Automatic
    }
}

/** The audio settings of this device (AUD-01 to AUD-05); defaults as in the spec. */
data class AudioSettings(
    val quality: AudioQuality = AudioQuality.Standard,
    val micSource: MicSource = MicSource.Automatic,
    val noiseSuppression: Boolean = false,
    val notice: Boolean = true,
    val autoResume: Boolean = true,
    val leadInS: Int = 2,
    val tapMarks: TapMarks = TapMarks.Dotted,
    val skipS: Int = 15,
    val defaultSpeed: Float = 1f,
    /** Skip silence in the player's options (flow 5, Main): the player leaves out silent stretches. */
    val skipSilence: Boolean = false,
    /** "Keep playing after leaving the notebook" (flow 5, Ali 2026-11-27 R11); the library shows a mini player. */
    val keepPlaying: Boolean = true,
)

/** Keeps [AudioSettings] in the app's shared preferences, next to the other device settings. */
class AudioPrefs(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("inkstead", Context.MODE_PRIVATE)

    fun load(): AudioSettings = AudioSettings(
        quality = AudioQuality.of(prefs.getString(KEY_QUALITY, null)),
        micSource = MicSource.of(prefs.getString(KEY_MIC, null)),
        noiseSuppression = prefs.getBoolean(KEY_NOISE, false),
        notice = prefs.getBoolean(KEY_NOTICE, true),
        autoResume = prefs.getBoolean(KEY_AUTO_RESUME, true),
        leadInS = prefs.getInt(KEY_LEAD_IN, 2).takeIf { it in AudioChoices.leadIns } ?: 2,
        tapMarks = TapMarks.of(prefs.getString(KEY_TAP_MARKS, null)),
        skipS = prefs.getInt(KEY_SKIP, 15).takeIf { it in AudioChoices.skipSteps } ?: 15,
        defaultSpeed = PlaybackSpeeds.nearest(prefs.getFloat(KEY_SPEED, 1f)),
        skipSilence = prefs.getBoolean(KEY_SKIP_SILENCE, false),
        keepPlaying = prefs.getBoolean(KEY_KEEP_PLAYING, true),
    )

    fun save(s: AudioSettings) {
        prefs.edit()
            .putString(KEY_QUALITY, s.quality.key)
            .putString(KEY_MIC, s.micSource.key)
            .putBoolean(KEY_NOISE, s.noiseSuppression)
            .putBoolean(KEY_NOTICE, s.notice)
            .putBoolean(KEY_AUTO_RESUME, s.autoResume)
            .putInt(KEY_LEAD_IN, s.leadInS)
            .putString(KEY_TAP_MARKS, s.tapMarks.key)
            .putInt(KEY_SKIP, s.skipS)
            .putFloat(KEY_SPEED, s.defaultSpeed)
            .putBoolean(KEY_SKIP_SILENCE, s.skipSilence)
            .putBoolean(KEY_KEEP_PLAYING, s.keepPlaying)
            .apply()
        listeners.forEach { it(s) }
    }

    /** The "Let others know you are recording" notice is shown once per install. */
    var noticeShown: Boolean
        get() = prefs.getBoolean(KEY_NOTICE_SHOWN, false)
        set(value) = prefs.edit().putBoolean(KEY_NOTICE_SHOWN, value).apply()

    /** The microphone permission was refused once; the next refusal sends people to Settings. */
    var micAsked: Boolean
        get() = prefs.getBoolean(KEY_MIC_ASKED, false)
        set(value) = prefs.edit().putBoolean(KEY_MIC_ASKED, value).apply()

    /** The tip after the first tap on a stroke, shown once. */
    var tapTipShown: Boolean
        get() = prefs.getBoolean(KEY_TAP_TIP, false)
        set(value) = prefs.edit().putBoolean(KEY_TAP_TIP, value).apply()

    companion object {
        private const val KEY_KEEP_PLAYING = "audio.keepPlaying"
        private const val KEY_QUALITY = "audio.quality"
        private const val KEY_MIC = "audio.mic"
        private const val KEY_NOISE = "audio.noiseSuppression"
        private const val KEY_NOTICE = "audio.notice"
        private const val KEY_NOTICE_SHOWN = "audio.noticeShown"
        private const val KEY_AUTO_RESUME = "audio.autoResume"
        private const val KEY_LEAD_IN = "audio.leadIn"
        private const val KEY_TAP_MARKS = "audio.tapMarks"
        private const val KEY_SKIP = "audio.skip"
        private const val KEY_SPEED = "audio.speed"
        private const val KEY_SKIP_SILENCE = "audio.skipSilence"
        private const val KEY_MIC_ASKED = "audio.micAsked"
        private const val KEY_TAP_TIP = "audio.tapTip"

        /** Open editors pick a change in Settings up at once. */
        private val listeners = java.util.concurrent.CopyOnWriteArrayList<(AudioSettings) -> Unit>()
        fun addListener(l: (AudioSettings) -> Unit) { listeners += l }
        fun removeListener(l: (AudioSettings) -> Unit) { listeners -= l }
    }
}
