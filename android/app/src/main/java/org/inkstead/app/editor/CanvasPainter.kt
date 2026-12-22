// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.text.Layout
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextPaint
import android.text.style.RelativeSizeSpan
import android.text.style.StrikethroughSpan
import android.text.style.StyleSpan
import android.text.style.TypefaceSpan
import android.text.style.UnderlineSpan
import org.inkstead.app.canvas.MdLite
import org.inkstead.app.canvas.Overlay
import org.inkstead.app.canvas.OverlayItem
import org.inkstead.app.canvas.TableLayout
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.FontNames
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.Json.num
import org.inkstead.app.ink.Json.str
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.ink.TemplateArt
import org.inkstead.app.planner.EventBox
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin

/**
 * The M4 part of a dry frame: layers with their opacity, objects, fills and tape, template art
 * of planner pages, calendar events and the tool guides. Built on the main thread like the
 * rest of [DrySnapshot] and read on the render thread.
 */
class CanvasLayer(
    /** Bottom to top; each entry draws its items with the layer's opacity. */
    val layers: List<LayerDraw>,
    val openTape: Set<String> = emptySet(),
    val art: TemplateArt? = null,
    val events: List<EventBox> = emptyList(),
    val guides: Overlay = Overlay.Empty,
    /** Restyle preview strokes, drawn faded over the originals (PEN-27). */
    val preview: List<RenderStroke> = emptyList(),
    val images: ImageCache? = null,
    /** A whiteboard has no paper edge; it draws a dot grid instead (PAG-13). */
    val whiteboard: Boolean = false,
    val labelArgb: Int = 0xFF1A1A1A.toInt(),
    val labelBackArgb: Int = 0xF2FFFFFF.toInt(),
)

/** One layer's items: [RenderStroke]s and [CanvasObject]s in drawing order. */
class LayerDraw(val opacity: Float, val items: List<Any>)

/** Decoded images of objects and stickers, loaded off the main thread and kept small. */
class ImageCache(
    private val resolve: (String) -> String?,
    private val onLoaded: () -> Unit,
    private val vectorArt: (String) -> TemplateArt? = { null },
) {
    private val bitmaps = ConcurrentHashMap<String, Bitmap>()
    private val arts = ConcurrentHashMap<String, TemplateArt>()
    private val loading = ConcurrentHashMap.newKeySet<String>()
    private val failed = ConcurrentHashMap.newKeySet<String>()
    private val executor = Executors.newSingleThreadExecutor { r -> Thread(r, "canvas-images").apply { isDaemon = true } }

    /** The bitmap when it is ready; otherwise starts loading it and returns null. */
    fun get(src: String, maxSide: Int = 2048): Bitmap? {
        bitmaps[src]?.let { return it }
        if (src in failed || !loading.add(src)) return null
        executor.execute {
            val path = runCatching { resolve(src) }.getOrNull()
            val bmp = path?.let { decode(it, maxSide) }
            if (bmp != null) bitmaps[src] = bmp else failed += src
            loading -= src
            if (bmp != null) onLoaded()
        }
        return null
    }

    /**
     * The vector art of an `.inkj` or SVG asset (ink stickers) when it is ready; otherwise starts
     * reading it and returns null. Bitmaps cannot be decoded from these files.
     */
    fun art(src: String): TemplateArt? {
        arts[src]?.let { return it }
        val key = "art:" + src
        if (key in failed || !loading.add(key)) return null
        executor.execute {
            val art = runCatching { vectorArt(src) }.getOrNull()
            if (art != null) arts[src] = art else failed += key
            loading -= key
            if (art != null) onLoaded()
        }
        return null
    }

    private fun decode(path: String, maxSide: Int): Bitmap? = runCatching {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / sample > maxSide) sample *= 2
        val bmp = BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = sample })
        uprightBitmap(bmp, path)
    }.getOrNull()

    fun clear() {
        bitmaps.clear()
        failed.clear()
    }

    /**
     * Forgets images that were not there, so the next draw looks again: a picture placed on
     * another device shows as a gray box until sync brings its file. True when there were any.
     */
    fun retryMissing(): Boolean {
        if (failed.isEmpty()) return false
        failed.clear()
        return true
    }

    fun shutdown() = executor.shutdownNow()
}

/**
 * BitmapFactory ignores the EXIF orientation. A photo from another device (an iPhone keeps
 * it in the file) is turned upright here, as iOS draws it, so its crop fractions match.
 */
fun uprightBitmap(bmp: Bitmap?, path: String): Bitmap? {
    if (bmp == null) return null
    val orientation = runCatching {
        android.media.ExifInterface(path).getAttributeInt(android.media.ExifInterface.TAG_ORIENTATION, android.media.ExifInterface.ORIENTATION_NORMAL)
    }.getOrDefault(android.media.ExifInterface.ORIENTATION_NORMAL)
    val m = android.graphics.Matrix()
    when (orientation) {
        android.media.ExifInterface.ORIENTATION_ROTATE_90 -> m.postRotate(90f)
        android.media.ExifInterface.ORIENTATION_ROTATE_180 -> m.postRotate(180f)
        android.media.ExifInterface.ORIENTATION_ROTATE_270 -> m.postRotate(270f)
        android.media.ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.postScale(-1f, 1f)
        android.media.ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.postScale(1f, -1f)
        android.media.ExifInterface.ORIENTATION_TRANSPOSE -> { m.postRotate(90f); m.postScale(-1f, 1f) }
        android.media.ExifInterface.ORIENTATION_TRANSVERSE -> { m.postRotate(270f); m.postScale(-1f, 1f) }
        else -> return bmp
    }
    val turned = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, m, true)
    if (turned !== bmp) bmp.recycle()
    return turned
}

object CanvasPainter {
    private class Paints {
        val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
        val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND }
        val soft = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
        /** The pencil through its grain: crisp cells, so no bitmap filtering. */
        val grain = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL; isFilterBitmap = false }
        val image = Paint(Paint.FILTER_BITMAP_FLAG)
        val text = TextPaint(Paint.ANTI_ALIAS_FLAG)
    }

    private val paints = ThreadLocal.withInitial { Paints() }

    /** Inkstead Text for "serif" text boxes; the editor screen sets it (loading it needs a Context). */
    @Volatile
    var serifTypeface: Typeface? = null
    /** Caveat for "handwriting" text boxes (design/fonts), set with the serif one. */
    @Volatile
    var handwritingTypeface: Typeface? = null

    private val naskhTypeface: Typeface by lazy {
        runCatching { Typeface.Builder(java.io.File("/system/fonts/NotoNaskhArabic-Regular.ttf")).setFallback("serif").build() }.getOrNull() ?: Typeface.SERIF
    }

    /**
     * The typeface of a text box font (PAG-15): System, Serif (Inkstead Text), Monospace,
     * Handwriting, Naskh or Sans for Arabic. Fonts the device lacks fall back to System, as on iPad.
     */
    fun typefaceOf(font: String?): Typeface = when (val name = font?.let(FontNames::of)) {
        "serif", "inkstead", "inkstead-text" -> serifTypeface ?: Typeface.SERIF
        "monospace" -> Typeface.MONOSPACE
        "handwriting" -> handwritingTypeface ?: Typeface.create("casual", Typeface.NORMAL)
        "naskh" -> naskhTypeface
        "sans-arabic", "noto-sans-arabic" -> Typeface.SANS_SERIF
        // A font the library keeps from the catalog (UI-27), by its family id.
        null -> Typeface.DEFAULT
        else -> org.inkstead.app.ink.CatalogFonts.typeface(name) { path -> Typeface.Builder(java.io.File(path)).build() }
            ?: Typeface.DEFAULT
    }

    /** Text layouts per object version, so typing does not re-layout the whole page. */
    private val layouts = object : LinkedHashMap<String, StaticLayout>(64, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, StaticLayout>?) = size > 256
    }

    private fun alpha(argb: Int, k: Float): Int = ((((argb ushr 24) * k).toInt().coerceIn(0, 255)) shl 24) or (argb and 0xFFFFFF)

    /** Template art of a planner page (PAG-22): drawn on the paper, under the ink. */
    fun drawArt(canvas: Canvas, art: TemplateArt) {
        val p = paints.get()!!
        for (a in art.paths) {
            val path = SceneRenderer.pathOf(a.outline)
            if (a.fill) {
                p.fill.color = InkColor.toArgb(a.color)
                canvas.drawPath(path, p.fill)
            } else {
                p.line.color = InkColor.toArgb(a.color)
                p.line.strokeWidth = 0.6f
                canvas.drawPath(openPath(a.outline), p.line)
            }
        }
        for (t in art.texts) {
            p.text.reset()
            p.text.isAntiAlias = true
            p.text.color = 0xFF41494B.toInt()
            p.text.textSize = t.size
            p.text.typeface = if (t.weight >= 600) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
            p.text.textAlign = when (t.align) {
                "center" -> Paint.Align.CENTER
                "end" -> if (t.rtl) Paint.Align.LEFT else Paint.Align.RIGHT
                else -> if (t.rtl) Paint.Align.RIGHT else Paint.Align.LEFT
            }
            canvas.drawText(t.text, t.x, t.y, p.text)
        }
    }

    /** Vector art (an ink sticker) scaled into [dst], keeping its proportions. */
    private fun drawArtIn(canvas: Canvas, art: TemplateArt, dst: RectF) {
        var l = Float.MAX_VALUE
        var t = Float.MAX_VALUE
        var r = -Float.MAX_VALUE
        var b = -Float.MAX_VALUE
        for (a in art.paths) {
            var i = 0
            while (i + 1 < a.outline.size) {
                l = minOf(l, a.outline[i]); r = maxOf(r, a.outline[i])
                t = minOf(t, a.outline[i + 1]); b = maxOf(b, a.outline[i + 1])
                i += 2
            }
        }
        if (l > r || t > b) return
        val w = maxOf(r - l, 1f)
        val h = maxOf(b - t, 1f)
        val s = minOf(dst.width() / w, dst.height() / h)
        canvas.save()
        canvas.translate(dst.centerX() - (l + w / 2) * s, dst.centerY() - (t + h / 2) * s)
        canvas.scale(s, s)
        drawArt(canvas, art)
        canvas.restore()
    }

    private fun openPath(xy: FloatArray): Path = Path().apply {
        if (xy.size < 2) return@apply
        moveTo(xy[0], xy[1])
        var i = 2
        while (i + 1 < xy.size) { lineTo(xy[i], xy[i + 1]); i += 2 }
    }

    /** A whiteboard's dots over the visible part, spaced to stay readable at any zoom. */
    fun drawBoardDots(canvas: Canvas, left: Float, top: Float, right: Float, bottom: Float, step: Float, radius: Float, argb: Int) {
        val p = paints.get()!!
        p.fill.color = argb
        var y = kotlin.math.floor(top / step) * step
        while (y <= bottom) {
            var x = kotlin.math.floor(left / step) * step
            while (x <= right) { canvas.drawCircle(x, y, radius, p.fill); x += step }
            y += step
        }
    }

    /**
     * Draws one layer's strokes and objects; [moving] holds the ids being dragged with
     * [movingMatrix]. [hidden] fades strokes the eraser is about to take.
     */
    fun drawLayer(
        canvas: Canvas,
        layer: LayerDraw,
        c: CanvasLayer,
        scale: Float,
        density: Float,
        hidden: Set<String>,
        movingIds: Set<String>,
        movingMatrix: android.graphics.Matrix?,
        highlighter: Paint,
        eraseLayer: Boolean,
        replay: ReplayFrame? = null,
    ) {
        val saved = if (layer.opacity < 0.999f) canvas.saveLayerAlpha(null, (layer.opacity * 255).toInt()) else -1
        for (item in layer.items) {
            val id = if (item is RenderStroke) item.view.id else (item as CanvasObject).id
            val rp = replay?.items?.get(id)
            if (rp != null && !rp.visible) continue
            val moved = movingMatrix != null && id in movingIds
            if (moved) { canvas.save(); canvas.concat(movingMatrix) }
            val k = rp?.opacity ?: 1f
            // Objects fade as a whole; strokes through their paint, which is far cheaper on a full page.
            val faded = if (item is CanvasObject && k < 0.999f) canvas.saveLayerAlpha(null, (k * 255).toInt().coerceIn(0, 255)) else -1
            if (rp != null && rp.highlight > 0f && replay != null) drawGlow(canvas, item, rp.highlight, replay.accent, scale)
            when (item) {
                is RenderStroke -> {
                    val shown = replay?.partial?.get(id)?.let(item::along) ?: item
                    drawStroke(canvas, shown, c, id in hidden, highlighter, eraseLayer, scale, k)
                    if (rp != null && rp.highlight > 0f && replay != null) drawHighlight(canvas, shown, rp, replay.accent, scale)
                }
                is CanvasObject -> drawObject(canvas, item, c, scale, density)
            }
            if (faded >= 0) canvas.restoreToCount(faded)
            if (moved) canvas.restore()
        }
        if (saved >= 0) canvas.restoreToCount(saved)
    }

    /** A faint accent wash behind ink written in the last seconds (Follow, AUD-03). */
    private fun drawGlow(canvas: Canvas, item: Any, k: Float, accent: Int, scale: Float) {
        val p = paints.get()!!
        val pad = 4f
        val r = when (item) {
            is RenderStroke -> item.view.bbox.let { RectF(it.x - pad, it.y - pad, it.right + pad, it.bottom + pad) }
            is CanvasObject -> RectF(item.x - pad, item.y - pad, item.x + item.w + pad, item.y + item.h + pad)
            else -> return
        }
        p.fill.color = alpha(accent, 0.12f * k)
        canvas.drawRoundRect(r, 6f, 6f, p.fill)
    }

    /**
     * Ink being heard draws in the accent color, as strongly as [rp] says; highlighter ink gets
     * an accent outline instead, so text under it stays readable.
     */
    private fun drawHighlight(canvas: Canvas, r: RenderStroke, rp: org.inkstead.app.audio.ItemReplay, accent: Int, scale: Float) {
        val p = paints.get()!!
        if (rp.outline || r.highlighter) {
            p.line.color = alpha(accent, rp.highlight)
            p.line.strokeWidth = 1.5f / scale
            canvas.drawPath(r.path, p.line)
        } else {
            p.fill.color = alpha(accent, rp.highlight)
            canvas.drawPath(r.path, p.fill)
        }
    }

    /** A dotted line, or a faint wash, under each line of tappable ink (AUD-02). */
    fun drawTapMarks(canvas: Canvas, marks: TapMarksFrame, scale: Float, density: Float) {
        val p = paints.get()!!
        if (marks.glow) {
            p.fill.color = alpha(marks.accent, 0.08f)
            for (l in marks.lines) canvas.drawRoundRect(l.left - 4f, l.top - 3f, l.right + 4f, l.bottom + 3f, 6f, 6f, p.fill)
            return
        }
        val w = 1.6f * density / scale
        p.line.color = alpha(marks.accent, 0.5f)
        p.line.strokeWidth = w
        p.line.pathEffect = DashPathEffect(floatArrayOf(0.01f, w * 2.2f), 0f)
        for (l in marks.lines) {
            val y = l.bottom + 3f
            canvas.drawLine(l.left, y, l.right, y, p.line)
        }
        p.line.pathEffect = null
    }

    fun drawStroke(canvas: Canvas, r: RenderStroke, c: CanvasLayer, faded: Boolean, highlighter: Paint, eraseLayer: Boolean, scale: Float, opacity: Float = 1f) {
        val p = paints.get()!!
        val v = r.view
        var color = r.argb
        if (faded) color = alpha(color, 0.25f)
        if (opacity < 0.999f) color = alpha(color, opacity)
        // A closed shape's fill sits under its outline (PEN-19).
        if (v.fillOutline.size >= 6 && v.fillColor != null) {
            val fill = InkColor.toArgb(v.fillColor!!).let { if (r.eInk) org.inkstead.app.ink.EinkInk.tint(it) else it }
            p.fill.color = alpha(fill, (if (faded) 0.25f else 1f) * opacity)
            canvas.drawPath(SceneRenderer.pathOf(v.fillOutline), p.fill)
        }
        when (v.style.tool) {
            PenTool.Tape -> drawTape(canvas, r, color, v.id in c.openTape, scale)
            PenTool.SoftPaint -> {
                // A soft edge of about a fifth of the width, like the core's SoftPaint (PEN-28).
                val blur = (v.style.width * 0.2f * scale).coerceIn(0.5f, 24f) / scale
                p.soft.color = color
                p.soft.maskFilter = BlurMaskFilter(maxOf(0.1f, blur), BlurMaskFilter.Blur.NORMAL)
                canvas.drawPath(r.path, p.soft)
                p.soft.maskFilter = null
            }
            PenTool.Watercolor -> {
                // The watercolor's layers (PEN-34); its plain body until the core's paint is cached.
                val w = if (eraseLayer) null else WatercolorRenderer.paintOf(v)
                if (w != null) {
                    WatercolorRenderer.draw(canvas, r, w, scale, (if (faded) 0.25f else 1f) * opacity)
                } else {
                    p.fill.color = color
                    canvas.drawPath(r.path, p.fill)
                }
            }
            PenTool.Pencil -> {
                // The pencil's grain (pencil T3): the fill through the core's grain, cell by cell. A big
                // stroke in pieces along the grain's blocks; past 16 blocks a side plain, as the wet stroke was.
                val pieces = if (eraseLayer) null else org.inkstead.app.ink.PencilGrainShader.pieces(v.bbox)
                if (pieces == null) {
                    p.fill.color = color
                    canvas.drawPath(r.path, p.fill)
                } else {
                    p.grain.color = color
                    for (piece in pieces) {
                        val shader = org.inkstead.app.ink.PencilGrainShader.forStroke(v.id, piece)
                        val save = canvas.save()
                        if (pieces.size > 1) canvas.clipRect(piece.x, piece.y, piece.x + piece.width, piece.y + piece.height)
                        val paint = if (shader != null) p.grain else p.fill
                        paint.color = color
                        paint.shader = shader
                        canvas.drawPath(r.path, paint)
                        paint.shader = null
                        canvas.restoreToCount(save)
                    }
                }
            }
            else -> {
                val paint = if (r.highlighter && !eraseLayer) highlighter else p.fill
                paint.color = color
                canvas.drawPath(r.path, paint)
            }
        }
    }

    /** Tape (PEN-22): an opaque band with its pattern; open tape shows only a thin outline. */
    private fun drawTape(canvas: Canvas, r: RenderStroke, color: Int, open: Boolean, scale: Float) {
        val p = paints.get()!!
        if (open) {
            p.line.color = alpha(color, 0.6f)
            p.line.strokeWidth = 1.2f / scale
            p.line.pathEffect = DashPathEffect(floatArrayOf(4f / scale, 3f / scale), 0f)
            canvas.drawPath(r.path, p.line)
            p.line.pathEffect = null
            return
        }
        p.fill.color = color
        canvas.drawPath(r.path, p.fill)
        val pattern = r.view.pattern ?: "solid"
        if (pattern == "solid") return
        canvas.save()
        canvas.clipPath(r.path)
        val b = r.view.bbox
        p.line.color = 0x40FFFFFF
        p.line.strokeWidth = 1.2f
        val step = 6f
        when (pattern) {
            "stripes", "diagonal" -> {
                var x = b.x - b.height
                while (x < b.right) { canvas.drawLine(x, b.bottom, x + b.height, b.y, p.line); x += step }
            }
            "dots" -> {
                p.fill.color = 0x50FFFFFF
                var y = b.y + step / 2
                while (y < b.bottom) {
                    var x = b.x + step / 2
                    while (x < b.right) { canvas.drawCircle(x, y, 1f, p.fill); x += step }
                    y += step
                }
            }
            "grid" -> {
                var x = b.x
                while (x < b.right) { canvas.drawLine(x, b.y, x, b.bottom, p.line); x += step }
                var y = b.y
                while (y < b.bottom) { canvas.drawLine(b.x, y, b.right, y, p.line); y += step }
            }
        }
        canvas.restore()
    }

    fun drawObject(canvas: Canvas, o: CanvasObject, c: CanvasLayer, scale: Float, density: Float) {
        val m = runCatching { Json.obj(o.json) }.getOrDefault(emptyMap())
        if (m["type"] == "fill") {
            // Fill within lines (PEN-32): the core gives the outline where the fill is now.
            drawFill(canvas, o, m)
            if (o.locked) drawLockBadge(canvas, o, scale, density)
            return
        }
        val rotated = o.rot != 0f && o.kind != ObjectKind.Connector
        if (rotated) {
            canvas.save()
            canvas.rotate(o.rot, o.x + o.w / 2, o.y + o.h / 2)
        }
        when (o.kind) {
            ObjectKind.Text -> drawText(canvas, o, m)
            ObjectKind.Table -> drawTable(canvas, o)
            ObjectKind.Image, ObjectKind.Sticker -> drawImage(canvas, o, m, c)
            ObjectKind.Checkbox -> drawCheckbox(canvas, o, m)
            ObjectKind.Link, ObjectKind.LinkCard -> drawLink(canvas, o, m)
            ObjectKind.Frame -> drawFrame(canvas, o, m, scale)
            ObjectKind.Connector -> drawConnector(canvas, o, m)
            // Formulas and graphs (M5) come from the canvas API as unknown kinds.
            // Sticky notes (M12, PAG-26) too.
            ObjectKind.Unknown -> if (!MathPainter.draw(canvas, o, m, scale) && !StickyPainter.draw(canvas, o, scale, null) &&
                !VideoPainter.draw(canvas, o, c.images)
            ) {
                drawUnknown(canvas, o, scale)
            }
        }
        if (o.locked) drawLockBadge(canvas, o, scale, density)
        if (rotated) canvas.restore()
    }

    private fun styleOf(m: Map<String, Any?>): Map<String, Any?> = m["style"] as? Map<String, Any?> ?: emptyMap()

    private fun layoutFor(key: String, md: String, width: Float, size: Float, argb: Int, center: Boolean, bold: Boolean = false, font: String? = null): StaticLayout {
        synchronized(layouts) { layouts[key]?.let { return it } }
        val layout = textLayout(md, width, size, argb, center, bold, font)
        synchronized(layouts) { layouts[key] = layout }
        return layout
    }

    /** The layout of a text box's Markdown, [width] pt wide; each paragraph takes its own direction (Text T6). */
    internal fun textLayout(md: String, width: Float, size: Float, argb: Int, center: Boolean = false, bold: Boolean = false, font: String? = null): StaticLayout {
        val r = MdLite.render(md)
        val sb = SpannableStringBuilder(r.text)
        for (run in r.runs) {
            val span: Any = when (run.style) {
                MdLite.Style.Bold -> StyleSpan(Typeface.BOLD)
                MdLite.Style.Italic -> StyleSpan(Typeface.ITALIC)
                MdLite.Style.Strike, MdLite.Style.Checked -> StrikethroughSpan()
                MdLite.Style.Code -> TypefaceSpan("monospace")
                MdLite.Style.Link -> UnderlineSpan()
                MdLite.Style.H1 -> RelativeSizeSpan(1.6f)
                MdLite.Style.H2 -> RelativeSizeSpan(1.35f)
                MdLite.Style.H3 -> RelativeSizeSpan(1.15f)
            }
            sb.setSpan(span, run.start, run.end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            if (run.style == MdLite.Style.H1 || run.style == MdLite.Style.H2 || run.style == MdLite.Style.H3) {
                sb.setSpan(StyleSpan(Typeface.BOLD), run.start, run.end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
        }
        val tp = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = size
            color = argb
            typeface = if (font != null) Typeface.create(typefaceOf(font), if (bold) Typeface.BOLD else Typeface.NORMAL) else if (bold) Typeface.DEFAULT_BOLD else typeface
        }
        // Direction follows the first strong character of each paragraph (Arabic boxes run right to left).
        val layout = StaticLayout.Builder.obtain(sb, 0, sb.length, tp, maxOf(1, width.toInt()))
            .setAlignment(if (center) Layout.Alignment.ALIGN_CENTER else Layout.Alignment.ALIGN_NORMAL)
            .setTextDirection(android.text.TextDirectionHeuristics.FIRSTSTRONG_LTR)
            .setIncludePad(false)
            .build()
        return layout
    }

    private fun drawText(canvas: Canvas, o: CanvasObject, m: Map<String, Any?>) {
        val style = styleOf(m)
        val md = m.str("md").orEmpty()
        if (md.isEmpty()) return
        val size = style.num("size") ?: 14f
        val argb = style.str("color")?.let { InkColor.toArgb(it) } ?: 0xFF1A1A1A.toInt()
        val width = if (o.w > 0f) o.w else 240f
        val font = style.str("font")
        val layout = layoutFor("${o.id}|${md.hashCode()}|$width|$size|$argb|$font", md, width, size, argb, style.str("align") == "center", font = font)
        canvas.save()
        canvas.translate(o.x, o.y)
        layout.draw(canvas)
        canvas.restore()
    }

    private fun drawTable(canvas: Canvas, o: CanvasObject) {
        val p = paints.get()!!
        val t = runCatching { TableLayout.of(o) }.getOrNull() ?: return
        if (t.cols.isEmpty() || t.rows.isEmpty()) return
        canvas.save()
        canvas.translate(t.x, t.y)
        for (r in t.rows.indices) {
            for (col in t.cols.indices) {
                val cell = t.localRect(r, col)
                val key = t.key(r, col)
                val header = t.headerRow && t.rows[r].header
                val bg = t.cells[key]?.bg?.let { InkColor.toArgb(it) }
                    ?: if (header) 0x14000000 else if (t.banded && r % 2 == 1) 0x0A000000 else 0
                if (bg != 0) {
                    p.fill.color = bg
                    canvas.drawRect(cell.x, cell.y, cell.right, cell.bottom, p.fill)
                }
                val md = t.cells[key]?.md.orEmpty()
                if (md.isNotEmpty()) {
                    val layout = layoutFor("${o.id}|$key|${md.hashCode()}|${cell.width}", md, cell.width - 8f, 11f, 0xFF1A1A1A.toInt(), false, bold = header)
                    canvas.save()
                    canvas.translate(cell.x + 4f, cell.y + 4f)
                    canvas.clipRect(0f, 0f, cell.width - 8f, cell.height - 4f)
                    layout.draw(canvas)
                    canvas.restore()
                }
            }
        }
        p.line.color = 0xFF9AA5A8.toInt()
        p.line.strokeWidth = 0.75f
        if (t.borders != "none") {
            var y = 0f
            for (row in t.rows) { canvas.drawLine(0f, y, t.width, y, p.line); y += row.h }
            canvas.drawLine(0f, t.height, t.width, t.height, p.line)
            if (t.borders == "all") {
                var x = 0f
                for (col in t.cols) { canvas.drawLine(x, 0f, x, t.height, p.line); x += col.second }
                canvas.drawLine(t.width, 0f, t.width, t.height, p.line)
            }
        }
        canvas.restore()
    }

    private fun drawImage(canvas: Canvas, o: CanvasObject, m: Map<String, Any?>, c: CanvasLayer) {
        val p = paints.get()!!
        val src = m.str("src") ?: m.str("path")
        val dst = RectF(o.x, o.y, o.x + o.w, o.y + o.h)
        val ext = src?.substringAfterLast('.', "")?.lowercase()
        if (ext == "inkj" || ext == "svg") {
            val art = src.let { c.images?.art(it) }
            if (art != null) drawArtIn(canvas, art, dst) else {
                p.fill.color = 0x14000000
                canvas.drawRect(dst, p.fill)
            }
            return
        }
        val bmp = src?.let { c.images?.get(it) }
        if (bmp == null) {
            p.fill.color = 0x14000000
            canvas.drawRect(dst, p.fill)
            return
        }
        // The crop is [x, y, w, h] in fractions of the image (ink-format.md).
        val crop = (m["crop"] as? List<*>)?.mapNotNull { (it as? Number)?.toFloat() }?.takeIf { it.size == 4 }
        val srcRect = crop?.let { (cx, cy, cw, ch) ->
            android.graphics.Rect(
                (cx * bmp.width).toInt(),
                (cy * bmp.height).toInt(),
                ((cx + cw) * bmp.width).toInt(),
                ((cy + ch) * bmp.height).toInt(),
            )
        }
        p.image.alpha = (((m["opacity"] as? Number)?.toFloat() ?: 1f) * 255).toInt().coerceIn(0, 255)
        // The apps write flipH and flipV (Flip in the image menu); the core toggles "flip" when a
        // mirror transform hits the image, as iOS and the PDF export read it.
        val flipH = (m["flipH"] == true) != (m["flip"] == true)
        val flipV = m["flipV"] == true
        canvas.save()
        if (flipH || flipV) canvas.scale(if (flipH) -1f else 1f, if (flipV) -1f else 1f, dst.centerX(), dst.centerY())
        canvas.drawBitmap(bmp, srcRect, dst, p.image)
        canvas.restore()
    }

    private fun drawCheckbox(canvas: Canvas, o: CanvasObject, m: Map<String, Any?>) {
        val p = paints.get()!!
        val side = minOf(o.w.takeIf { it > 0 } ?: 18f, o.h.takeIf { it > 0 } ?: 18f)
        val r = RectF(o.x, o.y, o.x + side, o.y + side)
        p.line.color = 0xFF41494B.toInt()
        p.line.strokeWidth = 1.2f
        canvas.drawRoundRect(r, 3f, 3f, p.line)
        if (m["checked"] == true) {
            p.line.strokeWidth = 2f
            p.line.color = 0xFF00687A.toInt()
            val path = Path().apply {
                moveTo(r.left + side * 0.2f, r.top + side * 0.55f)
                lineTo(r.left + side * 0.42f, r.top + side * 0.78f)
                lineTo(r.left + side * 0.82f, r.top + side * 0.25f)
            }
            canvas.drawPath(path, p.line)
        }
        m.str("label")?.takeIf { it.isNotEmpty() }?.let { label ->
            p.text.reset(); p.text.isAntiAlias = true
            p.text.textSize = side * 0.8f
            p.text.color = 0xFF1A1A1A.toInt()
            canvas.drawText(label, r.right + 6f, r.bottom - side * 0.2f, p.text)
        }
    }

    private fun drawLink(canvas: Canvas, o: CanvasObject, m: Map<String, Any?>) {
        val p = paints.get()!!
        val r = RectF(o.x, o.y, o.x + o.w, o.y + o.h)
        p.fill.color = 0x1400687A
        canvas.drawRoundRect(r, 4f, 4f, p.fill)
        p.line.color = 0xFF00687A.toInt()
        p.line.strokeWidth = 1f
        canvas.drawLine(r.left, r.bottom, r.right, r.bottom, p.line)
        val label = m.str("label").orEmpty().ifEmpty { m.str("title").orEmpty() }
        if (label.isNotEmpty()) {
            p.text.reset(); p.text.isAntiAlias = true
            p.text.textSize = minOf(12f, o.h * 0.7f).coerceAtLeast(6f)
            p.text.color = 0xFF00687A.toInt()
            canvas.drawText(label, r.left + 4f, r.centerY() + p.text.textSize / 3, p.text)
        }
    }

    private fun drawFrame(canvas: Canvas, o: CanvasObject, m: Map<String, Any?>, scale: Float) {
        val p = paints.get()!!
        p.line.color = 0xFF9AA5A8.toInt()
        p.line.strokeWidth = 1.5f / scale
        canvas.drawRect(o.x, o.y, o.x + o.w, o.y + o.h, p.line)
        m.str("title")?.let { title ->
            p.text.reset(); p.text.isAntiAlias = true
            p.text.textSize = 13f / scale.coerceAtMost(1f)
            p.text.color = 0xFF41494B.toInt()
            canvas.drawText(title, o.x, o.y - 6f / scale, p.text)
        }
    }

    private fun drawConnector(canvas: Canvas, o: CanvasObject, m: Map<String, Any?>) {
        val p = paints.get()!!
        val xy = o.path
        if (xy.size < 4) return
        val style = styleOf(m)
        p.line.color = style.str("color")?.let { InkColor.toArgb(it) } ?: 0xFF1A1A1A.toInt()
        p.line.strokeWidth = style.num("width") ?: 1.2f
        if (o.pathIsOutline && xy.size >= 6) {
            // The core's path is the line and its heads as one polygon (nonzero fill), as iOS
            // draws it. Stroking it as a line drew both edges and a stray head at the start.
            p.fill.color = p.line.color
            canvas.drawPath(SceneRenderer.pathOf(xy).apply { fillType = Path.FillType.WINDING }, p.fill)
            drawConnectorLabel(canvas, m, xy, p)
            return
        }
        if (style.str("line") == "dashed") p.line.pathEffect = DashPathEffect(floatArrayOf(5f, 4f), 0f)
        canvas.drawPath(openPath(xy), p.line)
        p.line.pathEffect = null
        val heads = m.str("heads") ?: style.str("heads") ?: "end"
        if (heads == "end" || heads == "both") arrowHead(canvas, xy[xy.size - 4], xy[xy.size - 3], xy[xy.size - 2], xy[xy.size - 1], p)
        if (heads == "start" || heads == "both") arrowHead(canvas, xy[2], xy[3], xy[0], xy[1], p)
        drawConnectorLabel(canvas, m, xy, p)
    }

    private fun drawConnectorLabel(canvas: Canvas, m: Map<String, Any?>, xy: FloatArray, p: Paints) {
        m.str("label")?.takeIf { it.isNotEmpty() }?.let { label ->
            val mid = (xy.size / 2) and 1.inv()
            p.text.reset(); p.text.isAntiAlias = true
            p.text.textSize = 10f
            p.text.textAlign = Paint.Align.CENTER
            p.text.color = p.line.color
            canvas.drawText(label, xy[mid], xy[mid + 1] - 4f, p.text)
        }
    }

    private fun arrowHead(canvas: Canvas, fx: Float, fy: Float, tx: Float, ty: Float, p: Paints) {
        val a = atan2(ty - fy, tx - fx)
        val len = 8f
        val path = Path().apply {
            moveTo(tx, ty)
            lineTo(tx - len * cos(a - 0.45f), ty - len * sin(a - 0.45f))
            lineTo(tx - len * cos(a + 0.45f), ty - len * sin(a + 0.45f))
            close()
        }
        p.fill.color = p.line.color
        canvas.drawPath(path, p.fill)
    }

    /** An object kind from a newer version: a gray box, so it is seen and kept (compatibility). */
    private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }

    /** A fill object: its rings (nonzero rule) in its color and opacity, under the ink. */
    private fun drawFill(canvas: Canvas, o: CanvasObject, m: Map<String, Any?>) {
        val rings = org.inkstead.app.inktools.outlineRings(o.path)
        if (rings.isEmpty()) return
        val path = android.graphics.Path().apply { fillType = android.graphics.Path.FillType.WINDING }
        for (r in rings) {
            path.moveTo(r[0], r[1])
            var i = 2
            while (i + 1 < r.size) { path.lineTo(r[i], r[i + 1]); i += 2 }
            path.close()
        }
        val color = runCatching { android.graphics.Color.parseColor((m["color"] as? String)?.take(7) ?: "#FFD633") }.getOrDefault(0xFFFFD633.toInt()) // ink-content: the saved highlight's own color, yellow when the file has none
        val opacity = ((m["opacity"] as? Number)?.toFloat() ?: 0.6f).coerceIn(0f, 1f)
        fillPaint.color = color
        fillPaint.alpha = (opacity * 255).toInt()
        canvas.drawPath(path, fillPaint)
    }

    private fun drawUnknown(canvas: Canvas, o: CanvasObject, scale: Float) {
        val p = paints.get()!!
        val r = RectF(o.x, o.y, o.x + maxOf(o.w, 24f), o.y + maxOf(o.h, 24f))
        p.fill.color = 0x1A000000
        canvas.drawRect(r, p.fill)
        p.line.color = 0x66000000
        p.line.strokeWidth = 1f / scale
        p.line.pathEffect = DashPathEffect(floatArrayOf(4f / scale, 3f / scale), 0f)
        canvas.drawRect(r, p.line)
        p.line.pathEffect = null
    }

    private fun drawLockBadge(canvas: Canvas, o: CanvasObject, scale: Float, density: Float) {
        val p = paints.get()!!
        val r = 7f * density / scale
        val cx = o.x + o.w - r
        val cy = o.y + r
        p.fill.color = 0xE6FFFFFF.toInt()
        canvas.drawCircle(cx, cy, r, p.fill)
        p.line.color = 0xFF41494B.toInt()
        p.line.strokeWidth = 1.2f * density / scale
        canvas.drawRect(cx - r * 0.45f, cy - r * 0.05f, cx + r * 0.45f, cy + r * 0.5f, p.line)
        canvas.drawArc(cx - r * 0.3f, cy - r * 0.55f, cx + r * 0.3f, cy + r * 0.1f, 180f, 180f, false, p.line)
    }

    /** Calendar events over a planner page: light, read-only boxes (Q-PAG-13). */
    fun drawEvents(canvas: Canvas, events: List<EventBox>, accent: Int) {
        val p = paints.get()!!
        for (e in events) {
            val r = RectF(e.rect.x, e.rect.y, e.rect.right, e.rect.bottom)
            val base = if (e.event.color != 0) e.event.color else accent
            p.fill.color = alpha(base, 0.16f)
            canvas.drawRoundRect(r, 2f, 2f, p.fill)
            p.fill.color = base
            canvas.drawRect(r.left, r.top, r.left + 2f, r.bottom, p.fill)
            p.text.reset(); p.text.isAntiAlias = true
            p.text.textSize = minOf(9f, r.height() * 0.7f)
            p.text.color = 0xFF1A1A1A.toInt()
            canvas.save()
            canvas.clipRect(r)
            canvas.drawText(e.label, r.left + 4f, r.top + p.text.textSize + 1f, p.text)
            canvas.restore()
        }
    }

    /** Draws an overlay (guides, the wet tool preview) in page coordinates; px sizes stay on screen. */
    fun drawOverlay(canvas: Canvas, overlay: Overlay, scale: Float, density: Float, labelArgb: Int, labelBackArgb: Int) {
        if (overlay.isEmpty) return
        val p = paints.get()!!
        val px = density / scale
        for (item in overlay.items) when (item) {
            is OverlayItem.Line -> {
                val path = if (item.closed) SceneRenderer.pathOf(item.xy) else openPath(item.xy)
                if (item.fillArgb != 0) {
                    p.fill.color = item.fillArgb
                    canvas.drawPath(SceneRenderer.pathOf(item.xy), p.fill)
                }
                p.line.color = item.argb
                p.line.strokeWidth = if (item.widthPx > 0f) item.widthPx * px else maxOf(item.widthPt, 0.5f)
                if (item.dashed) p.line.pathEffect = DashPathEffect(floatArrayOf(6f * px, 4f * px), 0f)
                canvas.drawPath(path, p.line)
                p.line.pathEffect = null
            }
            is OverlayItem.Fill -> {
                p.fill.color = item.argb
                canvas.drawPath(SceneRenderer.pathOf(item.outline), p.fill)
            }
            is OverlayItem.Dot -> {
                if (item.glow) {
                    p.fill.color = alpha(item.argb, 0.25f)
                    canvas.drawCircle(item.x, item.y, item.radiusPx * 2.2f * px, p.fill)
                }
                if (item.ring) {
                    p.line.color = item.argb
                    p.line.strokeWidth = 1.5f * px
                    canvas.drawCircle(item.x, item.y, item.radiusPx * px, p.line)
                } else {
                    p.fill.color = item.argb
                    canvas.drawCircle(item.x, item.y, item.radiusPx * px, p.fill)
                }
            }
            is OverlayItem.Label -> {
                p.text.reset(); p.text.isAntiAlias = true
                p.text.textSize = 12f * px
                p.text.textAlign = Paint.Align.CENTER
                val w = p.text.measureText(item.text) + 12f * px
                val h = 18f * px
                p.fill.color = labelBackArgb
                canvas.drawRoundRect(item.x - w / 2, item.y - h / 2, item.x + w / 2, item.y + h / 2, h / 2, h / 2, p.fill)
                p.text.color = labelArgb
                canvas.drawText(item.text, item.x, item.y + 4f * px, p.text)
            }
            is OverlayItem.Band -> {
                val a = atan2(item.y2 - item.y1, item.x2 - item.x1)
                val nx = -sin(a) * item.widthPt / 2
                val ny = cos(a) * item.widthPt / 2
                val outline = floatArrayOf(item.x1 + nx, item.y1 + ny, item.x2 + nx, item.y2 + ny, item.x2 - nx, item.y2 - ny, item.x1 - nx, item.y1 - ny)
                p.fill.color = item.argb
                canvas.drawPath(SceneRenderer.pathOf(outline), p.fill)
            }
        }
    }

    fun drawPreview(canvas: Canvas, strokes: List<RenderStroke>, accent: Int) {
        val p = paints.get()!!
        p.fill.color = alpha(accent, 0.55f)
        for (r in strokes) canvas.drawPath(r.path, p.fill)
    }

    /** A new or edited object must re-layout; layouts key on the content, so this only trims memory. */
    fun trim() = synchronized(layouts) { layouts.clear() }

    /** The dry layer's M4 part, under the selection box. */
    fun RenderStroke.isTape() = view.style.tool == PenTool.Tape

    internal fun strokeOf(v: StrokeView, cache: MutableMap<StrokeView, RenderStroke>): RenderStroke = cache[v] ?: SceneRenderer.renderStroke(v)
}
