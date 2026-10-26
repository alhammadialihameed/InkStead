// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

/*
 * Where the app is: a place in the sidebar, and optionally an open document over it. Both are
 * kept as short strings so that rememberSaveable restores them after rotation or process death.
 * No Android imports, so the codec is tested on the JVM.
 */

/** A place in the sidebar, shown in the content area. */
sealed interface Place {
    /** A library folder; "" is All notes. */
    data class Folder(val path: String) : Place
    data class Tag(val tag: String) : Place
    data object Search : Place
    data object Recent : Place
    data object Pinned : Place
    data object Tags : Place
    data object VoiceNotes : Place
    data object Study : Place
    data object Tasks : Place
    data object Trash : Place

    fun encode(): String = when (this) {
        is Folder -> "folder:$path"
        is Tag -> "tag:$tag"
        Search -> "search"
        Recent -> "recent"
        Pinned -> "pinned"
        Tags -> "tags"
        VoiceNotes -> "voice"
        Study -> "study"
        Tasks -> "tasks"
        Trash -> "trash"
    }

    companion object {
        val AllNotes: Place = Folder("")

        fun decode(value: String?): Place = when {
            value == null -> AllNotes
            value.startsWith("folder:") -> Folder(value.removePrefix("folder:"))
            value.startsWith("tag:") -> Tag(value.removePrefix("tag:"))
            else -> when (value) {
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
    data class Notebook(val id: String) : OpenDoc

    /** A Markdown note; [line] is where to put the cursor (from a search hit or a backlink). */
    data class Note(val path: String, val line: Int? = null) : OpenDoc

    fun encode(): String = when (this) {
        is Notebook -> "notebook:$id"
        is Note -> "note:${line ?: ""}:$path"
    }

    companion object {
        fun decode(value: String?): OpenDoc? = when {
            value == null -> null
            value.startsWith("notebook:") -> Notebook(value.removePrefix("notebook:"))
            value.startsWith("note:") -> {
                val rest = value.removePrefix("note:")
                val line = rest.substringBefore(':').toIntOrNull()
                Note(rest.substringAfter(':'), line)
            }
            else -> null
        }
    }
}
