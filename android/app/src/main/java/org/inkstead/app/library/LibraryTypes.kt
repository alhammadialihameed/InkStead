// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/*
 * The app's own copy of the library, Markdown and search types in the core API (inkstead-ffi,
 * M2). The UI only uses these, so that it compiles and runs with or without the generated
 * bindings; NativeCore maps them one to one. Offsets into text are UTF-16 code units, which is
 * what a Kotlin String counts.
 *
 * Items are addressed by their path relative to the library root, with "/" separators and NFC
 * normalized. The root is "". Paths are only kept in app-local settings (view and sort per
 * folder); the core maps them to the stable ids that sync uses.
 *
 * This package has no Android imports, so its logic is tested on the JVM.
 */

enum class ItemKind { Folder, Notebook, Note, File }

data class LibraryItem(
    val path: String,
    /** File stem for notes, the title for notebooks, the file name for files and folders. */
    val name: String,
    val kind: ItemKind,
    /** The folder that holds the item; "" for the root. */
    val parent: String,
    val modifiedMs: Long,
    val createdMs: Long,
    val size: Long,
    /** Folders only. */
    val childCount: Int = 0,
    /** Notebooks only, for opening them in the notebook editor. */
    val notebookId: String? = null,
    /** M8: an encrypted note (`X.md.age`, [name] without the ending) or folder (SYN-23). */
    val encrypted: Boolean = false,
    /** M9: a folder's color, a palette name from the core (`red` … `gray`); null for none. */
    val color: String? = null,
    /** M9: a folder's symbol (`star` … `pencil`); null for none. */
    val symbol: String? = null,
    /** M9: a notebook's cover: `page`, `builtin:<id>` or `image:assets/…`; null for the default. */
    val cover: String? = null,
    /** M9: pinned to the top of its folder and to the home screen. */
    val pinned: Boolean = false,
    /**
     * M9: a locked notebook that may not open now, while titles of locked notebooks are hidden
     * (the core decides, PAG-25): show "Locked notebook" instead of [name].
     */
    val titleHidden: Boolean = false,
)

enum class SortField { Name, Modified, Created, Size, Kind }

data class SortOrder(val field: SortField, val ascending: Boolean, val foldersFirst: Boolean) {
    companion object {
        /** New folders: name ascending, folders first (ORG-04). */
        val Default = SortOrder(SortField.Name, ascending = true, foldersFirst = true)
    }
}

data class TrashEntry(
    val id: String,
    val name: String,
    val kind: ItemKind,
    val originalParent: String,
    val trashedMs: Long,
    val daysLeft: Int,
    val locked: Boolean = false,
)

enum class MdSpanKind {
    Heading, Bold, Italic, Strike, Highlight, InlineCode, CodeBlock, Quote, ListMarker,
    TaskOpen, TaskDone, Link, Wikilink, Embed, Tag, Url, FrontMatter, Rule, Table, Math, Comment,

    /** M6: callout header, `$$` block, Mermaid and code fence info, fenced div, column and slide breaks. */
    Callout, MathBlock, Mermaid, CodeLang, Div, ColumnBreak, SlideBreak, SpeakerNote, TaskField,

    /** Markers that fade in live preview: `#`, `**`, `[[`, `]]`, backticks, `>` and so on. */
    Syntax,
}

/** A styled range of Markdown source. [level] is the heading level or list depth, else 0. */
data class MdSpan(val start: Int, val end: Int, val kind: MdSpanKind, val level: Int = 0)

/** One front matter property. Lists come as a JSON array string. */
data class NoteProperty(val key: String, val value: String)

data class IndexStatus(val indexed: Int, val total: Int, val ready: Boolean) {
    /** 0 to 100, for "Indexing 64%". */
    val percent: Int get() = if (total <= 0) 100 else (indexed * 100L / total).toInt().coerceIn(0, 100)
}

/** [snippet] wraps each match in U+0002 ... U+0003; see [Snippets]. */
data class SearchHit(
    val path: String,
    val title: String,
    val kind: ItemKind,
    val snippet: String,
    val line: Int,
)

data class LinkRef(val sourcePath: String, val sourceTitle: String, val line: Int, val context: String)

/** [tag] is "a/b", without the "#". */
data class TagCount(val tag: String, val count: Int)

/** Outcome of renaming or merging a tag across accessible Markdown notes. */
data class TagOperationReport(
    val changedNotes: Int,
    /** Every locked note is counted because its tags cannot be checked. */
    val skippedLockedNotes: Int = 0,
)

/** A saved search (smart folder) stored in the library. */
data class SavedSearch(
    /** Empty when creating a new saved search; keep the assigned id to update it. */
    val id: String,
    val name: String,
    val query: String,
    val folder: String? = null,
    val tag: String? = null,
    val kind: String? = null,
)

/** Pure helpers for tag rename and merge UI validation. */
object TagActions {
    fun clean(raw: String): String =
        LibraryPaths.nfc(raw.trim().removePrefix("#").trim('/'))

    fun isValid(raw: String): Boolean {
        val cleaned = clean(raw)
        if (cleaned.isEmpty() || cleaned.any { it.isWhitespace() || it == '#' }) return false
        return cleaned.split('/').all { it.isNotEmpty() }
    }

    /** Tags that [sourceTag] can be merged into (excludes itself and its descendants). */
    fun mergeTargets(sourceTag: String, tags: List<TagCount>): List<TagCount> {
        val sourceKey = clean(sourceTag).lowercase()
        if (sourceKey.isEmpty()) return emptyList()
        return tags
            .filter { info ->
                val key = clean(info.tag).lowercase()
                key.isNotEmpty() && key != sourceKey && !key.startsWith("$sourceKey/")
            }
            .sortedWith { a, b -> NaturalOrder.compare(a.tag, b.tag) }
    }
}

/**
 * One open Markdown note. Every edit is one undo step; the history lives as long as the handle.
 * [save] writes the file atomically and updates the search index.
 */
interface NoteHandle {
    fun retiredByLock(): Boolean = false
    fun path(): String
    fun title(): String
    fun text(): String

    /** Replaces [len] UTF-16 units at [start] with [text], as a text view edit would. */
    fun replace(start: Int, len: Int, text: String)

    /** Replaces the whole text; the core turns it into minimal edits. */
    fun setText(text: String)

    /**
     * "Update the note" (DOC-16): the whole text, each changed part edited on its own, so text in between (and
     * highlights there) is not touched. One undo step; the core keeps the text from before as a version.
     */
    fun setTextInParts(text: String) = setText(text)
    fun undo(): Boolean
    fun redo(): Boolean
    fun canUndo(): Boolean
    fun canRedo(): Boolean

    /** Edits other devices made since the last call, to apply in order. Empty when none. */
    fun takeRemoteEdits(): List<RemoteTextEdit>
    fun save()
}
