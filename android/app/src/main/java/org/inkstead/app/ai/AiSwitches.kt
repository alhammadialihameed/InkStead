// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

// AUD-22: the AI features switch and one switch per feature, kept by the core in the synced
// settings (`ai.enabled`, `ai.feature.<name>`). Off by default; off means gone, so every entry
// point of a feature for which [AiState.shows] is false stays hidden. Recognition (handwriting,
// OCR, transcription, maths) is not behind these switches.
//
// Privacy: with AI on, models still run on this device unless the person picked an external
// engine and approved what is sent (AUD-20).

/** A feature behind the AI switch, in the order Settings lists them; [key] is the core's name. */
enum class AiSwitch(val key: String) {
    Summaries("summaries"),
    Ask("ask"),
    NoteViews("noteViews"),
    AskSelection("askSelection"),
    AskRecording("askRecording"),

    /** "Listen as a conversation"; reading aloud works with AI off. */
    Listen("listen"),
    GenerateCards("generateCards"),

    /** Writing Tools: iPad and iPhone only, never shown on Android. */
    WritingTools("writingTools"),
    ;

    companion object {
        fun of(key: String): AiSwitch? = entries.firstOrNull { it.key == key }
    }
}

/** The switch a feature needs; transcription is recognition and has none. */
val AiFeature.switch: AiSwitch?
    get() = when (this) {
        AiFeature.Summarize -> AiSwitch.Summaries
        AiFeature.Ask -> AiSwitch.Ask
        AiFeature.Quiz -> AiSwitch.GenerateCards
        AiFeature.Transcribe -> null
    }

data class AiState(
    /** The master switch, after the managed setting. */
    val enabled: Boolean = false,
    /** A managed setting turned AI off: hide the switch too. */
    val managedOff: Boolean = false,
    /** Each feature's own switch; shown only when [enabled]. */
    val features: Map<AiSwitch, Boolean> = AiSwitch.entries.associateWith { true },
    /** "Waiting for a model" under the switches. */
    val waitingForModel: Boolean = false,
    /** The quiet "Turn on AI features" card. */
    val showCard: Boolean = true,
) {
    fun shows(feature: AiSwitch): Boolean =
        enabled && feature != AiSwitch.WritingTools && (features[feature] ?: true)
}

/** The switches as a service; [AiService] has them. */
interface AiSwitchService {
    val aiState: AiState

    /** Off stops what this device is generating. */
    fun setAiEnabled(on: Boolean)
    fun setFeatureSwitch(feature: AiSwitch, on: Boolean)

    /** The managed setting (schools, companies): AI off here, switch hidden. */
    fun setManagedOff(off: Boolean)
    fun closeAiCard()

    /** For "Also remove the downloaded models (2.1 GB)". */
    val downloadedModelsBytes: Long
    fun removeDownloadedModels(): Int
}
