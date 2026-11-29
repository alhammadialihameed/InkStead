// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import org.inkstead.app.listen.ListenUtterance
import org.inkstead.app.listen.ListenVoice

// AUD-26: what "Listen" reads, from the core; NoteSpeaker reads it with the device's voices.
// Reading aloud is not an AI feature; "Listen as a conversation" needs the AI switch and its own.

interface AiListenService {
    /** Blocking: the script of a note, notebook or PDF. */
    fun listenScript(path: String): List<ListenUtterance>

    /** "Listen as a conversation": run the plan, then [conversationScript]. */
    fun prepareListenConversation(path: String, key: String?): AiPlan
    fun conversationScript(plan: AiPlan, noteLang: String): List<ListenUtterance>

    /** The script of a Markdown text (a note view read aloud, AUD-26 in the Views panel). */
    fun listenScriptOf(markdown: String, noteLang: String): List<ListenUtterance> =
        markdown.split(Regex("\\n\\s*\\n")).map { it.trim() }.filter { it.isNotEmpty() }.map { block ->
            val heading = block.startsWith("#")
            ListenUtterance(block.trimStart('#', ' ', '-', '*').replace(Regex("[*_`]"), ""), noteLang, 0, heading)
        }

    /**
     * The voice for [lang]: the chosen one, else the best of this device; null when none is installed (say so, link to
     * the voice settings). The core's `aiPickVoice`; without it, the best voice of the language.
     */
    fun pickVoice(lang: String, voices: List<ListenVoice>, chosen: String?, region: String): String? =
        voices.firstOrNull { it.id == chosen }?.id
            ?: voices.filter { ListenVoices.sameLanguage(it.lang, lang) }.maxByOrNull { it.quality }?.id

    /** Two voices for a conversation (the same one twice when there is one); empty when none. */
    fun conversationVoices(lang: String, voices: List<ListenVoice>, region: String): List<String> {
        val ofLang = voices.filter { ListenVoices.sameLanguage(it.lang, lang) }.sortedByDescending { it.quality }
        val first = ofLang.firstOrNull() ?: return emptyList()
        return listOf(first.id, (ofLang.getOrNull(1) ?: first).id)
    }
}

object ListenVoices {
    /** `en-GB` and `en` are one language. */
    fun sameLanguage(a: String, b: String): Boolean =
        a.substringBefore('-').substringBefore('_').equals(b.substringBefore('-').substringBefore('_'), ignoreCase = true)
}
