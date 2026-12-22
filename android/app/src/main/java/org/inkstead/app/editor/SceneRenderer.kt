// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.BlendMode
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.graphics.RenderNode
import org.inkstead.app.ink.Affine
import org.inkstead.app.ink.EinkInk
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.ink.Templates
import org.inkstead.app.ink.ViewTransform

/** Colors for the canvas, from the design tokens (ARGB). */
data class CanvasColors(
    val desk: Int,
    val page: Int,
    val pageEdge: Int,
    val templateLine: Int,
    val lasso: Int,
    val accent: Int,
    val handleFill: Int,
    /** The notebook reads right to left: lined paper has its margin on the right (PAG-03). */
    val rtl: Boolean = false,
) {
    /**
     * These colors on a page of [paperColor] (`#RRGGBBAA`, empty for white): light paper colors
     * show on light pages, dark paper is dark with light lines in every theme (flow 2, Templates A1).
     * In e-ink mode ([eInk]) every paper is the theme's white, as its ink is black (UI-10).
     */
    fun onPaper(paperColor: String, eInk: Boolean = false): CanvasColors {
        if (paperColor.isEmpty() || eInk) return this
        if (org.inkstead.app.ink.PaperColors.isDark(paperColor)) {
            return copy(page = org.inkstead.app.ink.PaperColors.argb(paperColor), templateLine = org.inkstead.app.ink.PaperColors.lineArgb())
        }
        val r = (page shr 16) and 0xFF
        val g = (page shr 8) and 0xFF
        val b = page and 0xFF
        val lightPage = 0.2126 * r + 0.7152 * g + 0.0722 * b > 128
        return if (lightPage) copy(page = org.inkstead.app.ink.PaperColors.argb(paperColor)) else this
    }
}

/**
 * How the page looks at a moment of playback (AUD-03): per item visibility, opacity and
 * highlight from the core, and the outlines of strokes drawn only up to that moment.
 */
class ReplayFrame(
    val items: Map<String, org.inkstead.app.audio.ItemReplay>,
    val partial: Map<String, Path> = emptyMap(),
    val accent: Int,
)

/** The mark under stamped ink while the player is open (AUD-02), page pt. */
class TapMarksFrame(val lines: List<org.inkstead.app.audio.TapLines.Line>, val glow: Boolean, val accent: Int)

/**
 * A committed stroke with its outline already turned into a Path (page coordinates). [argb] is the
 * color it is drawn in; with [eInk] that is already e-ink mode's black or gray (EinkInk), and the
 * stroke's other colors (a shape's fill, watercolor) follow when drawn.
 */
class RenderStroke(val view: StrokeView, val path: Path, val argb: Int, val highlighter: Boolean, val eInk: Boolean = false) {
    /** The same stroke along [path], such as the part written up to a moment of playback. */
    fun along(path: Path) = RenderStroke(view, path, argb, highlighter, eInk)
}

/**
 * The page's template, art and ink recorded once (page coordinates) and drawn again for every
 * frame that only scrolls or zooms (#202). Shared by the snapshots that differ only in their
 * transform; [scale] is the zoom it is recorded at (hairlines and handles follow it).
 */
class DryContent(val scale: Float) {
    /** Recorded by the first frame that draws it (the render thread, or the main thread without the front buffer). */
    @Volatile internal var node: RenderNode? = null
}

/**
 * Everything the dry layer needs for one frame. Built once and not changed after, so the render
 * thread can read it while the main thread prepares the next one; only [content]'s recording is
 * filled in when it is first drawn. A scroll or zoom makes a [copy] with a new [transform] that
 * keeps [content].
 */
data class DrySnapshot(
    val transform: ViewTransform,
    val pageWidth: Float,
    val pageHeight: Float,
    val pattern: Templates.Pattern,
    val strokes: List<RenderStroke>,
    val colors: CanvasColors,
    /** Strokes the whole-stroke eraser is about to take; drawn faded. */
    val hidden: Set<String> = emptySet(),
    /** The selection while it is dragged, drawn with [moving] applied. */
    val movingIds: Set<String> = emptySet(),
    val moving: Affine = Affine.Identity,
    /** The precise eraser's path so far, cut out of the ink as a preview. */
    val eraseTrail: Path? = null,
    val eraseWidth: Float = 0f,
    /** Selection box in page coordinates, with handles. */
    val selection: InkRect? = null,
    val density: Float = 1f,
    /**
     * Drawn on the paper, under the template and the ink, in page coordinates: a PDF page and
     * its highlights (DOC-02). Must only read state that does not change after it was made.
     */
    val backdrop: ((Canvas) -> Unit)? = null,
    /** The M4 canvas (layers, objects, tape, guides); null draws [strokes] as in M1. */
    val canvas: CanvasLayer? = null,
    /** Playback with a replay mode (AUD-03); null draws the page as it is. */
    val replay: ReplayFrame? = null,
    val tapMarks: TapMarksFrame? = null,
    /** The pages around this one in the page flow (PAG-09), as pictures. */
    val flowPictures: List<FlowPicture> = emptyList(),
    val content: DryContent = DryContent(transform.scale),
)

/** The wet layer: the stroke being written, a lasso loop or the eraser circle, in page coordinates. */
class WetFrame(
    val transform: ViewTransform,
    val ink: Path? = null,
    val inkArgb: Int = Color.BLACK,
    /** The pencil's grain for [ink] (pencil T3); null fills it plainly. */
    val inkGrain: org.inkstead.app.ink.WetPencilGrain? = null,
    val lassoLoop: Path? = null,
    val eraserX: Float = Float.NaN,
    val eraserY: Float = Float.NaN,
    val eraserRadius: Float = 0f,
    val colors: CanvasColors? = null,
    val density: Float = 1f,
    /** What the M4 tools draw while the pen moves (a held shape, tape, the laser, the hover tip). */
    val overlay: org.inkstead.app.canvas.Overlay? = null,
    /** The circle at [eraserX], [eraserY] is dashed: the brush ring while filling (PEN-32). */
    val ringDashed: Boolean = false,
)

/**
 * How a highlight meets the page (Highlighter T3): multiplied on a light page, so the ink under it
 * stays dark, and screened on a dark page, so it stays visible there.
 */
object HighlightBlend {
    /** Whether the page of [pageArgb] is dark: its luminance is under half. */
    fun screens(pageArgb: Int): Boolean {
        val r = (pageArgb shr 16) and 0xFF
        val g = (pageArgb shr 8) and 0xFF
        val b = pageArgb and 0xFF
        return 0.2126 * r + 0.7152 * g + 0.0722 * b < 128
    }
}

/** Draws snapshots onto any Canvas: the front-buffered layers or a plain surface. */
object SceneRenderer {

    fun pathOf(outline: FloatArray): Path {
        // The core's outlines are filled with the nonzero rule.
        val path = Path().apply { fillType = Path.FillType.WINDING }
        if (outline.size < 2) return path
        path.moveTo(outline[0], outline[1])
        var i = 2
        while (i + 1 < outline.size) {
            path.lineTo(outline[i], outline[i + 1])
            i += 2
        }
        path.close()
        return path
    }

    /** Stroke color with the core's display opacity folded into the alpha. */
    fun argbOf(view: StrokeView): Int {
        val c = InkColor.toArgb(view.style.color)
        val alpha = (((c ushr 24) and 0xFF) * view.opacity.coerceIn(0f, 1f)).toInt()
        return (alpha shl 24) or (c and 0xFFFFFF)
    }

    /** [view] ready to draw; in e-ink mode ([eInk]) in black or gray, its stored color untouched. */
    fun renderStroke(view: StrokeView, eInk: Boolean = false) = RenderStroke(
        view,
        pathOf(view.outline),
        argbOf(view).let { if (eInk) EinkInk.stroke(it, view.style.tool) else it },
        view.style.tool == PenTool.Highlighter,
        eInk,
    )

    private val scratchMatrix = ThreadLocal.withInitial { Matrix() }

    private fun Canvas.applyTransform(t: ViewTransform) {
        val m = scratchMatrix.get()!!
        val turn = t.turn
        if (turn != null && turn.isTurned) {
            // A turned page (PAG-28): the page is drawn through its turn, then the view.
            val a = t.pageToScreen
            m.setValues(floatArrayOf(a.a, a.c, a.tx, a.b, a.d, a.ty, 0f, 0f, 1f))
        } else {
            m.setScale(t.scale, t.scale)
            m.postTranslate(t.offsetX, t.offsetY)
        }
        concat(m)
    }

    private fun Affine.toMatrix(): Matrix = Matrix().apply {
        setValues(floatArrayOf(a, c, tx, b, d, ty, 0f, 0f, 1f))
    }

    // Paints are per thread: the render thread and the fallback path never share one.
    private class Paints {
        val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
        val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
        val bitmap = Paint(Paint.FILTER_BITMAP_FLAG)
        val clear = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
            xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR)
        }
        val highlighter = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            blendMode = BlendMode.MULTIPLY
        }
        val dash = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    }

    private val paints = ThreadLocal.withInitial { Paints() }

    fun drawDry(canvas: Canvas, s: DrySnapshot) {
        val p = paints.get()!!
        canvas.drawColor(s.colors.desk, PorterDuff.Mode.SRC)
        canvas.save()
        // The pages around a turned page are not turned: they are drawn first, then the live page
        // through its turn (PAG-28).
        val turn = s.transform.turn?.takeIf { it.isTurned }
        canvas.applyTransform(if (turn != null) s.transform.copy(turn = null) else s.transform)

        // Paper, hairline edge and template. A whiteboard is all paper, with a dot grid (PAG-13).
        val cv = s.canvas
        if (cv != null && cv.whiteboard) {
            canvas.drawColor(s.colors.page)
            val t = s.transform
            val step = org.inkstead.app.canvas.WhiteboardMath.dotSpacing(t.scale)
            CanvasPainter.drawBoardDots(canvas, t.toPageX(0f), t.toPageY(0f), t.toPageX(viewWidthOf(canvas)), t.toPageY(viewHeightOf(canvas)), step, 1.2f / t.scale, s.colors.templateLine)
        } else {
            // The pages around this one (PAG-09): their pictures, or their paper until drawn.
            for (pic in s.flowPictures) {
                val r = RectF(pic.rect.x, pic.rect.y, pic.rect.right, pic.rect.bottom)
                p.fill.color = pic.paper
                canvas.drawRect(r, p.fill)
                pic.bitmap?.let { canvas.drawBitmap(it, null, r, p.bitmap) }
                p.line.color = s.colors.pageEdge
                p.line.strokeWidth = 1f / s.transform.scale
                canvas.drawRect(r, p.line)
            }
            if (turn != null) {
                val v = turn.toView
                canvas.concat(Matrix().apply { setValues(floatArrayOf(v.a, v.c, v.tx, v.b, v.d, v.ty, 0f, 0f, 1f)) })
            }
            p.fill.color = s.colors.page
            canvas.drawRect(0f, 0f, s.pageWidth, s.pageHeight, p.fill)
            p.line.color = s.colors.pageEdge
            p.line.strokeWidth = 1f / s.transform.scale
            canvas.drawRect(0f, 0f, s.pageWidth, s.pageHeight, p.line)
            s.backdrop?.invoke(canvas)
        }
        // Template, art and ink: recorded once and drawn again while the page only scrolls or
        // zooms; drawn directly while it changes under the pen (erasing, dragging, replay).
        val recordable = canvas.isHardwareAccelerated && s.eraseTrail == null && s.movingIds.isEmpty() && s.replay == null
        if (recordable) {
            // The recording covers the page, or the whole board (around the origin): text is
            // laid out only within the clip it is recorded with.
            val board = cv != null && cv.whiteboard
            val reach = if (board) BOARD_REACH else 0
            // A page that fits a texture is kept as one, in screen pixels at the zoom it was
            // recorded at: a frame that only scrolls draws that texture instead of every stroke
            // again (#180), and a pinch scales it until the zoom ends (#181).
            // With a margin around the page for strokes that run past its edge.
            val k = s.content.scale
            val margin = kotlin.math.ceil(LAYER_MARGIN_PT * k).toInt()
            val texW = kotlin.math.ceil(s.pageWidth * k).toInt() + 2 * margin + 1
            val texH = kotlin.math.ceil(s.pageHeight * k).toInt() + 2 * margin + 1
            // Highlighter ink blends with what is under it, so the texture holds the paper too;
            // a page drawn over a PDF (DOC-02) or turned (PAG-28) keeps drawing its strokes.
            val layer = !board && turn == null && s.backdrop == null && texW <= MAX_LAYER_SIDE && texH <= MAX_LAYER_SIDE && texW.toLong() * texH <= MAX_LAYER_PIXELS
            val node = s.content.node ?: RenderNode("page").also { node ->
                val w = if (board) 2 * BOARD_REACH else if (layer) texW else kotlin.math.ceil(s.pageWidth).toInt() + 1
                val h = if (board) 2 * BOARD_REACH else if (layer) texH else kotlin.math.ceil(s.pageHeight).toInt() + 1
                node.setPosition(0, 0, w, h)
                node.clipToBounds = layer
                val recording = node.beginRecording()
                try {
                    recording.translate(reach.toFloat(), reach.toFloat())
                    if (layer) {
                        recording.translate(margin.toFloat(), margin.toFloat())
                        recording.scale(k, k)
                        p.fill.color = s.colors.page
                        recording.drawRect(0f, 0f, s.pageWidth, s.pageHeight, p.fill)
                    }
                    drawContent(recording, s, p, s.content.scale)
                } finally {
                    node.endRecording()
                }
                node.setUseCompositingLayer(layer, null)
                s.content.node = node
            }
            canvas.save()
            if (layer) {
                // Back to screen pixels, on whole pixels so the texture is drawn 1:1 and sharp.
                val t = s.transform
                canvas.scale(1f / t.scale, 1f / t.scale)
                canvas.translate(kotlin.math.round(t.offsetX) - t.offsetX, kotlin.math.round(t.offsetY) - t.offsetY)
                if (t.scale != k) canvas.scale(t.scale / k, t.scale / k)
                canvas.translate(-margin.toFloat(), -margin.toFloat())
            } else {
                canvas.translate(-reach.toFloat(), -reach.toFloat())
            }
            canvas.drawRenderNode(node)
            canvas.restore()
            if (layer) {
                // The texture's paper covers half of the page's hairline edge.
                p.line.color = s.colors.pageEdge
                p.line.strokeWidth = 1f / s.transform.scale
                canvas.drawRect(0f, 0f, s.pageWidth, s.pageHeight, p.line)
            }
        } else {
            drawContent(canvas, s, p, s.transform.scale)
        }
        val movingMatrix = if (s.movingIds.isNotEmpty()) s.moving.toMatrix() else null

        s.tapMarks?.let { CanvasPainter.drawTapMarks(canvas, it, s.transform.scale, s.density) }

        if (cv != null) {
            CanvasPainter.drawEvents(canvas, cv.events, s.colors.accent)
            CanvasPainter.drawPreview(canvas, cv.preview, s.colors.accent)
            CanvasPainter.drawOverlay(canvas, cv.guides, s.transform.scale, s.density, cv.labelArgb, cv.labelBackArgb)
        }

        // Selection box and corner handles.
        s.selection?.let { box ->
            val shown = if (movingMatrix != null) s.moving.mapRect(box) else box
            val pad = SELECTION_PADDING_DP * s.density / s.transform.scale
            val r = RectF(shown.x - pad, shown.y - pad, shown.right + pad, shown.bottom + pad)
            p.dash.color = s.colors.accent
            p.dash.strokeWidth = 1.5f * s.density / s.transform.scale
            val dashLen = 6f * s.density / s.transform.scale
            p.dash.pathEffect = DashPathEffect(floatArrayOf(dashLen, dashLen * 0.8f), 0f)
            canvas.drawRect(r, p.dash)
            p.dash.pathEffect = null
            val hr = HANDLE_RADIUS_DP * s.density / s.transform.scale
            // The rotation handle sits above the box on a short stem (PEN-13, M4).
            val rx = r.centerX()
            val ry = r.top - ROTATE_HANDLE_OFFSET_DP * s.density / s.transform.scale
            canvas.drawLine(rx, r.top, rx, ry, p.dash)
            for ((hx, hy) in listOf(r.left to r.top, r.right to r.top, r.left to r.bottom, r.right to r.bottom, rx to ry)) {
                p.fill.color = s.colors.handleFill
                canvas.drawCircle(hx, hy, hr, p.fill)
                canvas.drawCircle(hx, hy, hr, p.dash)
            }
        }
        canvas.restore()
    }

    /** The template, art and ink, in page coordinates. */
    private fun drawContent(canvas: Canvas, s: DrySnapshot, p: Paints, scale: Float) {
        p.highlighter.blendMode = if (HighlightBlend.screens(s.colors.page)) BlendMode.SCREEN else BlendMode.MULTIPLY
        val cv = s.canvas
        if (cv == null || !cv.whiteboard) drawPattern(canvas, s.pattern, s.colors.templateLine, p)
        cv?.art?.let { CanvasPainter.drawArt(canvas, it) }

        // Ink. The precise eraser preview cuts its path out of a separate layer.
        val layer = if (s.eraseTrail != null) canvas.saveLayer(0f, 0f, s.pageWidth, s.pageHeight, null) else -1
        val movingMatrix = if (s.movingIds.isNotEmpty()) s.moving.toMatrix() else null
        if (cv != null) {
            for (l in cv.layers) {
                CanvasPainter.drawLayer(canvas, l, cv, scale, s.density, s.hidden, s.movingIds, movingMatrix, p.highlighter, layer >= 0, s.replay)
            }
        }
        if (cv == null) for (stroke in s.strokes) {
            val rp = s.replay?.items?.get(stroke.view.id)
            if (rp != null && !rp.visible) continue
            val r = s.replay?.partial?.get(stroke.view.id)?.let(stroke::along) ?: stroke
            val paint = if (r.highlighter && layer < 0) p.highlighter else p.fill
            var color = r.argb
            if (rp != null && rp.opacity < 0.999f) color = ((((color ushr 24) * rp.opacity).toInt()) shl 24) or (color and 0xFFFFFF)
            if (r.view.id in s.hidden) color = (((color ushr 24) / 4) shl 24) or (color and 0xFFFFFF)
            paint.color = color
            if (movingMatrix != null && r.view.id in s.movingIds) {
                canvas.save()
                canvas.concat(movingMatrix)
                canvas.drawPath(r.path, paint)
                canvas.restore()
            } else {
                canvas.drawPath(r.path, paint)
            }
        }
        if (layer >= 0) {
            p.clear.strokeWidth = s.eraseWidth
            canvas.drawPath(s.eraseTrail!!, p.clear)
            canvas.restoreToCount(layer)
        }
    }

    private fun drawPattern(canvas: Canvas, pattern: Templates.Pattern, color: Int, p: Paints) {
        if (pattern.isEmpty) return
        p.line.color = color
        p.line.strokeWidth = Templates.LINE_WIDTH
        for (l in pattern.lines) canvas.drawLine(l.x1, l.y1, l.x2, l.y2, p.line)
        if (pattern.dots.isNotEmpty()) {
            p.fill.color = color
            for ((x, y) in pattern.dots) canvas.drawCircle(x, y, pattern.dotRadius, p.fill)
        }
    }

    fun drawWet(canvas: Canvas, w: WetFrame) {
        val p = paints.get()!!
        canvas.drawColor(Color.TRANSPARENT, PorterDuff.Mode.CLEAR)
        canvas.save()
        canvas.applyTransform(w.transform)
        w.ink?.let {
            // One fill for the whole outline, so a translucent highlight never darkens where it
            // crosses itself (PEN-02, PEN-07); the pencil through its grain (pencil T3).
            val grain = w.inkGrain
            if (grain != null) {
                grain.draw(canvas, it, w.inkArgb)
            } else {
                p.fill.color = w.inkArgb
                canvas.drawPath(it, p.fill)
            }
        }
        val colors = w.colors
        if (w.lassoLoop != null && colors != null) {
            p.dash.color = colors.lasso
            p.dash.strokeWidth = 1.5f * w.density / w.transform.scale
            val dashLen = 6f * w.density / w.transform.scale
            p.dash.pathEffect = DashPathEffect(floatArrayOf(dashLen, dashLen * 0.8f), 0f)
            canvas.drawPath(w.lassoLoop, p.dash)
            p.dash.pathEffect = null
        }
        if (!w.eraserX.isNaN() && colors != null) {
            p.dash.color = colors.accent
            p.dash.strokeWidth = 1.5f * w.density / w.transform.scale
            if (w.ringDashed) {
                val dashLen = 4f * w.density / w.transform.scale
                p.dash.pathEffect = DashPathEffect(floatArrayOf(dashLen, dashLen), 0f)
            }
            canvas.drawCircle(w.eraserX, w.eraserY, w.eraserRadius, p.dash)
            p.dash.pathEffect = null
        }
        w.overlay?.let { CanvasPainter.drawOverlay(canvas, it, w.transform.scale, w.density, 0xFF1A1A1A.toInt(), 0xF2FFFFFF.toInt()) }
        canvas.restore()
    }

    // The canvas has the transform applied; its own size is still in pixels.
    private fun viewWidthOf(canvas: Canvas): Float = canvas.width.toFloat()
    private fun viewHeightOf(canvas: Canvas): Float = canvas.height.toFloat()

    const val HANDLE_RADIUS_DP = 7f

    /** Distance from the selection box's top edge to the rotation handle. */
    const val ROTATE_HANDLE_OFFSET_DP = 28f
    const val SELECTION_PADDING_DP = 8f

    /** How far a whiteboard's recording reaches from the origin, pt (the core allows ±500,000). */
    private const val BOARD_REACH = 1 shl 19

    /** The largest page texture: within every GPU's texture size, and at most 48 MB. */
    private const val MAX_LAYER_SIDE = 4096
    private const val MAX_LAYER_PIXELS = 12L * 1024 * 1024

    /** Room around the page in its texture, pt. */
    private const val LAYER_MARGIN_PT = 48f
}
