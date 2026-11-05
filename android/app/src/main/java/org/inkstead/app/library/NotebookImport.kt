// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import android.content.res.Resources
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.InkLibraryHandle

/**
 * Import of Goodnotes (`.goodnotes`) and Notability (`.note`) notebooks (M8). The core reads the
 * file and writes a notebook, or PDFs with their ink; see `docs/formats/goodnotes-notability.md`.
 */
data class NotebookImportIssue(
    /** One of the codes in `docs/formats/goodnotes-notability.md`. */
    val code: String,
    val count: Int,
    /** Pages from 1; empty for the notebook as a whole. */
    val pages: List<Int>,
)

data class NotebookImportReport(
    /** `goodnotes` or `notability`. */
    val format: String,
    val title: String,
    /** A notebook for the pages on paper, a PDF for pages written on one. */
    val items: List<LibraryItem>,
    val pages: Int,
    val strokes: Int,
    val images: Int,
    val texts: Int,
    val issues: List<NotebookImportIssue>,
)

interface NotebookImportSupport {
    val isNative: Boolean

    fun importNotebook(library: InkLibraryHandle, sourcePath: String, parent: String): NotebookImportReport
}

/** Without the core there is no importer; the files are copied as they are. */
class StubNotebookImport : NotebookImportSupport {
    override val isNative: Boolean = false

    override fun importNotebook(library: InkLibraryHandle, sourcePath: String, parent: String): NotebookImportReport =
        throw UnsupportedOperationException("Importing notebooks needs the native core")
}

/**
 * Picks the importer, the same way the other bridges do: [NATIVE_CLASS] lives in
 * `src/nativeimport/kotlin` and is only compiled when the bindings carry `importNotebook`.
 */
object NotebookImportBridge {
    internal const val NATIVE_CLASS = "org.inkstead.app.core.NativeNotebookImport"

    val importer: NotebookImportSupport by lazy { load() }

    internal fun load(className: String = NATIVE_CLASS, coreIsNative: Boolean = CoreBridge.core.isNative): NotebookImportSupport {
        if (!coreIsNative) return StubNotebookImport()
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as NotebookImportSupport
        } catch (e: ReflectiveOperationException) {
            StubNotebookImport()
        } catch (e: LinkageError) {
            StubNotebookImport()
        } catch (e: ClassCastException) {
            StubNotebookImport()
        }
    }
}

object NotebookFiles {
    private val EXTENSIONS = setOf("goodnotes", "note")

    fun isNotebook(name: String): Boolean = name.substringAfterLast('.', "").lowercase() in EXTENSIONS

    /** What was imported and what was not, one line each. */
    fun summary(res: Resources, report: NotebookImportReport): String {
        val lines = mutableListOf(res.getString(R.string.nbi_summary, report.title, report.pages, report.strokes))
        report.issues.mapTo(lines) { issueLine(res, it) }
        return lines.joinToString("\n")
    }

    /** One issue of a notebook import, with its pages: "Shapes turned into lines: 3 (pages 2, 5)". */
    fun issueLine(res: Resources, issue: NotebookImportIssue): String {
        val id = when (issue.code) {
            "shape-as-ink" -> R.string.nbi_shape_as_ink
            "shape-fill" -> R.string.nbi_shape_fill
            "unknown-element" -> R.string.nbi_unknown_element
            "unreadable-stroke" -> R.string.nbi_unreadable_stroke
            "image-format" -> R.string.nbi_image_format
            "missing-attachment" -> R.string.nbi_missing_attachment
            "audio" -> R.string.nbi_audio
            "text-style" -> R.string.nbi_text_style
            "template" -> R.string.nbi_template
            "pdf-split" -> R.string.nbi_pdf_split
            "pdf-page-repeated" -> R.string.nbi_pdf_page_repeated
            else -> R.string.nbi_other
        }
        var line = res.getString(id, issue.count)
        if (issue.pages.isNotEmpty()) {
            line += " " + res.getString(R.string.nbi_pages, issue.pages.joinToString(", "))
        }
        return line
    }
}
