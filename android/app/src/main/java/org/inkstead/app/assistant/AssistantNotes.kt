// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.assistant

import org.inkstead.app.knowledge.SystemSearchEntry
import org.inkstead.app.library.SearchHit
import java.net.URLEncoder

/**
 * What the system assistant may see (ORG-20), shared by App Functions and the App Actions links. The core's list
 * of titles for system search ([SystemSearchEntry]) is the allow list: it leaves out encrypted notes, anything in an
 * encrypted folder and locked notebooks, and is empty while "Show notes to the system assistant" is off. Only titles
 * go out, as in system search (Q-ORG-10). Pure: tested on the JVM.
 */
object AssistantNotes {
    const val MAX_RESULTS = 10

    /** One note as the assistant sees it: its title and the path the app opens. */
    data class Found(val title: String, val path: String, val notebook: Boolean)

    /** The search hits the assistant may name, in the search's order, one per note, at most [limit]. */
    fun allowed(hits: List<SearchHit>, allowed: List<SystemSearchEntry>, limit: Int = MAX_RESULTS): List<Found> {
        val byPath = allowed.associateBy { it.path }
        return hits.asSequence()
            .mapNotNull { hit -> byPath[hit.path] }
            .distinctBy { it.path }
            .take(limit)
            .map { Found(it.title, it.path, it.notebook) }
            .toList()
    }

    /** The allowed note at [path], or null when the assistant may not open it (or it is gone). */
    fun find(path: String, allowed: List<SystemSearchEntry>): Found? =
        allowed.firstOrNull { it.path == path }?.let { Found(it.title, it.path, it.notebook) }

    /** The app link that opens [path] (KnowledgeRoutes `assistant/open`); the app asks to unlock first when locked. */
    fun openLink(path: String): String = "inkstead://assistant/open?path=" + URLEncoder.encode(path, "UTF-8").replace("+", "%20")

    /** The app link that starts a recording; the app asks the person first (LinkSafety). */
    const val RECORD_LINK = "inkstead://assistant/record"

    /** The text of a new note: trimmed, at most [max] characters. */
    fun noteText(text: String?, max: Int = 10_000): String = text.orEmpty().trim().take(max)
}
