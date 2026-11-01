// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import android.content.res.Resources
import org.inkstead.app.R
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.LibraryItem

/** Why the core could not convert an Office file (DOC-11). */
enum class OfficeFailure {
    PasswordProtected,
    NotSupported,
    Damaged,
    NoText,
}

/** What came of importing one Office file: the PDF, or why there is none. The original is kept either way. */
sealed interface OfficeOutcome {
    val name: String

    data class Converted(override val name: String, val pdf: LibraryItem) : OfficeOutcome

    data class Failed(override val name: String, val reason: OfficeFailure) : OfficeOutcome
}

/**
 * Office files on Android (DOC-11): the core reads the text of Word, Excel and PowerPoint files
 * (also the 97-2003 formats) and writes a text PDF, which opens in the PDF reader and can be
 * searched. The layout of the original is not kept, so the original goes into the library next
 * to the PDF, as on the iPad.
 */
object OfficeImport {
    /** Picks the matching failure from the core's `office:` messages. */
    fun failureOf(message: String?): OfficeFailure {
        val text = message.orEmpty().lowercase()
        return when {
            "password protected" in text -> OfficeFailure.PasswordProtected
            "cannot be converted" in text -> OfficeFailure.NotSupported
            "no text" in text -> OfficeFailure.NoText
            else -> OfficeFailure.Damaged
        }
    }

    /**
     * Converts the file at [sourcePath] (named [name]) into [parent], then copies the original
     * next to it. Returns the PDF and the original, or only the original when converting failed.
     */
    fun import(
        documents: DocumentSupport,
        library: InkLibraryHandle,
        sourcePath: String,
        name: String,
        parent: String,
    ): Pair<OfficeOutcome, LibraryItem> {
        val outcome = try {
            OfficeOutcome.Converted(name, documents.importOffice(library, sourcePath, parent))
        } catch (e: Exception) {
            OfficeOutcome.Failed(name, failureOf(e.message))
        }
        val original = library.importFile(sourcePath, parent)
        return outcome to original
    }

    /**
     * The parts of the message after an import, as string ids with the file name each takes:
     * one line per file that was not converted, then a note that the original was kept; only
     * the "converted" line when all were. Empty without Office files.
     */
    internal fun messageParts(outcomes: List<OfficeOutcome>): List<Pair<Int, String?>> {
        if (outcomes.isEmpty()) return emptyList()
        val failed = outcomes.filterIsInstance<OfficeOutcome.Failed>()
        if (failed.isEmpty()) return listOf(R.string.office_converted to null)
        return failed.map { f ->
            val id = when (f.reason) {
                OfficeFailure.PasswordProtected -> R.string.office_failed_password
                OfficeFailure.NotSupported -> R.string.office_failed_unsupported
                OfficeFailure.Damaged -> R.string.office_failed_damaged
                OfficeFailure.NoText -> R.string.office_failed_empty
            }
            id to f.name
        } + (R.string.office_original_kept to null)
    }

    /** The message after an import with Office files; null when there were none. */
    fun summary(res: Resources, outcomes: List<OfficeOutcome>): String? =
        messageParts(outcomes).takeIf { it.isNotEmpty() }?.joinToString("\n\n") { (id, name) ->
            if (name == null) res.getString(id) else res.getString(id, name)
        }
}
