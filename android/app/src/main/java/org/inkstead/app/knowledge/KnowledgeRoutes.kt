// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.ui.OpenDoc
import org.inkstead.app.ui.Place

/**
 * Where M6 items open. The library lists `.base`, `todo.txt` and `calendar.txt` as files; they
 * open in their own screens, chosen by name, not in the Markdown editor.
 */
object KnowledgeRoutes {
    const val BASE = "base"
    const val TODO = "todo"
    const val CALENDAR = "calendar"
    const val SLIDES = "slides"
    const val TODAY = "today"

    /** The screen for a library file, or null when it is not an M6 file. */
    fun docFor(path: String, todoPath: String = "todo.txt", calendarPath: String = "calendar.txt"): OpenDoc.Knowledge? {
        val name = path.substringAfterLast('/').lowercase()
        return when {
            name.endsWith(".base") -> OpenDoc.Knowledge(BASE, path)
            path.equals(todoPath, ignoreCase = true) || name == "todo.txt" || name == "done.txt" -> OpenDoc.Knowledge(TODO, path)
            path.equals(calendarPath, ignoreCase = true) || name == "calendar.txt" -> OpenDoc.Knowledge(CALENDAR, path)
            else -> null
        }
    }

    /**
     * An app link: `inkstead://daily`, `inkstead://tasks`, `inkstead://todo`, `inkstead://calendar`,
     * `inkstead://capture?kind=note|notebook&via=widget|tile|shortcut` and `inkstead://open?path=…&line=…`.
     */
    sealed interface Link {
        data class Go(val place: Place) : Link
        data class Open(val path: String, val line: Int?) : Link
        data class OpenNotebook(val id: String) : Link
        data object Daily : Link
        data class Capture(val kind: String, val via: String = "link") : Link

        /** ORG-20, from Google Assistant, Gemini or a shortcut. */
        data class NewNote(val text: String) : Link
        data class AddToNote(val path: String, val text: String) : Link
        data class AddTask(val text: String, val due: String?) : Link

        /** Start a recording: as the library's Record, a new voice note (flow 1). */
        data object Record : Link

        /** Find notes (ORG-20): Search with the assistant's words already in the field. */
        data class Find(val query: String) : Link
    }

    fun parseLink(uri: String): Link? {
        if (!uri.startsWith("inkstead://")) return null
        val rest = uri.removePrefix("inkstead://")
        val host = rest.substringBefore('?').trimEnd('/')
        val query = rest.substringAfter('?', "").split('&').filter { '=' in it }.associate {
            it.substringBefore('=') to java.net.URLDecoder.decode(it.substringAfter('='), "UTF-8")
        }
        return when (host) {
            "daily", "today" -> Link.Daily
            "tasks" -> Link.Go(Place.Tasks)
            "todo" -> Link.Go(Place.Knowledge(TODO))
            "calendar" -> Link.Go(Place.Knowledge(CALENDAR))
            "capture" -> if (query["kind"] == "voice") {
                Link.Record
            } else {
                Link.Capture(
                    query["kind"]?.takeIf { it == "notebook" || it == "note" } ?: "note",
                    query["via"]?.takeIf { it in CAPTURE_VIA } ?: "link",
                )
            }
            "open" -> query["path"]?.takeIf { it.isNotEmpty() }?.let { Link.Open(it, query["line"]?.toIntOrNull()) }
            "open-notebook" -> query["id"]?.takeIf { it.isNotBlank() }?.let { Link.OpenNotebook(it) }
            // ORG-20: the actions offered to the system assistant (res/xml/shortcuts_knowledge.xml).
            "assistant/find" -> query["q"]?.trim()?.takeIf { it.isNotEmpty() }?.let { Link.Find(it) } ?: Link.Go(Place.Search)
            "assistant/record" -> Link.Record
            "assistant/tasks" -> Link.Go(Place.Tasks)
            "assistant/new" -> Link.NewNote(query["text"].orEmpty())
            "assistant/open" -> query["path"]?.takeIf { it.isNotEmpty() }?.let { Link.Open(it, null) }
            "assistant/add" -> {
                val path = query["path"].orEmpty()
                val text = query["text"].orEmpty()
                if (path.isEmpty() || text.isBlank()) null else Link.AddToNote(path, text)
            }
            "assistant/task" -> query["text"]?.takeIf { it.isNotBlank() }?.let {
                Link.AddTask(it, query["due"]?.takeIf { d -> Regex("\\d{4}-\\d{2}-\\d{2}").matches(d) })
            }
            else -> null
        }
    }

    /** Where a quick capture came from, kept in the manifest as `capturedVia`. */
    val CAPTURE_VIA = setOf("widget", "tile", "shortcut", "link", "notes-role")

    fun captureLink(kind: String, via: String): String = "inkstead://capture?kind=$kind&via=$via"

    fun openLink(path: String, line: Int? = null): String =
        "inkstead://open?path=" + java.net.URLEncoder.encode(path, "UTF-8").replace("+", "%20") + (line?.let { "&line=$it" } ?: "")

    fun openNotebookLink(id: String): String = "inkstead://open-notebook?id=" + java.net.URLEncoder.encode(id, "UTF-8")
}
