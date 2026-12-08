// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import android.content.res.Resources
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import java.io.File
import java.util.zip.ZipFile
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkChoice
import org.inkstead.inkdesign.InkChoiceCards

/** How an Office document should be imported (Flow 4: PDF to read and write on, or Markdown note). */
enum class OfficeImportFormat {
    Pdf,
    Markdown,
}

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

    data class ConvertedAsNote(override val name: String, val note: LibraryItem) : OfficeOutcome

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
        format: OfficeImportFormat = OfficeImportFormat.Pdf,
    ): Pair<OfficeOutcome, LibraryItem> {
        if (format == OfficeImportFormat.Markdown) {
            return importAsMarkdown(documents, library, sourcePath, name, parent)
        }
        val outcome = try {
            OfficeOutcome.Converted(name, documents.importOffice(library, sourcePath, parent))
        } catch (e: Exception) {
            OfficeOutcome.Failed(name, failureOf(e.message))
        }
        val original = library.importFile(sourcePath, parent)
        return outcome to original
    }

    /**
     * Imports an Office file (`.docx`, `.pptx`, `.odt`, `.rtf`, etc.) as a Markdown note in
     * [parent], extracting readable paragraphs directly from XML/RTF or via PDF text fallback.
     */
    fun importAsMarkdown(
        documents: DocumentSupport?,
        library: InkLibraryHandle,
        sourcePath: String,
        name: String,
        parent: String,
    ): Pair<OfficeOutcome, LibraryItem> {
        val source = File(sourcePath)
        val extracted = extractMarkdown(source)
        val markdown = if (!extracted.isNullOrBlank()) {
            extracted
        } else if (documents != null && documents.isNative) {
            runCatching {
                val pdf = documents.importOffice(library, sourcePath, parent)
                val doc = documents.openDocument(library, pdf.path)
                val text = buildString {
                    for (p in 0 until doc.pageCount()) {
                        val runs = doc.pageText(p).joinToString(" ") { it.text }.trim()
                        if (runs.isNotEmpty()) appendLine(runs).appendLine()
                    }
                }.trim()
                doc.close()
                text
            }.getOrNull()
        } else {
            null
        }
        val original = library.importFile(sourcePath, parent)
        if (markdown.isNullOrBlank()) {
            return OfficeOutcome.Failed(name, OfficeFailure.NoText) to original
        }
        val title = LibraryPaths.stem(name).ifBlank { "Imported document" }
        val noteItem = library.createNote(parent, title)
        val note = library.openNote(noteItem.path)
        note.setText("# $title\n\n$markdown\n")
        note.save()
        return OfficeOutcome.ConvertedAsNote(name, noteItem) to original
    }

    /** Extracts clean plain/Markdown text from `.docx`, `.pptx`, `.odt`, or `.rtf`. Pure JVM helper. */
    fun extractMarkdown(file: File): String? {
        if (!file.isFile) return null
        val ext = file.extension.lowercase()
        return when (ext) {
            "docx" -> extractZipXmlParagraphs(file, listOf("word/document.xml"), "w:p", "w:t")
            "pptx" -> extractPptxSlides(file)
            "odt" -> extractZipXmlParagraphs(file, listOf("content.xml"), "text:p", null)
            "rtf" -> extractRtfText(file)
            else -> null
        }?.trim()?.takeIf { it.isNotEmpty() }
    }

    private fun extractZipXmlParagraphs(file: File, entryNames: List<String>, paraTag: String, textTag: String?): String? = runCatching {
        ZipFile(file).use { zip ->
            val out = StringBuilder()
            for (entryName in entryNames) {
                val entry = zip.getEntry(entryName) ?: continue
                val xml = zip.getInputStream(entry).bufferedReader(Charsets.UTF_8).readText()
                val paraRegex = Regex("""<$paraTag\b[^>]*>(.*?)</$paraTag>""", setOf(RegexOption.DOT_MATCHES_ALL))
                val textRegex = textTag?.let { Regex("""<$it\b[^>]*>(.*?)</$it>""", setOf(RegexOption.DOT_MATCHES_ALL)) }
                for (m in paraRegex.findAll(xml)) {
                    val inner = m.groupValues[1]
                    val line = if (textRegex != null) {
                        textRegex.findAll(inner).joinToString("") { unescapeXml(it.groupValues[1]) }
                    } else {
                        unescapeXml(inner.replace(Regex("""<[^>]+>"""), ""))
                    }.trim()
                    if (line.isNotEmpty()) out.appendLine(line).appendLine()
                }
            }
            out.toString().trim()
        }
    }.getOrNull()

    private fun extractPptxSlides(file: File): String? = runCatching {
        ZipFile(file).use { zip ->
            val slides = zip.entries().asSequence()
                .filter { !it.isDirectory && it.name.startsWith("ppt/slides/slide") && it.name.endsWith(".xml") }
                .sortedBy { it.name.removePrefix("ppt/slides/slide").removeSuffix(".xml").toIntOrNull() ?: Int.MAX_VALUE }
                .toList()
            val out = StringBuilder()
            val textRegex = Regex("""<a:t\b[^>]*>(.*?)</a:t>""", setOf(RegexOption.DOT_MATCHES_ALL))
            slides.forEachIndexed { idx, entry ->
                val xml = zip.getInputStream(entry).bufferedReader(Charsets.UTF_8).readText()
                val texts = textRegex.findAll(xml).map { unescapeXml(it.groupValues[1]).trim() }.filter { it.isNotEmpty() }.toList()
                if (texts.isNotEmpty()) {
                    out.appendLine("## Slide ${idx + 1}")
                    texts.forEach { out.appendLine(it) }
                    out.appendLine()
                }
            }
            out.toString().trim()
        }
    }.getOrNull()

    private fun extractRtfText(file: File): String? = runCatching {
        val raw = file.readText(Charsets.ISO_8859_1)
        val noGroups = raw
            .replace(Regex("""\\par\b"""), "\n\n")
            .replace(Regex("""\\line\b"""), "\n")
            .replace(Regex("""\\'[0-9a-fA-F]{2}"""), " ")
            .replace(Regex("""\\[a-zA-Z]+-?\d* ?"""), "")
            .replace("{", "")
            .replace("}", "")
        noGroups.lines().map { it.trim() }.filter { it.isNotEmpty() }.joinToString("\n\n")
    }.getOrNull()

    private fun unescapeXml(text: String): String = text
        .replace("&amp;", "&")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&quot;", "\"")
        .replace("&apos;", "'")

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

/**
 * Dialog asking whether to import an Office document as "A PDF to read and write on" or
 * "A Markdown note" (Flow 4: Office documents).
 */
@Composable
fun OfficeImportChoiceDialog(
    fileName: String,
    onDismiss: () -> Unit,
    onConfirm: (OfficeImportFormat) -> Unit,
) {
    val ink = LocalInkColors.current
    var selected by remember { mutableStateOf(OfficeImportFormat.Pdf) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("officeImportChoiceDialog"),
        title = { Text(stringResource(R.string.office_choice_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth()) {
                Text(fileName, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                InkChoiceCards(
                    choices = listOf(
                        InkChoice(
                            stringResource(R.string.office_choice_pdf),
                            stringResource(R.string.office_choice_pdf_hint),
                        ),
                        InkChoice(
                            stringResource(R.string.office_choice_markdown),
                            stringResource(R.string.office_choice_markdown_hint),
                        ),
                    ),
                    selected = selected.ordinal,
                    onSelect = { selected = OfficeImportFormat.entries[it] },
                    modifier = Modifier.testTag("officeChoiceCards"),
                )
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.ok),
                onClick = { onConfirm(selected) },
                modifier = Modifier.testTag("officeChoiceConfirm"),
            )
        },
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
        },
    )
}
