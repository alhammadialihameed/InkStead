// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.annotation.StringRes
import org.inkstead.app.R
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.DocKind
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.ui.isImage

/**
 * The kinds the Lumen library filters by (board Library, the chips over the grid). A chip shows only for a kind the
 * listing has, and the row only when there are two kinds or more: one chip that filters nothing is noise.
 */
enum class LumenKind(@StringRes val label: Int) {
    Notebook(R.string.lumen_lib_kind_notebooks),
    Note(R.string.lumen_lib_kind_notes),
    Pdf(R.string.lumen_lib_kind_pdfs),
    Book(R.string.lumen_lib_kind_books),
    Recordings(R.string.info_recordings),
    Image(R.string.lumen_lib_kind_images),
    Folder(R.string.lumen_lib_kind_folders),
    File(R.string.lumen_lib_kind_files),
    ;

    companion object {
        fun of(item: LibraryItem): LumenKind = when (item.kind) {
            ItemKind.Folder -> Folder
            ItemKind.Notebook -> Notebook
            ItemKind.Note -> Note
            ItemKind.File -> when {
                DocFiles.kindOf(item.path) == DocKind.Pdf -> Pdf
                DocFiles.kindOf(item.path) == DocKind.Epub -> Book
                isImage(item.path) -> Image
                else -> File
            }
        }

        private fun LibraryItem.hasRecording(recorded: Set<String>) =
            kind == ItemKind.Notebook && !titleHidden && path in recorded

        /** The kinds of [items] in the chips' order; empty when there is only one kind, so no row shows. */
        fun present(items: List<LibraryItem>, recorded: Set<String> = emptySet()): List<LumenKind> {
            val found = items.mapTo(HashSet()) { of(it) }
            if (items.any { it.hasRecording(recorded) }) found += Recordings
            return if (found.size < 2) emptyList() else entries.filter { it in found }
        }

        /** [items] of [kind]; all of them for null (the All chip), or when the kind is gone from the listing. */
        fun filter(items: List<LibraryItem>, kind: LumenKind?, recorded: Set<String> = emptySet()): List<LibraryItem> {
            if (kind == null) return items
            val shown = items.filter { if (kind == Recordings) it.hasRecording(recorded) else of(it) == kind }
            return shown.ifEmpty { items }
        }
    }
}
