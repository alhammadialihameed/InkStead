// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.history

import org.inkstead.app.core.NativeDocument
import org.inkstead.app.core.NativeLibrary
import org.inkstead.app.core.NativeNotebook
import org.inkstead.app.core.toApp
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.library.LibraryItem
import org.inkstead.core.InkDocument
import org.inkstead.core.InkLibrary
import org.inkstead.core.InkNotebook
import org.inkstead.core.DiffKind as FfiDiffKind
import org.inkstead.core.DiffSpan as FfiDiffSpan
import org.inkstead.core.PageVersion as FfiPageVersion

/**
 * Version history of notebook pages and of PDF annotations and ink on top of the M8 UniFFI
 * bindings. Only translates types. PageHistoryBridge finds this object by name; it is compiled
 * only when the bindings carry it (see app/build.gradle.kts).
 */
object NativePageHistory : PageHistoryFactory {
    /** Pixels per point of page previews. */
    private const val PREVIEW_SCALE = 2f

    override fun forNotebook(notebook: InkNotebookHandle): VersionSource? =
        (notebook as? NativeNotebook)?.let { Notebook(it.nb, null, null) }

    override fun forNotebook(
        library: InkLibraryHandle,
        path: String,
        notebook: InkNotebookHandle,
    ): VersionSource? = (notebook as? NativeNotebook)?.let {
        Notebook(it.nb, (library as? NativeLibrary)?.lib, path)
    }

    override fun forDocument(document: DocumentHandle): VersionSource? = (document as? NativeDocument)?.let { Document(it.doc) }

    override fun checkpointPages(notebook: InkNotebookHandle): Boolean = (notebook as? NativeNotebook)?.nb?.checkpointPages() ?: false

    private class Notebook(
        private val nb: InkNotebook,
        private val lib: InkLibrary?,
        private val path: String?,
    ) : VersionSource {
        override val kind = VersionSourceKind.NOTEBOOK

        override val canCopy: Boolean get() = lib != null && !path.isNullOrEmpty()

        override fun versions() = nb.pageVersions().map { it.toApp() }

        override fun content(version: NoteVersion, changes: Boolean): VersionContent {
            val page = version.part.pageId ?: return VersionContent.Text("")
            return VersionContent.Image(nb.pageVersionPng(page, version.id, PREVIEW_SCALE, changes))
        }

        override fun restore(version: NoteVersion) {
            version.part.pageId?.let { nb.restorePageVersion(it, version.id) }
        }

        override fun copy(version: NoteVersion): LibraryItem {
            val library = lib ?: throw UnsupportedOperationException("Notebook library is unavailable.")
            val notebookPath = path?.takeIf { it.isNotEmpty() }
                ?: throw UnsupportedOperationException("Notebook path is unavailable.")
            val pageId = version.part.pageId
                ?: throw IllegalArgumentException("Version has no page id.")
            return library.copyNotebookVersion(notebookPath, pageId, version.id).toApp()
        }

        override fun name(version: NoteVersion, name: String) {
            version.part.pageId?.let { nb.namePageVersion(it, version.id, name) }
        }
    }

    private class Document(private val doc: InkDocument) : VersionSource {
        override val kind = VersionSourceKind.DOCUMENT

        override fun versions() = doc.versions().map { it.toApp() }

        override fun content(version: NoteVersion, changes: Boolean): VersionContent {
            version.part.pageId?.let { return VersionContent.Image(doc.pageVersionPng(it, version.id, PREVIEW_SCALE, changes)) }
            return if (changes) {
                VersionContent.Changes(doc.annotationsVersionChanges(version.id).map { it.toApp() })
            } else {
                VersionContent.Text(doc.annotationsVersionText(version.id))
            }
        }

        override fun restore(version: NoteVersion) = doc.restoreVersion(version.part.pageId, version.id)

        override fun name(version: NoteVersion, name: String) = doc.nameVersion(version.part.pageId, version.id, name)
    }

    private fun FfiPageVersion.toApp(): NoteVersion {
        val id = pageId
        val part = if (id != null) VersionPart.Page(id, page?.toInt()) else VersionPart.Annotations
        return with(NativeHistory) { version.toApp() }.copy(part = part)
    }

    private fun FfiDiffSpan.toApp() = DiffSpan(
        when (kind) {
            FfiDiffKind.SAME -> DiffKind.SAME
            FfiDiffKind.ADDED -> DiffKind.ADDED
            FfiDiffKind.REMOVED -> DiffKind.REMOVED
        },
        text,
    )
}
