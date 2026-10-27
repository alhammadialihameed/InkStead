// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import android.content.Context
import android.graphics.BitmapFactory
import android.util.Base64
import android.util.LruCache
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.input.OffsetMapping
import androidx.compose.ui.text.input.TransformedText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextGeometricTransform
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.design.InkTokens
import org.inkstead.app.knowledge.KnowledgeLibrary
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.MdSpanKind

/**
 * Inline math in the live view (MD-13 step 2). An inline `$…$` span that is not on the lines of
 * the cursor shows the rendered formula in place of its source; on the cursor's lines the source
 * shows. The text itself never changes: a visual transformation puts one invisible placeholder
 * as wide as the formula where the source was, and the field draws the formula's bitmap over it.
 * Edits and the cursor map back one to one onto the source.
 */
object InlineMath {
    /** The source's inline formulas drawn here: ranges in [text], with the `$`s. */
    fun ranges(text: String, spans: List<MdSpan>, selection: IntRange): List<IntRange> {
        if (text.isEmpty()) return emptyList()
        val activeStart = MarkdownEditing.lineStart(text, selection.first.coerceIn(0, text.length))
        val activeEnd = MarkdownEditing.lineEnd(text, selection.last.coerceIn(0, text.length))
        val out = ArrayList<IntRange>()
        var last = -1
        for (s in spans.sortedBy { it.start }) {
            if (s.kind != MdSpanKind.Math) continue
            val start = s.start
            val end = s.end
            // Spans can be from an older text while the core catches up: only exact `$…$`.
            if (start < 0 || end > text.length || end - start < 3 || start < last) continue
            if (text[start] != '$' || text[end - 1] != '$' || source(text, start, end).isBlank()) continue
            if (text.substring(start, end).contains('\n')) continue
            if (start <= activeEnd && end >= activeStart) continue
            out += start until end
            last = end
        }
        return out
    }

    /** The LaTeX of the formula at [start]..[end] (its `$` or `$$` delimiters left out). */
    fun source(text: String, start: Int, end: Int): String {
        val raw = text.substring(start, end)
        val d = if (raw.length >= 5 && raw.startsWith("$$") && raw.endsWith("$$")) 2 else 1
        return raw.substring(d, raw.length - d).trim()
    }

    /** A formula drawn in place: its range in the field's text and how wide its placeholder is. */
    class Slot(val start: Int, val end: Int, val style: SpanStyle)

    /** Shown text and offset mapping with each slot's source replaced by one placeholder. */
    fun transform(styled: AnnotatedString, slots: List<Slot>): TransformedText {
        if (slots.isEmpty()) return TransformedText(styled, OffsetMapping.Identity)
        val text = styled.text
        val ordered = slots.sortedBy { it.start }
        val shown = StringBuilder()
        var pos = 0
        for (slot in ordered) {
            shown.append(text, pos, slot.start).append(PLACEHOLDER)
            pos = slot.end
        }
        shown.append(text, pos, text.length)
        val mapping = Mapping(ordered.map { it.start to it.end }, text.length)
        val builder = AnnotatedString.Builder(shown.toString())
        for (r in styled.spanStyles) {
            val s = mapping.originalToTransformed(r.start)
            val e = mapping.originalToTransformed(r.end)
            if (e > s) builder.addStyle(r.item, s, e)
        }
        for (r in styled.paragraphStyles) {
            val s = mapping.originalToTransformed(r.start)
            val e = mapping.originalToTransformed(r.end)
            if (e > s) builder.addStyle(r.item, s, e)
        }
        // The placeholder's own look goes last, so it wins over code and syntax styles.
        for (slot in ordered) {
            val at = mapping.originalToTransformed(slot.start)
            builder.addStyle(slot.style, at, at + 1)
        }
        return TransformedText(builder.toAnnotatedString(), mapping)
    }

    /** Where each slot's placeholder is in the shown text. */
    fun placeholders(slots: List<Slot>): List<Int> {
        var removed = 0
        return slots.sortedBy { it.start }.map { slot ->
            (slot.start - removed).also { removed += slot.end - slot.start - 1 }
        }
    }

    /** [ranges] are replaced by one character each. Offsets inside a range go to its edges. */
    class Mapping(private val ranges: List<Pair<Int, Int>>, private val length: Int) : OffsetMapping {
        override fun originalToTransformed(offset: Int): Int {
            var removed = 0
            for ((s, e) in ranges) {
                when {
                    offset <= s -> return offset - removed
                    offset < e -> return s - removed + (if (offset - s > (e - s) / 2) 1 else 0)
                    else -> removed += e - s - 1
                }
            }
            return offset - removed
        }

        override fun transformedToOriginal(offset: Int): Int {
            var removed = 0
            for ((s, e) in ranges) {
                val at = s - removed
                when {
                    offset <= at -> return offset + removed
                    offset == at + 1 -> return e
                    else -> removed += e - s - 1
                }
            }
            return (offset + removed).coerceAtMost(length)
        }
    }

    const val PLACEHOLDER = ' '
}

/** A rendered inline formula: the image and its baseline in pixels from the top. */
class FormulaImage(val image: ImageBitmap, val baseline: Float)

/** The formulas drawn in a field, with where their placeholders are in the shown text. */
class InlineFormulas(val slots: List<InlineMath.Slot>, val images: List<FormulaImage>) {
    val placeholders: List<Int> = InlineMath.placeholders(slots)

    /** The slots between [start] and [end] of the note, moved to start at 0. */
    fun within(start: Int, end: Int): InlineFormulas {
        val keep = slots.indices.filter { slots[it].start >= start && slots[it].end <= end }
        if (keep.size == slots.size && start == 0) return this
        return InlineFormulas(keep.map { slots[it].let { s -> InlineMath.Slot(s.start - start, s.end - start, s.style) } }, keep.map { images[it] })
    }

    /** Draws each formula on its placeholder, on the line's baseline. */
    fun draw(scope: androidx.compose.ui.graphics.drawscope.DrawScope, layout: TextLayoutResult?) {
        layout ?: return
        val length = layout.layoutInput.text.length
        for (i in slots.indices) {
            val at = placeholders[i]
            if (at >= length || layout.layoutInput.text[at] != InlineMath.PLACEHOLDER) continue
            // The placeholder's advance with its letter spacing (its bounding box leaves that out).
            val line = layout.getLineForOffset(at)
            val x0 = layout.getHorizontalPosition(at, usePrimaryDirection = true)
            val x1 = if (layout.getLineForOffset(at + 1) == line) layout.getHorizontalPosition(at + 1, usePrimaryDirection = true) else layout.getLineRight(line)
            val img = images[i]
            val left = minOf(x0, x1) + (kotlin.math.abs(x1 - x0) - img.image.width) / 2f
            val top = layout.getLineBaseline(line) - img.baseline
            scope.drawImage(img.image, Offset(left, top))
        }
    }

    companion object {
        val Empty = InlineFormulas(emptyList(), emptyList())
    }
}

/** Draws [formulas] over the field's text, once [layout] is known. */
fun Modifier.inlineFormulas(formulas: InlineFormulas, layout: () -> TextLayoutResult?): Modifier =
    if (formulas.slots.isEmpty()) this else drawWithContent {
        drawContent()
        formulas.draw(this, layout())
    }

/**
 * The inline formulas of [text] to draw in live view: those not on the cursor's lines whose
 * image is ready. Images render in the background through the render service and stay cached.
 */
@Composable
fun rememberInlineFormulas(
    text: String,
    spans: List<MdSpan>,
    selection: IntRange,
    enabled: Boolean,
    color: Color,
    macros: String,
    library: KnowledgeLibrary?,
): InlineFormulas {
    val context = LocalContext.current
    val density = LocalDensity.current
    val measurer = rememberTextMeasurer()
    val ranges = remember(text, spans, selection, enabled) { if (enabled) InlineMath.ranges(text, spans, selection) else emptyList() }
    val fontPx = InkTokens.TypeSize.mdBody.value * density.fontScale
    val colorCss = cssColor(color)
    val images = remember(colorCss, fontPx, macros) { mutableStateMapOf<String, FormulaImage?>() }
    val sources = remember(text, ranges) { ranges.map { InlineMath.source(text, it.first, it.last + 1) }.distinct() }
    LaunchedEffect(sources, colorCss, fontPx, macros) {
        for (src in sources) {
            if (images.containsKey(src)) continue
            images[src] = InlineMathImages.load(context, library, src, macros, fontPx, colorCss, density.density)
        }
    }
    // An invisible placeholder as wide as each formula: a no-break space stretched sideways
    // (letter spacing would not show in the layout's positions, so the drawing would be off).
    val space = remember(density, fontPx) {
        measurer.measure(AnnotatedString(InlineMath.PLACEHOLDER.toString()), MarkdownBodyStyle).size.width.toFloat()
    }
    return remember(ranges, images.toMap(), space) {
        val slots = ArrayList<InlineMath.Slot>()
        val shown = ArrayList<FormulaImage>()
        for (r in ranges) {
            val img = images[InlineMath.source(text, r.first, r.last + 1)] ?: continue
            val scale = if (space > 0f) img.image.width / space else 1f
            slots += InlineMath.Slot(
                r.first,
                r.last + 1,
                SpanStyle(
                    color = Color.Transparent,
                    background = Color.Transparent,
                    fontFamily = MarkdownBodyStyle.fontFamily,
                    fontSize = MarkdownBodyStyle.fontSize,
                    textGeometricTransform = TextGeometricTransform(scaleX = scale),
                ),
            )
            shown += img
        }
        InlineFormulas(slots, shown)
    }
}

/** Inline formula images: memory, then the render cache, then the render service. */
object InlineMathImages {
    private val memory = LruCache<String, FormulaImage>(128)

    suspend fun load(
        context: Context,
        library: KnowledgeLibrary?,
        source: String,
        macros: String,
        fontPx: Float,
        colorCss: String,
        density: Float,
    ): FormulaImage? {
        val key = RenderCache.key("math-inline", source, fontPx * density, "$colorCss|$macros")
        memory.get(key)?.let { return it }
        val result = withContext(Dispatchers.IO) { RenderCache.get(library, key) }
            ?.takeIf { it.png != null }
            ?: run {
                val service = RenderService.get(context)
                withContext(Dispatchers.Main) { RenderService.activityOf(context)?.let { service.attach(it) } }
                service.mathImage(source, macros, fontPx, colorCss, density).also {
                    if (it.ok && it.png != null) withContext(Dispatchers.IO) { RenderCache.put(library, key, it) }
                }
            }
        val png = result.png ?: return null
        val image = withContext(Dispatchers.Default) {
            val bytes = Base64.decode(png, Base64.DEFAULT)
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()
        } ?: return null
        return FormulaImage(image, result.baseline * density).also { memory.put(key, it) }
    }
}
