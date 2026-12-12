// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.exchange.ImportReport
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.ImportChoices
import org.inkstead.app.library.ImportOptionsSupport
import org.inkstead.app.library.NotebookImportIssue
import org.inkstead.app.library.NotebookImportReport
import org.inkstead.app.library.OneNoteNotebook
import org.inkstead.app.library.OneNoteProgress
import org.inkstead.app.library.OneNoteSection
import org.inkstead.app.library.OneNoteService
import org.inkstead.app.library.OneNoteSession
import org.inkstead.app.library.OneNoteSignIn
import org.inkstead.core.ImportOptions as FfiOptions
import org.inkstead.core.NotebookImport as FfiNotebookImport
import org.inkstead.core.OneNoteAccount as FfiAccount

/**
 * Adapts the core's import options, PDF exports, backups and OneNote through a Microsoft account
 * (ORG-19); ImportOptionsBridge loads it by name. Compiled only when the bindings carry
 * `importPdfExport`.
 */
object NativeImportOptions : ImportOptionsSupport {
    private fun lib(library: InkLibraryHandle) =
        (library as? NativeLibrary)?.lib ?: throw IllegalStateException("not a core library")

    override fun importNotebook(library: InkLibraryHandle, sourcePath: String, parent: String, choices: ImportChoices): NotebookImportReport =
        lib(library).importNotebookWith(sourcePath, parent, choices.ffi()).app()

    override fun pdfHasRecoverableInk(sourcePath: String) = org.inkstead.core.pdfHasRecoverableInk(sourcePath)

    override fun importPdfNotebook(library: InkLibraryHandle, sourcePath: String, parent: String): NotebookImportReport =
        lib(library).importPdfNotebook(sourcePath, parent).app()

    override fun importPdfExport(library: InkLibraryHandle, sourcePath: String, parent: String, choices: ImportChoices): NotebookImportReport =
        lib(library).importPdfExport(sourcePath, parent, choices.ffi()).app()

    override fun importAppExport(library: InkLibraryHandle, path: String, parent: String, choices: ImportChoices): ImportReport =
        lib(library).importAppExportWith(path, parent, choices.ffi()).app()

    override fun importBackup(library: InkLibraryHandle, path: String, parent: String, choices: ImportChoices): ImportReport =
        lib(library).importBackup(path, parent, choices.ffi()).app()

    override val oneNote: OneNoteService = object : OneNoteService {
        override fun signInStart(clientId: String, redirectUri: String): OneNoteSignIn {
            val r = org.inkstead.core.onenoteSignInStart(clientId, redirectUri)
            return OneNoteSignIn(r.url, r.state)
        }

        override fun signInFinish(redirectUrl: String): OneNoteSession = NativeOneNoteSession(org.inkstead.core.onenoteSignInFinish(redirectUrl))
    }
}

private class NativeOneNoteSession(private val account: FfiAccount) : OneNoteSession {
    override fun notebooks(): List<OneNoteNotebook> = account.notebooks().map { n ->
        OneNoteNotebook(n.id, n.name, n.sections.map { OneNoteSection(it.id, it.name, it.groups) })
    }

    override fun import(library: InkLibraryHandle, ids: List<String>, parent: String, choices: ImportChoices): ImportReport {
        val lib = (library as? NativeLibrary)?.lib ?: throw IllegalStateException("not a core library")
        return account.importInto(lib, ids, parent, choices.ffi()).app()
    }

    override fun progress(): OneNoteProgress {
        val p = account.progress()
        return OneNoteProgress(p.sectionsDone.toInt(), p.sections.toInt(), p.pagesDone.toInt(), p.pages.toInt(), p.title)
    }

    override fun cancel() = account.cancel()

    override fun signOut() = account.signOut()
}

private fun ImportChoices.ffi() = FfiOptions(keepFolders, keepInk, recordings)

private fun FfiNotebookImport.app() = NotebookImportReport(
    format = format,
    title = title,
    items = items.map { it.toApp() },
    pages = pages.toInt(),
    strokes = strokes.toInt(),
    images = images.toInt(),
    texts = texts.toInt(),
    issues = issues.map { i -> NotebookImportIssue(i.code, i.count.toInt(), i.pages.map { it.toInt() }) },
)
