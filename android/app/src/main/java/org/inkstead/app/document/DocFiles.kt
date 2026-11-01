// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import org.inkstead.app.library.LibraryPaths

/** File names, link targets and labels for PDFs and EPUBs. */
object DocFiles {
    private val officeExtensions = setOf("docx", "xlsx", "pptx", "odt", "ods", "odp", "rtf", "doc", "xls", "ppt")

    private fun ext(path: String): String = LibraryPaths.fileName(path).substringAfterLast('.', "").lowercase()

    fun kindOf(path: String): DocKind? = when (ext(path)) {
        "pdf" -> DocKind.Pdf
        "epub" -> DocKind.Epub
        else -> null
    }

    fun isDocument(path: String): Boolean = kindOf(path) != null

    /** Word, Excel, PowerPoint and OpenDocument files (DOC-11). */
    fun isOffice(path: String): Boolean = ext(path) in officeExtensions

    /** What the core converts to PDF (DOC-11); the other Office files are refused with a message. */
    private val convertibleExtensions = setOf(
        "docx", "docm", "dotx", "dotm", "doc", "dot",
        "xlsx", "xlsm", "xltx", "xltm", "xls", "xlt",
        "pptx", "pptm", "potx", "potm", "ppsx", "ppsm", "ppt", "pot", "pps",
    )

    /** Files the import hands to the core's Office conversion: Office files and OpenDocument, RTF. */
    fun convertsToPdf(path: String): Boolean = ext(path) in convertibleExtensions || isOffice(path)

    /** MIME types the library's Import picker offers in M3. */
    val importTypes: Array<String> = arrayOf(
        "text/*",
        "image/*",
        "application/pdf",
        "application/epub+zip",
        "application/octet-stream",
        // Goodnotes and Notability notebooks (M8) are zips; most file managers have no type for them.
        "application/zip",
        // Word, Excel and PowerPoint, converted to PDF (DOC-11).
        "application/msword",
        "application/vnd.ms-excel",
        "application/vnd.ms-powerpoint",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        "application/vnd.oasis.opendocument.text",
        "application/vnd.oasis.opendocument.spreadsheet",
        "application/vnd.oasis.opendocument.presentation",
        "application/rtf",
    )

    /**
     * The 1-based page of a link target such as `Chapter3.pdf#page=12`. PDF++ links
     * (`#page=12&selection=4,0,4,11&color=yellow`) are followed at page level (Q-DOC-5).
     */
    fun pageOfTarget(target: String): Int? {
        val fragment = target.substringAfter('#', "")
        if (fragment.isEmpty()) return null
        return fragment.split('&').firstNotNullOfOrNull { part ->
            if (part.startsWith("page=")) part.removePrefix("page=").toIntOrNull()?.takeIf { it >= 1 } else null
        }
    }

    /** The target without `#...` and `|alias`. */
    fun fileOfTarget(target: String): String = target.substringBefore('|').substringBefore('#')

    /** `[[Chapter3.pdf#page=12|p. 12]]`: a link Obsidian opens at the page (Q-DOC-5). */
    fun pageLink(path: String, page: Int, label: String? = null): String {
        val name = LibraryPaths.fileName(path)
        return if (label == null) "[[$name#page=${page + 1}]]" else "[[$name#page=${page + 1}|$label]]"
    }

    /** "Chapter3 (annotated).pdf", next to the original (DOC-06). */
    fun exportName(path: String): String {
        val name = LibraryPaths.fileName(path)
        val stem = name.substringBeforeLast('.', name)
        return "$stem (annotated).pdf"
    }

    /** `Excerpts - Chapter3.md` in the PDF's folder: the collection note (DOC-10). */
    fun collectionNotePath(path: String): String {
        val stem = LibraryPaths.fileName(path).substringBeforeLast('.')
        return LibraryPaths.join(LibraryPaths.parentOf(path), "Excerpts - $stem.md")
    }

    /** The annotation file next to the document (DOC-07). */
    fun annotationPath(path: String): String = "$path.md"

    /** The folder for saved web pages (DOC-12). */
    const val WEB_FOLDER = "Web"

    /** A file name for a saved web page: its title, else the host, made safe. */
    fun webPageName(title: String?, url: String): String {
        val base = title?.trim()?.takeIf { it.isNotEmpty() }
            ?: url.substringAfter("://").substringBefore('/').ifEmpty { "Web page" }
        val clean = LibraryPaths.cleanName(base.replace(Regex("[\\\\/:*?\"<>|#^\\[\\]]"), " ").replace(Regex("\\s+"), " ").trim())
            ?: "Web page"
        return clean.take(MAX_NAME) + ".pdf"
    }

    /** The first URL in shared text ("Look at this https://example.org/a"), or null. */
    fun urlIn(text: String): String? = Regex("https?://[^\\s<>\"]+").find(text)?.value?.trimEnd('.', ',', ')', ']')

    private const val MAX_NAME = 120
}

/** The five highlight colors (DOC-03), as stored ("#RRGGBBAA"). Yellow is the default. */
enum class HighlightColor(val hex: String) {
    Yellow("#FFE14DFF"),
    Green("#9BE67AFF"),
    Blue("#8CCBFFFF"),
    Pink("#FF9CCBFF"),
    Orange("#F07F1AFF"),
    ;

    companion object {
        val Default = Yellow

        fun of(hex: String): HighlightColor? = entries.firstOrNull { it.hex.equals(hex, ignoreCase = true) }
    }
}
