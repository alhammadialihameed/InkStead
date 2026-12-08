// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.DocRect
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.document.HighlightColor
import org.inkstead.app.document.MarkKinds
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkSwitch
import java.io.File
import kotlin.math.roundToInt

/**
 * One annotation created by another PDF app found in the PDF file (`4:pdf-takeover`).
 */
data class ExternalPdfAnnotation(
    val page: Int,
    val subtype: String,
    val rect: DocRect,
    val contents: String = "",
    val colorHex: String = HighlightColor.Default.hex,
    val inkPaths: List<List<Pair<Float, Float>>> = emptyList(),
)

/**
 * Pending takeover prompt for a single PDF page (`4:pdf-takeover`).
 */
data class PdfTakeoverPrompt(
    val page: Int,
    val annotations: List<ExternalPdfAnnotation>,
) {
    val count: Int get() = annotations.size
}

/** Result of taking over external annotations on a page (`4:pdf-takeover-done`). */
data class PdfTakeoverResult(
    val page: Int,
    val takenOverMarks: Int,
    val takenOverStrokes: Int,
) {
    val total: Int get() = takenOverMarks + takenOverStrokes
}

/**
 * Persistence for the "Ask again for other pages" preference per PDF document.
 */
interface PdfTakeoverPrefStore {
    fun askAgainFor(docKey: String): Boolean
    fun setAskAgainFor(docKey: String, askAgain: Boolean)
    fun takenOverPages(docKey: String): Set<Int>
    fun markPageTakenOver(docKey: String, page: Int)
}

class PrefsPdfTakeoverStore(context: Context) : PdfTakeoverPrefStore {
    private val prefs = context.getSharedPreferences("inkstead-pdf-takeover", Context.MODE_PRIVATE)

    override fun askAgainFor(docKey: String): Boolean = prefs.getBoolean("ask.$docKey", true)

    override fun setAskAgainFor(docKey: String, askAgain: Boolean) {
        prefs.edit().putBoolean("ask.$docKey", askAgain).apply()
    }

    override fun takenOverPages(docKey: String): Set<Int> =
        prefs.getStringSet("taken.$docKey", emptySet()).orEmpty().mapNotNull { it.toIntOrNull() }.toSet()

    override fun markPageTakenOver(docKey: String, page: Int) {
        val next = takenOverPages(docKey).map { it.toString() }.toMutableSet().apply { add(page.toString()) }
        prefs.edit().putStringSet("taken.$docKey", next).apply()
    }
}

class MemoryPdfTakeoverStore : PdfTakeoverPrefStore {
    private val askMap = mutableMapOf<String, Boolean>()
    private val takenMap = mutableMapOf<String, MutableSet<Int>>()

    override fun askAgainFor(docKey: String): Boolean = askMap[docKey] ?: true
    override fun setAskAgainFor(docKey: String, askAgain: Boolean) { askMap[docKey] = askAgain }
    override fun takenOverPages(docKey: String): Set<Int> = takenMap[docKey]?.toSet().orEmpty()
    override fun markPageTakenOver(docKey: String, page: Int) {
        takenMap.getOrPut(docKey) { mutableSetOf() }.add(page)
    }
}

/**
 * Parses PDF annotation dictionaries created by other PDF apps (Highlight, Underline, StrikeOut,
 * Text, FreeText, Ink, Square, Circle, Line) while ignoring links, form widgets and popups.
 */
object PdfExternalAnnotationParser {
    val SUPPORTED_SUBTYPES: Set<String> = setOf(
        "Highlight",
        "Underline",
        "StrikeOut",
        "Text",
        "FreeText",
        "Ink",
        "Square",
        "Circle",
        "Line",
    )

    private val OBJ_REGEX = Regex("""(\d+)\s+\d+\s+obj\b(.*?)endobj""", setOf(RegexOption.DOT_MATCHES_ALL))
    private val REF_REGEX = Regex("""(\d+)\s+\d+\s+R""")
    private val SUBTYPE_REGEX = Regex("""/Subtype\s*/([A-Za-z]+)""")
    private val RECT_REGEX = Regex("""/Rect\s*\[\s*([+-]?\d+(?:\.\d+)?)\s+([+-]?\d+(?:\.\d+)?)\s+([+-]?\d+(?:\.\d+)?)\s+([+-]?\d+(?:\.\d+)?)\s*]""")
    private val COLOR_REGEX = Regex("""/C\s*\[\s*([+-]?\d+(?:\.\d+)?)\s+([+-]?\d+(?:\.\d+)?)\s+([+-]?\d+(?:\.\d+)?)\s*]""")
    private val CONTENTS_PAREN_REGEX = Regex("""/Contents\s*\(([^)]*)\)""")
    private val ANNOTS_INLINE_REGEX = Regex("""/Annots\s*\[(.*?)]""", setOf(RegexOption.DOT_MATCHES_ALL))
    private val ANNOTS_REF_REGEX = Regex("""/Annots\s+(\d+)\s+\d+\s+R""")
    private val MEDIABOX_REGEX = Regex("""/MediaBox\s*\[\s*([+-]?\d+(?:\.\d+)?)\s+([+-]?\d+(?:\.\d+)?)\s+([+-]?\d+(?:\.\d+)?)\s+([+-]?\d+(?:\.\d+)?)\s*]""")
    private val INKLIST_REGEX = Regex("""/InkList\s*\[(.*?)]\s*(?=/|>>)""", setOf(RegexOption.DOT_MATCHES_ALL))
    private val BRACKET_LIST_REGEX = Regex("""\[([+-]?\d+(?:\.\d+)?(?:\s+[+-]?\d+(?:\.\d+)?)*)]""")

    /** Scans [file] and returns external annotations grouped by 0-based page index. */
    fun parseFile(file: File): Map<Int, List<ExternalPdfAnnotation>> {
        if (!file.isFile) return emptyMap()
        return runCatching {
            val bytes = file.readBytes()
            parseBytes(bytes)
        }.getOrDefault(emptyMap())
    }

    /** Scans raw PDF bytes and returns external annotations grouped by 0-based page index. */
    fun parseBytes(bytes: ByteArray): Map<Int, List<ExternalPdfAnnotation>> {
        if (bytes.isEmpty()) return emptyMap()
        val text = String(bytes, Charsets.ISO_8859_1)
        return parseText(text)
    }

    fun parseText(pdfText: String): Map<Int, List<ExternalPdfAnnotation>> {
        val objects = mutableMapOf<Int, String>()
        for (match in OBJ_REGEX.findAll(pdfText)) {
            val id = match.groupValues[1].toIntOrNull() ?: continue
            objects[id] = match.groupValues[2]
        }
        val result = linkedMapOf<Int, MutableList<ExternalPdfAnnotation>>()
        // Collect leaf /Type /Page objects (not /Type /Pages).
        val pageObjs = objects.entries
            .filter { (_, body) -> Regex("""/Type\s*/Page(?![A-Za-z])""").containsMatchIn(body) }
            .sortedBy { it.key }

        if (pageObjs.isNotEmpty()) {
            pageObjs.forEachIndexed { pageIndex, (_, pageBody) ->
                val pageHeight = extractPageHeight(pageBody)
                val annotRefs = extractAnnotRefs(pageBody, objects)
                for (refId in annotRefs) {
                    val annotBody = objects[refId] ?: continue
                    val parsed = parseAnnotationDict(annotBody, pageIndex, pageHeight) ?: continue
                    result.getOrPut(pageIndex) { mutableListOf() }.add(parsed)
                }
            }
        } else {
            // Fallback for linear/minimal PDF fragments: scan standalone annotation dicts on page 0.
            for ((_, body) in objects) {
                val parsed = parseAnnotationDict(body, 0, DEFAULT_PAGE_HEIGHT) ?: continue
                result.getOrPut(0) { mutableListOf() }.add(parsed)
            }
        }
        return result
    }

    private fun extractPageHeight(pageBody: String): Float {
        val m = MEDIABOX_REGEX.find(pageBody) ?: return DEFAULT_PAGE_HEIGHT
        val y1 = m.groupValues[2].toFloatOrNull() ?: 0f
        val y2 = m.groupValues[4].toFloatOrNull() ?: DEFAULT_PAGE_HEIGHT
        return (y2 - y1).takeIf { it > 0f } ?: DEFAULT_PAGE_HEIGHT
    }

    private fun extractAnnotRefs(pageBody: String, objects: Map<Int, String>): List<Int> {
        ANNOTS_INLINE_REGEX.find(pageBody)?.let { m ->
            return REF_REGEX.findAll(m.groupValues[1]).mapNotNull { it.groupValues[1].toIntOrNull() }.toList()
        }
        ANNOTS_REF_REGEX.find(pageBody)?.let { m ->
            val arrId = m.groupValues[1].toIntOrNull() ?: return emptyList()
            val arrBody = objects[arrId] ?: return emptyList()
            return REF_REGEX.findAll(arrBody).mapNotNull { it.groupValues[1].toIntOrNull() }.toList()
        }
        return emptyList()
    }

    internal fun parseAnnotationDict(body: String, page: Int, pageHeight: Float): ExternalPdfAnnotation? {
        val subtype = SUBTYPE_REGEX.find(body)?.groupValues?.get(1) ?: return null
        if (subtype !in SUPPORTED_SUBTYPES) return null
        val rectMatch = RECT_REGEX.find(body)
        val rect = if (rectMatch != null) {
            val x1 = rectMatch.groupValues[1].toFloatOrNull() ?: 0f
            val y1 = rectMatch.groupValues[2].toFloatOrNull() ?: 0f
            val x2 = rectMatch.groupValues[3].toFloatOrNull() ?: (x1 + 24f)
            val y2 = rectMatch.groupValues[4].toFloatOrNull() ?: (y1 + 14f)
            val left = minOf(x1, x2)
            val topPdf = maxOf(y1, y2)
            val bottomPdf = minOf(y1, y2)
            val width = kotlin.math.abs(x2 - x1).coerceAtLeast(1f)
            val height = kotlin.math.abs(topPdf - bottomPdf).coerceAtLeast(1f)
            DocRect(x = left, y = (pageHeight - topPdf).coerceAtLeast(0f), width = width, height = height)
        } else {
            DocRect(x = 36f, y = 36f, width = 120f, height = 18f)
        }
        val contents = CONTENTS_PAREN_REGEX.find(body)?.groupValues?.get(1)
            ?.replace("\\(", "(")
            ?.replace("\\)", ")")
            ?.replace("\\\\", "\\")
            ?.trim()
            .orEmpty()
        val colorHex = COLOR_REGEX.find(body)?.let { c ->
            rgbToHex(
                c.groupValues[1].toFloatOrNull() ?: 1f,
                c.groupValues[2].toFloatOrNull() ?: 0.88f,
                c.groupValues[3].toFloatOrNull() ?: 0.3f,
            )
        } ?: defaultColorFor(subtype)
        val inkPaths = if (subtype == "Ink") extractInkPaths(body, pageHeight) else emptyList()
        return ExternalPdfAnnotation(
            page = page,
            subtype = subtype,
            rect = rect,
            contents = contents,
            colorHex = colorHex,
            inkPaths = inkPaths,
        )
    }

    private fun extractInkPaths(body: String, pageHeight: Float): List<List<Pair<Float, Float>>> {
        val raw = INKLIST_REGEX.find(body)?.groupValues?.get(1) ?: return emptyList()
        val paths = mutableListOf<List<Pair<Float, Float>>>()
        for (m in BRACKET_LIST_REGEX.findAll(raw)) {
            val nums = m.groupValues[1].trim().split(Regex("\\s+")).mapNotNull { it.toFloatOrNull() }
            if (nums.size < 4) continue
            val pts = mutableListOf<Pair<Float, Float>>()
            var i = 0
            while (i + 1 < nums.size) {
                pts.add(nums[i] to (pageHeight - nums[i + 1]).coerceAtLeast(0f))
                i += 2
            }
            if (pts.size >= 2) paths.add(pts)
        }
        return paths
    }

    fun markKindFor(subtype: String): String = when (subtype) {
        "Underline" -> MarkKinds.UNDERLINE
        "StrikeOut" -> MarkKinds.STRIKETHROUGH
        else -> MarkKinds.HIGHLIGHT
    }

    private fun defaultColorFor(subtype: String): String = when (subtype) {
        "Underline" -> MarkKinds.colorOf(MarkKinds.UNDERLINE)
        "StrikeOut" -> MarkKinds.colorOf(MarkKinds.STRIKETHROUGH)
        "Ink" -> "#1D4ED8FF"
        else -> HighlightColor.Default.hex
    }

    fun rgbToHex(r: Float, g: Float, b: Float): String {
        val ri = (r.coerceIn(0f, 1f) * 255f).roundToInt()
        val gi = (g.coerceIn(0f, 1f) * 255f).roundToInt()
        val bi = (b.coerceIn(0f, 1f) * 255f).roundToInt()
        return "#%02X%02X%02XFF".format(ri, gi, bi)
    }

    private const val DEFAULT_PAGE_HEIGHT = 792f
}

/**
 * Coordinates detection, prompting, document-level "Ask again for other pages" memory, and takeover
 * of external PDF annotations into Inkstead's editable annotation and ink layers.
 */
class PdfTakeoverController(
    private val docKey: String,
    private val store: PdfTakeoverPrefStore,
    private var byPage: Map<Int, List<ExternalPdfAnnotation>> = emptyMap(),
) {
    private val dismissedPages = mutableSetOf<Int>()
    private var suppressRestOfDocument = false

    var askAgain by mutableStateOf(store.askAgainFor(docKey))
    var prompt by mutableStateOf<PdfTakeoverPrompt?>(null)
        private set
    var lastResult by mutableStateOf<PdfTakeoverResult?>(null)
        private set

    fun setDetected(detected: Map<Int, List<ExternalPdfAnnotation>>, currentPage: Int) {
        byPage = detected
        evaluatePage(currentPage)
    }

    /** Evaluates whether [page] should display a takeover prompt. */
    fun evaluatePage(page: Int) {
        val list = byPage[page].orEmpty()
        if (list.isEmpty()) {
            prompt = null
            return
        }
        if (page in store.takenOverPages(docKey)) {
            prompt = null
            return
        }
        if (page in dismissedPages || suppressRestOfDocument) {
            prompt = null
            return
        }
        prompt = PdfTakeoverPrompt(page = page, annotations = list)
    }

    /** Dismisses the prompt on the current page without taking over annotations. */
    fun dismissCurrent() {
        val current = prompt ?: return
        dismissedPages.add(current.page)
        store.setAskAgainFor(docKey, askAgain)
        if (!askAgain) {
            suppressRestOfDocument = true
        }
        prompt = null
    }

    /**
     * Converts the current prompt's external annotations into editable Inkstead marks and strokes
     * on [doc]. Blocking: call on the document worker thread (or directly in unit tests).
     */
    fun takeOverCurrent(doc: DocumentHandle): PdfTakeoverResult? {
        val current = prompt ?: return null
        val result = applyTakeover(doc, current.page, current.annotations)
        store.markPageTakenOver(docKey, current.page)
        store.setAskAgainFor(docKey, askAgain)
        if (!askAgain) {
            suppressRestOfDocument = true
        }
        prompt = null
        lastResult = result
        return result
    }

    companion object {
        fun applyTakeover(
            doc: DocumentHandle,
            page: Int,
            annotations: List<ExternalPdfAnnotation>,
        ): PdfTakeoverResult {
            var marks = 0
            var strokes = 0
            val inkAnnotations = annotations.filter { it.subtype == "Ink" && it.inkPaths.isNotEmpty() }
            if (inkAnnotations.isNotEmpty()) {
                val inkPage = doc.openInkPage(page)
                for (annot in inkAnnotations) {
                    val style = StrokeStyle(PenTool.Ballpoint, annot.colorHex, width = 2.0f)
                    for (path in annot.inkPaths) {
                        if (path.size < 2) continue
                        val pts = path.mapIndexed { idx, (x, y) ->
                            InkPoint(x, y, 0.5f, (Math.PI / 2.0).toFloat(), 0f, idx * 10)
                        }
                        inkPage.addStroke(style, pts)
                        strokes++
                    }
                }
                inkPage.save()
            }
            val markAnnotations = annotations.filterNot { it.subtype == "Ink" && it.inkPaths.isNotEmpty() }
            for (annot in markAnnotations) {
                val kind = PdfExternalAnnotationParser.markKindFor(annot.subtype)
                val quote = annot.contents.ifBlank { annot.subtype }
                doc.addAnnotation(
                    kind = kind,
                    page = page,
                    rects = listOf(annot.rect),
                    cfi = null,
                    quote = quote,
                    color = annot.colorHex,
                    note = annot.contents,
                )
                marks++
            }
            if (marks > 0 || strokes > 0) {
                doc.save()
            }
            return PdfTakeoverResult(page = page, takenOverMarks = marks, takenOverStrokes = strokes)
        }
    }
}

/**
 * Prompt card shown over the PDF when another app's annotations are detected (`4:pdf-takeover`).
 * Built exclusively with `Ink*` design-system controls.
 */
@Composable
internal fun PdfExternalTakeoverBanner(
    prompt: PdfTakeoverPrompt,
    askAgain: Boolean,
    onAskAgainChange: (Boolean) -> Unit,
    onTakeOver: () -> Unit,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(16.dp),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 8.dp,
        modifier = modifier
            .widthIn(max = 460.dp)
            .fillMaxWidth()
            .testTag("pdfTakeoverPrompt"),
    ) {
        Column(
            modifier = Modifier.padding(Spacing.s4),
            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
        ) {
            Row(
                verticalAlignment = Alignment.Top,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            ) {
                Icon(
                    painter = painterResource(R.drawable.ic_info),
                    contentDescription = null,
                    tint = ink.accent,
                )
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        stringResource(R.string.pdf_takeover_title),
                        style = MaterialTheme.typography.titleSmall,
                        fontWeight = FontWeight.SemiBold,
                        color = ink.onSurface,
                    )
                    Text(
                        pluralStringResource(R.plurals.pdf_takeover_body, prompt.count, prompt.count),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                    )
                }
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text(
                    stringResource(R.string.pdf_takeover_ask_again),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurface,
                    modifier = Modifier.weight(1f),
                )
                InkSwitch(
                    checked = askAgain,
                    onCheckedChange = onAskAgainChange,
                    modifier = Modifier.testTag("pdfTakeoverAskAgain"),
                )
            }
            Row(
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.End),
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth(),
            ) {
                InkButton(
                    text = stringResource(R.string.pdf_takeover_not_now),
                    onClick = onDismiss,
                    style = InkButtonStyle.Secondary,
                    modifier = Modifier.testTag("pdfTakeoverKeep"),
                )
                Spacer(Modifier.weight(1f))
                InkButton(
                    text = stringResource(R.string.pdf_takeover_action),
                    onClick = onTakeOver,
                    style = InkButtonStyle.Primary,
                    modifier = Modifier.testTag("pdfTakeoverAction"),
                )
            }
        }
    }
}
