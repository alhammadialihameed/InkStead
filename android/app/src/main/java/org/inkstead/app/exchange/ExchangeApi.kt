// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.exchange

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.ItemKind

/** What an item can be exported as (M8, SYN-21). */
enum class ExportFormat {
    Pdf, Png, Markdown, Zip;

    companion object {
        /** In menu order; the same rule as the core's `export_formats`. */
        fun formats(kind: ItemKind): List<ExportFormat> = when (kind) {
            ItemKind.Notebook -> listOf(Pdf, Png, Markdown)
            ItemKind.Note -> listOf(Pdf, Markdown)
            ItemKind.Folder -> listOf(Zip)
            else -> emptyList()
        }
    }
}

enum class ImportSource { Inkstead, Obsidian, Folder, Evernote, OneNote }

enum class ImportIssueKind {
    UnsafePath, Encrypted, Unreadable, AppSettings, Trash, UnresolvedLink,

    // From other note apps (ORG-19).
    EncryptedText, MissingAttachment, Unsupported, AppLink,
}

data class ImportIssue(
    val kind: ImportIssueKind,
    /** The entry in the source, or for a link the note it is in. */
    val path: String,
    /** For a link: its target as written. */
    val detail: String,
)

/** What an import brought in and what it left out (ORG-15 step 7). */
data class ImportReport(
    val source: ImportSource,
    /** Item path of the new folder. */
    val folder: String,
    val notes: Int,
    val notebooks: Int,
    val files: Int,
    val folders: Int,
    val relinked: Int,
    /** At most 200; [issueCount] counts them all. */
    val issues: List<ImportIssue>,
    val issueCount: Int,
    val unresolvedLinks: Int,
    val plugins: List<String>,
)

/** Export and import of the core, for the library NativeCore opened. Calls block: never on the main thread. */
interface ExchangeSupport {
    /** Writes into [destDir] and returns the files; [path] "" is the whole library. */
    fun export(library: InkLibraryHandle, path: String, format: ExportFormat, destDir: String, dpi: Int, withHistory: Boolean): List<String>

    /** Writes a password-encrypted `.zip.age` archive of the whole library into [destDir]. */
    fun exportEncryptedLibrary(
        library: InkLibraryHandle,
        destDir: String,
        withHistory: Boolean,
        password: String,
    ): String

    fun importArchive(library: InkLibraryHandle, zipPath: String, parent: String): ImportReport

    /** Imports a password-encrypted `.zip.age` archive into [parent]. */
    fun importEncryptedArchive(
        library: InkLibraryHandle,
        zipPath: String,
        parent: String,
        password: String,
    ): ImportReport

    fun importFolder(library: InkLibraryHandle, sourcePath: String, parent: String): ImportReport

    /** An Evernote `.enex` or a OneNote `.mht` as a new folder of notes (ORG-19). */
    fun importAppExport(library: InkLibraryHandle, path: String, parent: String): ImportReport
}

/** Thrown when exporting or importing an encrypted `.zip.age` archive without a password. */
class ArchivePasswordRequiredException(message: String = "an archive password is required", cause: Throwable? = null) :
    RuntimeException(message, cause)

/** Thrown when decrypting a `.zip.age` archive with the wrong password. */
class ArchiveWrongPasswordException(message: String = "wrong password", cause: Throwable? = null) :
    RuntimeException(message, cause)

/** Validation result for choosing a password for an encrypted `.zip.age` library export. */
enum class EncryptedExportPasswordError { EMPTY, MISMATCH }

/** Pure rules for encrypted `.zip.age` export and import validation. */
object EncryptedArchiveRules {
    fun validateExportPassword(password: String, confirm: String): EncryptedExportPasswordError? = when {
        password.isEmpty() -> EncryptedExportPasswordError.EMPTY
        password != confirm -> EncryptedExportPasswordError.MISMATCH
        else -> null
    }

    fun isEncryptedArchiveName(name: String): Boolean {
        val lower = name.lowercase()
        return lower.endsWith(".zip.age") || lower.endsWith(".age")
    }

    fun isPasswordRequiredError(error: Throwable): Boolean =
        error is ArchivePasswordRequiredException ||
            error.cause is ArchivePasswordRequiredException ||
            error.message?.contains("archive password is required", ignoreCase = true) == true

    fun isWrongPasswordError(error: Throwable): Boolean =
        error is ArchiveWrongPasswordException ||
            error.cause is ArchiveWrongPasswordException ||
            error.message?.contains("wrong password", ignoreCase = true) == true
}

/**
 * In-memory stub [ExchangeSupport] for builds and unit tests without the Rust core.
 * Stores exported `.zip.age` payloads in [destDir] so encrypted export/import can be exercised on JVM.
 */
class StubExchange : ExchangeSupport {
    private val archivePasswords = mutableMapOf<String, String>()

    override fun export(
        library: InkLibraryHandle,
        path: String,
        format: ExportFormat,
        destDir: String,
        dpi: Int,
        withHistory: Boolean,
    ): List<String> {
        val dir = java.io.File(destDir).apply { mkdirs() }
        val ext = when (format) {
            ExportFormat.Pdf -> "pdf"
            ExportFormat.Png -> "png"
            ExportFormat.Markdown -> "md"
            ExportFormat.Zip -> "zip"
        }
        val out = java.io.File(dir, "Library.$ext").apply { writeText("stub-export") }
        return listOf(out.absolutePath)
    }

    override fun exportEncryptedLibrary(
        library: InkLibraryHandle,
        destDir: String,
        withHistory: Boolean,
        password: String,
    ): String {
        if (password.isEmpty()) throw ArchivePasswordRequiredException()
        val dir = java.io.File(destDir).apply { mkdirs() }
        val out = java.io.File(dir, "Library.zip.age")
        out.writeText("age-stub:${password.hashCode()}")
        archivePasswords[out.absolutePath] = password
        return out.absolutePath
    }

    override fun importArchive(library: InkLibraryHandle, zipPath: String, parent: String): ImportReport {
        if (EncryptedArchiveRules.isEncryptedArchiveName(zipPath)) {
            throw ArchivePasswordRequiredException()
        }
        val name = java.io.File(zipPath).nameWithoutExtension.ifEmpty { "Import" }
        val folder = if (parent.isEmpty()) name else "$parent/$name"
        return ImportReport(
            source = ImportSource.Inkstead,
            folder = folder,
            notes = 1,
            notebooks = 0,
            files = 0,
            folders = 1,
            relinked = 0,
            issues = emptyList(),
            issueCount = 0,
            unresolvedLinks = 0,
            plugins = emptyList(),
        )
    }

    override fun importEncryptedArchive(
        library: InkLibraryHandle,
        zipPath: String,
        parent: String,
        password: String,
    ): ImportReport {
        if (password.isEmpty()) throw ArchivePasswordRequiredException()
        val expected = archivePasswords[zipPath]
        if (expected != null && expected != password) {
            throw ArchiveWrongPasswordException()
        }
        val base = java.io.File(zipPath).name.removeSuffix(".zip.age").removeSuffix(".age").ifEmpty { "Import" }
        val folder = if (parent.isEmpty()) base else "$parent/$base"
        return ImportReport(
            source = ImportSource.Inkstead,
            folder = folder,
            notes = 1,
            notebooks = 0,
            files = 0,
            folders = 1,
            relinked = 0,
            issues = emptyList(),
            issueCount = 0,
            unresolvedLinks = 0,
            plugins = emptyList(),
        )
    }

    override fun importFolder(library: InkLibraryHandle, sourcePath: String, parent: String): ImportReport {
        val name = java.io.File(sourcePath).name.ifEmpty { "Vault" }
        val folder = if (parent.isEmpty()) name else "$parent/$name"
        return ImportReport(ImportSource.Folder, folder, 0, 0, 0, 1, 0, emptyList(), 0, 0, emptyList())
    }

    override fun importAppExport(library: InkLibraryHandle, path: String, parent: String): ImportReport {
        val name = java.io.File(path).nameWithoutExtension.ifEmpty { "Import" }
        val folder = if (parent.isEmpty()) name else "$parent/$name"
        return ImportReport(ImportSource.Evernote, folder, 1, 0, 0, 1, 0, emptyList(), 0, 0, emptyList())
    }
}

/**
 * Picks the adapter in src/nativeexchange when it was compiled, like AiBridge does. Without
 * it the Export menu and the vault and .zip imports stay hidden.
 */
object ExchangeBridge {
    internal const val NATIVE_CLASS = "org.inkstead.app.core.NativeExchange"

    val support: ExchangeSupport? by lazy { load(NATIVE_CLASS) }

    internal fun load(className: String): ExchangeSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as ExchangeSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}

/** One group of issues in the report, in the order the report shows them. */
data class ImportFinding(val id: String, val count: Int, val entries: List<String>) {
    companion object {
        fun list(report: ImportReport): List<ImportFinding> {
            fun of(kind: ImportIssueKind) = report.issues.filter { it.kind == kind }
            val out = mutableListOf<ImportFinding>()
            if (report.unresolvedLinks > 0) {
                out += ImportFinding("links", report.unresolvedLinks, of(ImportIssueKind.UnresolvedLink).map { "${it.path}: ${it.detail}" })
            }
            of(ImportIssueKind.UnsafePath).takeIf { it.isNotEmpty() }?.let { out += ImportFinding("unsafe", it.size, it.map(ImportIssue::path)) }
            of(ImportIssueKind.Encrypted).takeIf { it.isNotEmpty() }?.let { out += ImportFinding("encrypted", it.size, it.map(ImportIssue::path)) }
            of(ImportIssueKind.Unreadable).takeIf { it.isNotEmpty() }?.let { out += ImportFinding("unreadable", it.size, it.map(ImportIssue::path)) }
            of(ImportIssueKind.EncryptedText).takeIf { it.isNotEmpty() }?.let { out += ImportFinding("encryptedText", it.size, it.map(ImportIssue::path)) }
            of(ImportIssueKind.MissingAttachment).takeIf { it.isNotEmpty() }?.let { out += ImportFinding("missing", it.size, it.map(ImportIssue::path)) }
            of(ImportIssueKind.Unsupported).takeIf { it.isNotEmpty() }?.let { out += ImportFinding("unsupported", it.size, it.map { i -> "${i.path}: ${i.detail}" }) }
            of(ImportIssueKind.AppLink).takeIf { it.isNotEmpty() }?.let { out += ImportFinding("appLinks", it.size, it.map { i -> "${i.path}: ${i.detail}" }) }
            of(ImportIssueKind.AppSettings).takeIf { it.isNotEmpty() }?.let { out += ImportFinding("settings", it.size, it.map(ImportIssue::path)) }
            of(ImportIssueKind.Trash).takeIf { it.isNotEmpty() }?.let { out += ImportFinding("trash", it.size, emptyList()) }
            if (report.plugins.isNotEmpty()) out += ImportFinding("plugins", report.plugins.size, report.plugins)
            return out
        }
    }
}
