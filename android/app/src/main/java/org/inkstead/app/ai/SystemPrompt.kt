// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

/**
 * The messages the core sends, as one prompt for a system model that takes a single text (Gemini
 * Nano through ML Kit GenAI, AUD-23): the instructions first, then the turns, earlier ones
 * labelled so a follow-up keeps its context.
 */
object SystemPrompt {
    /** Gemini Nano's input limit, in tokens; the core splits longer notes into parts. */
    const val CONTEXT_TOKENS = 4000

    fun of(messages: List<Pair<String, String>>): String {
        val instructions = messages.filter { it.first == "system" }.joinToString("\n\n") { it.second }
        val turns = messages.filter { it.first != "system" }
        val body = if (turns.size == 1) {
            turns[0].second
        } else {
            turns.joinToString("\n\n") { (role, text) -> (if (role == "assistant") "Answer: " else "Question: ") + text }
        }
        return if (instructions.isEmpty()) body else "$instructions\n\n$body"
    }
}
