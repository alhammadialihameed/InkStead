// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

enum class FolderLayout { Grid, List }

/** How one folder is shown (ORG-04). Kept per folder in app-local settings for now. */
data class FolderView(val layout: FolderLayout, val sort: SortOrder) {

    /** A short string for shared preferences: "grid,name,asc,first". */
    fun encode(): String = listOf(
        layout.name.lowercase(),
        sort.field.name.lowercase(),
        if (sort.ascending) "asc" else "desc",
        if (sort.foldersFirst) "first" else "mixed",
    ).joinToString(",")

    companion object {
        /**
         * A folder without a view of its own (flow 1): grid, last edited first, folders first.
         * A folder whose view was changed keeps what was stored for it.
         */
        val Default = FolderView(FolderLayout.Grid, SortOrder(SortField.Modified, ascending = false, foldersFirst = true))

        fun decode(value: String?): FolderView {
            val parts = value?.split(',') ?: return Default
            if (parts.size != 4) return Default
            val layout = FolderLayout.entries.firstOrNull { it.name.equals(parts[0], true) } ?: return Default
            val field = SortField.entries.firstOrNull { it.name.equals(parts[1], true) } ?: return Default
            return FolderView(layout, SortOrder(field, ascending = parts[2] == "asc", foldersFirst = parts[3] == "first"))
        }
    }
}

/** The three views of the Markdown editor (MD-01). */
enum class NoteView {
    Source,
    Live,
    Reading,
    ;

    companion object {
        val Default = Live

        fun decode(value: String?): NoteView = entries.firstOrNull { it.name == value } ?: Default
    }
}
