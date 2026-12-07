// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.exchange.ArchivePasswordRequiredException
import org.inkstead.app.exchange.ArchiveWrongPasswordException
import org.inkstead.app.exchange.ExchangeSupport
import org.inkstead.app.exchange.ExportFormat
import org.inkstead.app.exchange.ImportIssue
import org.inkstead.app.exchange.ImportIssueKind
import org.inkstead.app.exchange.ImportReport
import org.inkstead.app.exchange.ImportSource
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.core.ExportFormat as FfiFormat
import org.inkstead.core.ImportIssueKind as FfiIssueKind
import org.inkstead.core.ImportReport as FfiReport
import org.inkstead.core.ImportSource as FfiSource
import org.inkstead.core.InksteadException

/** Adapts export and import of the core (M8) to [ExchangeSupport]. */
object NativeExchange : ExchangeSupport {
    private fun lib(library: InkLibraryHandle) =
        (library as? NativeLibrary)?.lib ?: throw IllegalStateException("not a core library")

    override fun export(library: InkLibraryHandle, path: String, format: ExportFormat, destDir: String, dpi: Int, withHistory: Boolean): List<String> =
        lib(library).exportItem(path, format.ffi(), destDir, dpi.coerceAtLeast(0).toUInt(), withHistory)

    override fun exportEncryptedLibrary(
        library: InkLibraryHandle,
        destDir: String,
        withHistory: Boolean,
        password: String,
    ): String = try {
        lib(library).exportEncryptedLibrary(destDir, withHistory, password)
    } catch (e: InksteadException.Locked) {
        throw ArchivePasswordRequiredException(e.detail, e)
    }

    override fun importArchive(library: InkLibraryHandle, zipPath: String, parent: String): ImportReport = try {
        lib(library).importArchive(zipPath, parent).app()
    } catch (e: InksteadException.Locked) {
        throw ArchivePasswordRequiredException(e.detail, e)
    }

    override fun importEncryptedArchive(
        library: InkLibraryHandle,
        zipPath: String,
        parent: String,
        password: String,
    ): ImportReport = try {
        lib(library).importEncryptedArchive(zipPath, parent, password).app()
    } catch (e: InksteadException.Locked) {
        throw ArchivePasswordRequiredException(e.detail, e)
    } catch (e: InksteadException.WrongPassword) {
        throw ArchiveWrongPasswordException(e.detail, e)
    }

    override fun importFolder(library: InkLibraryHandle, sourcePath: String, parent: String): ImportReport =
        lib(library).importFolder(sourcePath, parent).app()

    override fun importAppExport(library: InkLibraryHandle, path: String, parent: String): ImportReport =
        lib(library).importAppExport(path, parent).app()
}

private fun ExportFormat.ffi(): FfiFormat = when (this) {
    ExportFormat.Pdf -> FfiFormat.PDF
    ExportFormat.Png -> FfiFormat.PNG
    ExportFormat.Markdown -> FfiFormat.MARKDOWN
    ExportFormat.Zip -> FfiFormat.ZIP
}

internal fun FfiReport.app() = ImportReport(
    source = when (source) {
        FfiSource.INKSTEAD -> ImportSource.Inkstead
        FfiSource.OBSIDIAN -> ImportSource.Obsidian
        FfiSource.FOLDER -> ImportSource.Folder
        FfiSource.EVERNOTE -> ImportSource.Evernote
        FfiSource.ONE_NOTE -> ImportSource.OneNote
    },
    folder = folder,
    notes = notes.toInt(),
    notebooks = notebooks.toInt(),
    files = files.toInt(),
    folders = folders.toInt(),
    relinked = relinked.toInt(),
    issues = issues.map { issue ->
        ImportIssue(
            kind = when (issue.kind) {
                FfiIssueKind.UNSAFE_PATH -> ImportIssueKind.UnsafePath
                FfiIssueKind.ENCRYPTED -> ImportIssueKind.Encrypted
                FfiIssueKind.UNREADABLE -> ImportIssueKind.Unreadable
                FfiIssueKind.APP_SETTINGS -> ImportIssueKind.AppSettings
                FfiIssueKind.TRASH -> ImportIssueKind.Trash
                FfiIssueKind.UNRESOLVED_LINK -> ImportIssueKind.UnresolvedLink
                FfiIssueKind.ENCRYPTED_TEXT -> ImportIssueKind.EncryptedText
                FfiIssueKind.MISSING_ATTACHMENT -> ImportIssueKind.MissingAttachment
                FfiIssueKind.UNSUPPORTED -> ImportIssueKind.Unsupported
                FfiIssueKind.APP_LINK -> ImportIssueKind.AppLink
            },
            path = issue.path,
            detail = issue.detail,
        )
    },
    issueCount = issueCount.toInt(),
    unresolvedLinks = unresolvedLinks.toInt(),
    plugins = plugins,
)
