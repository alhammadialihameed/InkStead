// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

// AUD-24 and AUD-25: asking about a selection and during a recording. Both are questions in a
// chat (AUD-17), so "Continue in Ask" carries on in the same chat. The card and the side panel
// are native (Phase 4).
//
// Privacy: the plan names the engine and every passage before anything is sent; an external
// engine needs the consent sheet (AUD-20). Nothing is stored unless the person saves the chat,
// puts the answer on the page, or asks during a recording (kept in the recording's `.vtt`).

enum class AskSuggestion(val question: String) {
    Explain("Explain this."),
    Check("Check this for mistakes, step by step."),
    Summarize("Summarize this."),
}

data class TranscriptLine(val startMs: Long, val endMs: Long, val text: String)

data class RecordingQuestion(val question: String, val answer: String, val atMs: Long? = null)

interface AiAskService {
    /** Blocking. [text] is the selection's recognized text and maths; [picture] (PNG or JPEG) goes only to an engine that reads pictures. */
    fun prepareAskSelection(chat: AiChat, path: String, text: String, picture: ByteArray?, question: String, key: String?): AiPlan

    /** Blocking. From the transcript so far and the note. */
    fun prepareAskRecording(
        chat: AiChat,
        notePath: String,
        recording: String,
        lines: List<TranscriptLine>,
        question: String,
        key: String?,
    ): AiPlan

    /** Blocking. From the live transcript the core keeps while recording. */
    fun prepareAskLive(chat: AiChat, notePath: String, recording: String, question: String, key: String?): AiPlan

    /** The moment the plan's last answer refers to. */
    fun answerTime(plan: AiPlan): Long?
    fun saveRecordingQuestions(transcriptPath: String, questions: List<RecordingQuestion>)
    fun recordingQuestions(transcriptPath: String): List<RecordingQuestion>
}
