// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

/*
 * Where the app is: a place in the sidebar, and optionally an open document over it. Both are
 * kept as short strings so that rememberSaveable restores them after rotation or process death.
 * No Android imports, so the codec is tested on the JVM.
 */

/** A place in the sidebar, shown in the content area. */
sealed interface Place {
    /** The phone's Notes home (#255): search, Continue, the places and the folders. */
    data object Home : Place

    /** A library folder; "" is All notes. */
    data class Folder(val path: String) : Place
    data class Tag(val tag: String, val board: Boolean = false) : Place
    data object Search : Place
    data object Recent : Place
    data object Pinned : Place
    data object Tags : Place
    data object VoiceNotes : Place
    data object Study : Place
    data object Tasks : Place
    data object Trash : Place

    /** M6: Today, todo.txt and calendar.txt ([view] is "today", "todo" or "calendar"). */
    data class Knowledge(val view: String) : Place

    fun encode(): String = when (this) {
        Home -> "home"
        is Folder -> "folder:$path"
        is Tag -> if (board) "tag-board:$tag" else "tag:$tag"
        Search -> "search"
        Recent -> "recent"
        Pinned -> "pinned"
        Tags -> "tags"
        VoiceNotes -> "voice"
        Study -> "study"
        Tasks -> "tasks"
        Trash -> "trash"
        is Knowledge -> "kb:$view"
    }

    companion object {
        val AllNotes: Place = Folder("")

        fun decode(value: String?): Place = when {
            value == null -> AllNotes
            value.startsWith("folder:") -> Folder(value.removePrefix("folder:"))
            value.startsWith("tag-board:") -> Tag(value.removePrefix("tag-board:"), board = true)
            value.startsWith("tag:") -> Tag(value.removePrefix("tag:"))
            value.startsWith("kb:") -> Knowledge(value.removePrefix("kb:"))
            else -> when (value) {
                "home" -> Home
                "search" -> Search
                "recent" -> Recent
                "pinned" -> Pinned
                "tags" -> Tags
                "voice" -> VoiceNotes
                "study" -> Study
                "tasks" -> Tasks
                "trash" -> Trash
                else -> AllNotes
            }
        }
    }
}

/** A document open full screen over the frame. */
sealed interface OpenDoc {
    /**
     * A notebook by id. [path] is its place in the library, for "continue where you left off"
     * (empty when unknown); [pageId] is the page to open first.
     */
    data class Notebook(val id: String, val path: String = "", val pageId: String? = null) : OpenDoc

    /** A Markdown note; [line] is where to put the cursor (from a search hit or a backlink). */
    data class Note(val path: String, val line: Int? = null) : OpenDoc

    /** A PDF or EPUB; [page] is the PDF page to open, counted from 0 (from `#page=N`). */
    data class Document(val path: String, val page: Int? = null) : OpenDoc

    /** M6: a database view, todo.txt, calendar.txt or a slide show ([kind] base, todo, calendar, slides). */
    data class Knowledge(val kind: String, val path: String) : OpenDoc

    fun encode(): String = when (this) {
        // Ids never contain "|"; the path goes last because it may contain anything.
        is Notebook -> if (path.isEmpty() && pageId == null) "notebook:$id" else "notebook:$id|${pageId ?: ""}|$path"
        is Note -> "note:${line ?: ""}:$path"
        is Document -> "document:${page ?: ""}:$path"
        is Knowledge -> "kb:$kind:$path"
    }

    companion object {
        fun decode(value: String?): OpenDoc? = when {
            value == null -> null
            value.startsWith("notebook:") -> {
                val rest = value.removePrefix("notebook:")
                if ('|' !in rest) {
                    Notebook(rest)
                } else {
                    val parts = rest.split('|', limit = 3)
                    Notebook(parts[0], parts.getOrElse(2) { "" }, parts.getOrNull(1)?.ifEmpty { null })
                }
            }
            value.startsWith("note:") -> {
                val rest = value.removePrefix("note:")
                val line = rest.substringBefore(':').toIntOrNull()
                Note(rest.substringAfter(':'), line)
            }
            value.startsWith("kb:") -> {
                val rest = value.removePrefix("kb:")
                Knowledge(rest.substringBefore(':'), rest.substringAfter(':'))
            }
            value.startsWith("document:") -> {
                val rest = value.removePrefix("document:")
                Document(rest.substringAfter(':'), rest.substringBefore(':').toIntOrNull())
            }
            else -> null
        }
    }
}
