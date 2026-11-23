// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import org.inkstead.app.listen.ListenUtterance

// AUD-26: what "Listen" reads, from the core; NoteSpeaker reads it with the device's voices.
// Reading aloud is not an AI feature; "Listen as a conversation" needs the AI switch and its own.

interface AiListenService {
    /** Blocking: the script of a note, notebook or PDF. */
    fun listenScript(path: String): List<ListenUtterance>

    /** "Listen as a conversation": run the plan, then [conversationScript]. */
    fun prepareListenConversation(path: String, key: String?): AiPlan
    fun conversationScript(plan: AiPlan, noteLang: String): List<ListenUtterance>
}
