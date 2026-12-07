// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.history

import org.inkstead.app.core.CoreBridge
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.library.LibraryItem

// What one version history dialog shows (ORG-12): a note, the pages of a notebook, or the
// annotations and ink of a PDF. Notebooks and documents only have it with the core
// (NativePageHistory in `src/nativepagehistory/kotlin`, see app/build.gradle.kts).

/** What the preview of a version shows. */
sealed interface VersionContent {
    data class Text(val text: String) : VersionContent

    data class Changes(val spans: List<DiffSpan>) : VersionContent

    /** A page, PNG. */
    class Image(val png: ByteArray) : VersionContent
}

enum class VersionSourceKind { NOTE, NOTEBOOK, DOCUMENT }

/** The versions, previews and actions of one dialog. Every call may block; run them off the main thread. */
interface VersionSource {
    val kind: VersionSourceKind

    /** True when "Make a copy" can create a new item from a saved version. */
    val canCopy: Boolean get() = false

    /** Newest first. */
    fun versions(): List<NoteVersion>

    fun content(version: NoteVersion, changes: Boolean): VersionContent

    fun restore(version: NoteVersion)

    /** Creates a new item from [version] without changing the original item or its history. */
    fun copy(version: NoteVersion): LibraryItem =
        throw UnsupportedOperationException("Copying versions is not supported.")

    fun name(version: NoteVersion, name: String)
}

/** The versions of a note. */
class NoteVersionSource(private val history: HistoryApi, private val path: String) : VersionSource {
    override val kind = VersionSourceKind.NOTE

    override val canCopy = true

    override fun versions() = history.noteVersions(path)

    override fun content(version: NoteVersion, changes: Boolean): VersionContent =
        if (changes) VersionContent.Changes(history.versionChanges(path, version.id)) else VersionContent.Text(history.versionText(path, version.id))

    override fun restore(version: NoteVersion) = history.restoreVersion(path, version.id)

    override fun copy(version: NoteVersion): LibraryItem = history.copyVersion(path, version.id)

    override fun name(version: NoteVersion, name: String) = history.nameVersion(path, version.id, name)
}

/** Makes the version sources of notebooks and documents. */
interface PageHistoryFactory {
    fun forNotebook(notebook: InkNotebookHandle): VersionSource?

    fun forNotebook(library: InkLibraryHandle, path: String, notebook: InkNotebookHandle): VersionSource? =
        forNotebook(notebook)

    fun forDocument(document: DocumentHandle): VersionSource?

    /** Saves a version of every page changed since its newest one. */
    fun checkpointPages(notebook: InkNotebookHandle): Boolean
}

/** Finds NativePageHistory when the bindings carry it; without it notebooks and documents have no history. */
object PageHistoryBridge {
    internal const val NATIVE_CLASS = "org.inkstead.app.history.NativePageHistory"

    private val factory: PageHistoryFactory? by lazy { load() }

    private val worker = java.util.concurrent.Executors.newSingleThreadExecutor { r -> Thread(r, "page-history").apply { isDaemon = true } }

    fun forNotebook(
        notebook: InkNotebookHandle,
        library: InkLibraryHandle? = null,
        path: String? = null,
    ): VersionSource? = if (library != null && !path.isNullOrEmpty()) {
        factory?.forNotebook(library, path, notebook)
    } else {
        factory?.forNotebook(notebook)
    }

    fun forDocument(document: DocumentHandle): VersionSource? = factory?.forDocument(document)

    /** Saves the last versions of a notebook that was closed, off the main thread. */
    fun checkpointLater(notebook: InkNotebookHandle) {
        val f = factory ?: return
        worker.execute { runCatching { f.checkpointPages(notebook) } }
    }

    internal fun load(className: String = NATIVE_CLASS, coreIsNative: Boolean = CoreBridge.core.isNative): PageHistoryFactory? {
        if (!coreIsNative) return null
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as PageHistoryFactory
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: ClassCastException) {
            null
        }
    }
}
