// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.Geometry
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.MirrorMath
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.PenStyle
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.RulerPose
import org.inkstead.app.ink.ShapeFit
import org.inkstead.app.ink.StrokeInput
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

/**
 * What the pen does with the M4 tools, without any Android code. The surface view feeds it page
 * points and draws the [Overlay] it returns on the wet layer; pen-up runs the edit through the
 * [CanvasController]. Ink strokes pass through [inkMove] and [inkUp] for hold-to-snap, ruled
 * lines, mirror previews and drawn check marks.
 *
 * [accent] is the selection color (ARGB); [scale] is screen pixels per page pt, so handles and
 * labels keep their size on screen.
 */
class CanvasGestures(private val canvas: CanvasController) {
    var accent: Int = 0xFF00687A.toInt()
    var scale: Float = 1f

    private val editor get() = canvas.editor
    private val geometry get() = editor.canvas?.geometry

    // Tools that the gestures handle from pen-down to pen-up.
    fun handles(tool: EditorTool): Boolean = tool in OWN_TOOLS && canvas.isAvailable

    private var tool: EditorTool? = null
    private var x0 = 0f
    private var y0 = 0f
    private var x1 = 0f
    private var y1 = 0f
    private var moved = false
    private var startMs = 0L
    private val points = ArrayList<InkPoint>()

    // Connector drags start on an anchor (PAG-21).
    private var fromObject: String? = null
    private var fromAnchor = ""

    val laser = LaserTrail()

    /**
     * The second behavior a held finger gives the shape tool (PEN-31): `keepProportions`,
     * `fromCenter` or `nothing`. The surface view sets it while the finger is held; it stays until
     * pen-up, and pen-down starts without it.
     */
    var shapeBehavior: String = org.inkstead.app.inktools.FingerModifiers.NOTHING

    /** A tap on an object with the Text tool, or tap to type: the box to open for typing. */
    var onEditText: (String) -> Unit = {}

    // Tool gestures

    fun down(tool: EditorTool, x: Float, y: Float, tMs: Long): Overlay {
        this.tool = tool
        x0 = x; y0 = y; x1 = x; y1 = y
        moved = false
        points.clear()
        startMs = tMs
        points += InkPoint(x, y, 0.5f, Float.NaN, Float.NaN, 0)
        fromObject = null
        shapeBehavior = org.inkstead.app.inktools.FingerModifiers.NOTHING
        if (tool == EditorTool.Shapes && canvas.state.shapeKind == "connector") {
            nearestAnchor(x, y)?.let { (id, a) -> fromObject = id; fromAnchor = a.name; x0 = a.x; y0 = a.y }
        }
        if (tool == EditorTool.Laser) {
            laser.fadeMs = canvas.state.prefs.laserFadeMs
            laser.trail = canvas.state.prefs.laserTrail
            laser.add(x, y, tMs)
        }
        return preview(tMs)
    }

    fun move(x: Float, y: Float, tMs: Long): Overlay {
        x1 = x; y1 = y
        if (!moved && hypot(x - x0, y - y0) * scale > TAP_SLOP_PX) moved = true
        points += InkPoint(x, y, 0.5f, Float.NaN, Float.NaN, (tMs - startMs).toInt())
        if (tool == EditorTool.Laser) laser.add(x, y, tMs)
        return preview(tMs)
    }

    /** Finishes the gesture and makes the edit; returns what stays on the wet layer (the laser). */
    fun up(x: Float, y: Float, tMs: Long): Overlay {
        x1 = x; y1 = y
        val t = tool
        tool = null
        when (t) {
            EditorTool.Shapes -> finishShape()
            EditorTool.Tape -> finishTape()
            EditorTool.Laser -> {
                laser.lift(tMs)
                return laserOverlay(tMs)
            }
            EditorTool.Measure -> canvas.measureAt(x, y, TOUCH_PX / scale)
            EditorTool.Space -> if (moved) canvas.insertSpace(y0, y1 - y0)
            EditorTool.Text -> tapText(x, y)
            else -> Unit
        }
        points.clear()
        return Overlay.Empty
    }

    fun cancel() {
        tool = null
        points.clear()
        shapeBehavior = org.inkstead.app.inktools.FingerModifiers.NOTHING
    }

    /** The preview again, after [shapeBehavior] changed while the pen is down. */
    fun refresh(nowMs: Long): Overlay = if (tool == null) Overlay.Empty else preview(nowMs)

    /** The page under the laser is dark: it draws in a lighter tint (Laser T7). */
    var darkPage = false

    private val laserColor: Int get() = LaserLook.tint(InkColor.toArgb(canvas.state.prefs.laserColor), darkPage)

    /**
     * The dot under a hovering pen at ([x], [y]), without a trail (Laser T5): a preview, never a
     * mark. Empty while the laser draws or its trail still fades.
     */
    fun laserHover(x: Float, y: Float, nowMs: Long): Overlay {
        if (tool != null || !laser.isEmpty(nowMs)) return Overlay.Empty
        return Overlay(listOf(OverlayItem.Dot(x, y, LASER_DOT_PX, laserColor, glow = true)))
    }

    /** The laser keeps fading after pen-up; the view asks for frames until this is empty. */
    fun laserOverlay(nowMs: Long): Overlay {
        val visible = laser.visible(nowMs)
        if (visible.isEmpty()) return Overlay.Empty
        val color = laserColor
        val items = ArrayList<OverlayItem>()
        var prev: LaserTrail.Point? = null
        for ((p, alpha) in visible) {
            if (p.x.isNaN()) { prev = null; continue }
            val a = ((color ushr 24) * alpha).toInt().coerceIn(0, 255)
            val argb = (a shl 24) or (color and 0xFFFFFF)
            prev?.let { q -> items += OverlayItem.Line(floatArrayOf(q.x, q.y, p.x, p.y), argb, widthPx = LASER_TRAIL_PX) }
            prev = p
        }
        visible.lastOrNull { !it.first.x.isNaN() }?.takeIf { it.second > 0.6f }?.let { (p, _) ->
            items += OverlayItem.Dot(p.x, p.y, LASER_DOT_PX, color, glow = true)
        }
        return Overlay(items)
    }

    private fun preview(nowMs: Long): Overlay = when (tool) {
        EditorTool.Shapes -> shapePreview()
        EditorTool.Tape -> tapePreview()
        EditorTool.Laser -> laserOverlay(nowMs)
        EditorTool.Space -> if (moved) spacePreview() else Overlay.Empty
        else -> Overlay.Empty
    }

    private fun dragRect(): InkRect =
        if (canvas.state.shapeKind in LINE_KINDS) plainRect(x0, y0, x1, y1) else shapeRect(x0, y0, x1, y1, shapeBehavior)

    private fun shapeFit(): ShapeFit? {
        val g = geometry ?: return null
        val kind = canvas.state.shapeKind
        return when {
            kind == "auto" -> if (points.size >= 2) g.recognizeShape(canvas.shapeStyle(), points, true) else null
            !moved -> null
            else -> g.panelShape(kind, dragRect())
        }
    }

    private fun shapePreview(): Overlay {
        val style = canvas.shapeStyle()
        val argb = InkColor.toArgb(style.color)
        if (canvas.state.shapeKind == "connector") {
            if (!moved) return Overlay.Empty
            val items = arrayListOf<OverlayItem>(OverlayItem.Line(floatArrayOf(x0, y0, x1, y1), argb, widthPt = style.width, dashed = true))
            nearestAnchor(x1, y1)?.let { (_, a) -> items += OverlayItem.Dot(a.x, a.y, ANCHOR_PX, accent, ring = true) }
            return Overlay(items)
        }
        if (canvas.state.shapeKind == "auto") {
            // The free drawing shows as wet ink until pen-up.
            val xy = FloatArray(points.size * 2).also { a -> points.forEachIndexed { i, p -> a[2 * i] = p.x; a[2 * i + 1] = p.y } }
            return Overlay(listOf(OverlayItem.Line(xy, argb, widthPt = style.width)))
        }
        val fit = shapeFit() ?: return Overlay.Empty
        return shapeOverlay(fit, style)
    }

    private fun shapeOverlay(fit: ShapeFit, style: PenStyle): Overlay {
        val argb = InkColor.toArgb(style.color)
        val fill = style.fill?.let { InkColor.toArgb(it) } ?: 0
        val closed = fit.outline.size >= 6 && fit.outline[0] == fit.outline[fit.outline.size - 2] && fit.outline[1] == fit.outline[fit.outline.size - 1]
        val items = arrayListOf<OverlayItem>(
            OverlayItem.Line(fit.outline, argb, widthPt = style.width, dashed = style.lineStyle != org.inkstead.app.ink.LineStyle.Solid, closed = closed, fillArgb = fill),
        )
        Geometry.boundsOf(fit.outline)?.let { b ->
            items += OverlayItem.Label(b.x + b.width / 2, b.bottom + LABEL_GAP_PX / scale, sizeLabel(b))
        }
        return Overlay(items, hidesInk = true)
    }

    private fun sizeLabel(b: InkRect): String {
        val p = canvas.state.prefs
        val unit = if (p.rulerUnit == "in") "in" else "cm"
        val w = RulerMath.formatLength(b.width, unit, p.rulerScale, p.easternDigits)
        val h = RulerMath.formatLength(b.height, unit, p.rulerScale, p.easternDigits)
        return "$w × $h"
    }

    private fun finishShape() {
        val page = editor.canvasPage ?: return
        if (editor.refuseLocked()) return
        val style = canvas.shapeStyle()
        if (canvas.state.shapeKind == "connector") {
            if (!moved) return
            val to = nearestAnchor(x1, y1)
            canvas.connect(fromObject, fromAnchor, x0, y0, to?.first, to?.second?.name.orEmpty(), to?.second?.x ?: x1, to?.second?.y ?: y1)
            return
        }
        val fit = shapeFit() ?: return
        try {
            editor.applyChange(page.addShape(style, fit))
        } catch (e: IllegalStateException) {
            canvas.notify(CanvasNotice.LayerLocked)
        }
    }

    /** The anchor nearest to a point, within reach, over all objects and shapes (PAG-21). */
    private fun nearestAnchor(x: Float, y: Float): Pair<String, org.inkstead.app.ink.Anchor>? {
        val page = editor.canvasPage ?: return null
        val reach = ANCHOR_REACH_PX / scale
        val near = InkRect(x - reach * 4, y - reach * 4, reach * 8, reach * 8)
        val candidates = runCatching { page.objectsIn(near).filter { it.kind != ObjectKind.Connector }.map { it.id } + page.strokesIn(near).filter { it.shape != null }.map { it.id } }
            .getOrDefault(emptyList())
        var best: Pair<String, org.inkstead.app.ink.Anchor>? = null
        var bestD = reach
        for (id in candidates) {
            for (a in runCatching { page.anchors(id) }.getOrDefault(emptyList())) {
                val d = hypot(a.x - x, a.y - y)
                if (d <= bestD) { bestD = d; best = id to a }
            }
        }
        return best
    }

    // Tape (PEN-22)

    private fun tapeEnd(): Pair<Float, Float> {
        if (!canvas.state.prefs.snapAngles) return x1 to y1
        val angle = Math.toDegrees(atan2((y1 - y0).toDouble(), (x1 - x0).toDouble())).toFloat()
        val snapped = geometry?.snapRulerAngle(angle) ?: angle
        if (snapped == angle) return x1 to y1
        val len = hypot(x1 - x0, y1 - y0)
        val r = Math.toRadians(snapped.toDouble())
        return (x0 + len * kotlin.math.cos(r).toFloat()) to (y0 + len * kotlin.math.sin(r).toFloat())
    }

    private fun tapePreview(): Overlay {
        if (!moved) return Overlay.Empty
        val p = canvas.state.prefs
        val (ex, ey) = if (p.tapeStraight) tapeEnd() else x1 to y1
        return Overlay(listOf(OverlayItem.Band(x0, y0, ex, ey, p.tapeWidth, InkColor.toArgb(p.tapeColor), p.tapePattern)))
    }

    private fun finishTape() {
        if (!moved) {
            // A tap on tape opens or closes it.
            editor.scene.tapeAt(x0, y0)?.let { canvas.toggleTape(it.id) }
            return
        }
        val p = canvas.state.prefs
        val (ex, ey) = if (p.tapeStraight) tapeEnd() else x1 to y1
        val pts = tapeStrip(points, p.tapeStraight, ex, ey)
        val page = editor.canvasPage ?: return
        if (editor.refuseLocked()) return
        val style = PenStyle(PenTool.Tape, p.tapeColor, p.tapeWidth, pattern = p.tapePattern)
        try {
            editor.applyChange(page.commit(style, pts, org.inkstead.app.ink.CommitOptions()).change)
        } catch (e: IllegalStateException) {
            canvas.notify(CanvasNotice.LayerLocked)
        }
    }

    // Space (PEN-25)

    private fun spacePreview(): Overlay {
        val w = editor.state.currentPage.width
        val dy = y1 - y0
        val items = arrayListOf<OverlayItem>(OverlayItem.Line(floatArrayOf(0f, y0, w, y0), accent, widthPx = 2f, dashed = true))
        if (dy > 0) {
            items += OverlayItem.Line(floatArrayOf(0f, y0, w, y0, w, y1, 0f, y1), accent, widthPx = 1f, closed = true, fillArgb = (accent and 0xFFFFFF) or 0x22000000)
        } else {
            items += OverlayItem.Line(floatArrayOf(0f, y1, w, y1), accent, widthPx = 1f, dashed = true)
        }
        items += OverlayItem.Label(w / 2, y1, RulerMath.formatLength(abs(dy), canvas.state.prefs.rulerUnit, 1f, canvas.state.prefs.easternDigits))
        return Overlay(items)
    }

    // Text (PAG-14, PAG-15)

    private fun tapText(x: Float, y: Float) {
        if (moved) {
            // A drag makes a box of that width, whose text wraps (Text T1).
            textBoxDrag(x0, y0, x1, y1)?.let { (left, width) -> canvas.addTextBox(left, y0, width = width)?.let { onEditText(it.id) } }
            return
        }
        val o = editor.scene.objectAt(x, y, TOUCH_PX / scale)
        if (o != null && (o.kind == ObjectKind.Text || o.kind == ObjectKind.Table)) {
            val cell = if (o.kind == ObjectKind.Table) {
                val t = TableLayout.of(o)
                t.cellAt(x, y)?.let { (r, c) -> t.key(r, c) }
            } else null
            canvas.startEditing(o.id, cell)
            onEditText(o.id)
            return
        }
        canvas.addTextBox(x, y)?.let { onEditText(it.id) }
    }

    // Ink strokes (PEN-18, PEN-21, PEN-29, LRN-01)

    private var held: ShapeFit? = null
    private var ruled = false

    val holding: Boolean get() = held != null

    /** Pen-down with a pen: starts the hold timer and checks for the ruler edge. */
    fun inkDown(x: Float, y: Float, tMs: Long) {
        held = null
        ruled = canvas.state.ruler?.let { RulerMath.nearEdge(it, x, y) } == true
    }

    /**
     * Each move while writing. Returns what to draw over (or instead of) the wet stroke: the held
     * shape following the pen, the ruled line, or the mirror images.
     */
    fun inkMove(pts: List<InkPoint>, liveOutline: FloatArray, style: PenStyle, nowMs: Long): Overlay? {
        val last = pts.lastOrNull() ?: return null
        held?.let { fit ->
            val adjusted = geometry?.adjustShape(fit, last.x, last.y) ?: fit
            held = adjusted
            return shapeOverlay(adjusted, style)
        }
        if (ruled) return rulerPreview(pts, style)
        return mirrorPreview(liveOutline, style)
    }

    /**
     * The stroke has rested long enough to become a shape (the core's hold-to-shape rule);
     * returns the shape, or null when the stroke doesn't become one.
     */
    fun inkHold(pts: List<InkPoint>, style: PenStyle): Overlay? {
        if (held != null || ruled || !canvas.isAvailable) return null
        if (style.tool == PenTool.Tape || style.tool == PenTool.SoftPaint || style.tool == PenTool.Brush) return null
        if (pts.size < 3) return null
        val fit = geometry?.recognizeShape(style, pts, false) ?: return null
        held = fit
        return shapeOverlay(fit, style)
    }

    /** Pen-up of a stroke: true when the gesture used it (a shape or a ticked checkbox). */
    fun inkUp(pts: List<InkPoint>, style: PenStyle): Boolean {
        val fit = held
        held = null
        ruled = false
        if (fit != null) {
            val page = editor.canvasPage ?: return false
            if (editor.refuseLocked()) return true
            return try {
                editor.applyChange(page.addShape(style, fit))
                true
            } catch (e: IllegalStateException) {
                canvas.notify(CanvasNotice.LayerLocked)
                true
            }
        }
        canvas.checkMarkTarget(pts)?.let { id ->
            canvas.toggleCheckbox(id)
            return true
        }
        return false
    }

    fun inkCancel() {
        held = null
        ruled = false
    }

    private fun rulerPreview(pts: List<InkPoint>, style: PenStyle): Overlay? {
        val pose = canvas.state.ruler ?: return null
        val (ax, ay) = RulerMath.project(pose, pts.first().x, pts.first().y)
        val (bx, by) = RulerMath.project(pose, pts.last().x, pts.last().y)
        val p = canvas.state.prefs
        val len = hypot(bx - ax, by - ay)
        return Overlay(
            listOf(
                OverlayItem.Line(floatArrayOf(ax, ay, bx, by), InkColor.toArgb(style.color), widthPt = style.width),
                OverlayItem.Label((ax + bx) / 2, (ay + by) / 2 - LABEL_GAP_PX / scale, RulerMath.formatLength(len, p.rulerUnit, p.rulerScale, p.easternDigits)),
            ),
            hidesInk = true,
        )
    }

    private fun mirrorPreview(outline: FloatArray, style: PenStyle): Overlay? {
        val axis = canvas.state.mirror ?: return null
        if (outline.isEmpty()) return null
        val argb = InkColor.toArgb(style.color)
        val items = MirrorMath.images(axis).map { m ->
            val o = FloatArray(outline.size)
            for (i in 0 until outline.size / 2) {
                o[2 * i] = m.mapX(outline[2 * i], outline[2 * i + 1])
                o[2 * i + 1] = m.mapY(outline[2 * i], outline[2 * i + 1])
            }
            OverlayItem.Fill(o, argb)
        }
        return Overlay(items)
    }

    // Tools on the page that stay put: ruler and mirror axis.

    /** The ruler, its ticks and its angle, drawn on the dry layer's overlay. */
    fun guides(): Overlay {
        val items = ArrayList<OverlayItem>()
        val p = canvas.state.prefs
        canvas.state.ruler?.let { pose ->
            items += OverlayItem.Line(RulerMath.outline(pose), 0xFF5A6B70.toInt(), widthPx = 1.5f, closed = true, fillArgb = 0x33D8E2E4)
            for (t in RulerMath.ticks(pose, p.rulerUnit, p.easternDigits)) {
                items += OverlayItem.Line(floatArrayOf(t.x1, t.y1, t.x2, t.y2), 0xFF41494B.toInt(), widthPx = 1f)
                t.label?.let { items += OverlayItem.Label(t.lx, t.ly, it) }
            }
            val (cx, cy) = RulerMath.center(pose)
            items += OverlayItem.Label(cx, cy, RulerMath.formatAngle(-pose.angleDeg, p.easternDigits))
        }
        canvas.state.mirror?.let { axis ->
            val w = editor.state.currentPage.width
            val h = editor.state.currentPage.height
            val color = (accent and 0xFFFFFF) or 0x99000000.toInt()
            if (axis.kind == "vertical" || axis.kind == "both" || axis.kind == "quad") items += OverlayItem.Line(floatArrayOf(axis.x, 0f, axis.x, h), color, widthPx = 1.5f, dashed = true)
            if (axis.kind == "horizontal" || axis.kind == "both" || axis.kind == "quad") items += OverlayItem.Line(floatArrayOf(0f, axis.y, w, axis.y), color, widthPx = 1.5f, dashed = true)
        }
        canvas.state.measurement?.let { m ->
            editor.state.selection?.bounds?.let { b -> items += OverlayItem.Label(b.x + b.width / 2, b.bottom + LABEL_GAP_PX / scale, m.label) }
        }
        return Overlay(items)
    }

    // Ruler dragging with fingers (PEN-21): one finger moves it, two fingers turn it.

    private var rulerStart: RulerPose? = null
    private var rulerAngle0 = 0f
    private var rulerFx = 0f
    private var rulerFy = 0f

    fun rulerHit(x: Float, y: Float): Boolean = canvas.state.ruler?.let { RulerMath.contains(it, x, y) } == true

    fun rulerDragStart(fingers: List<Pair<Float, Float>>) {
        rulerStart = canvas.state.ruler
        val (fx, fy) = centroid(fingers)
        rulerFx = fx; rulerFy = fy
        rulerAngle0 = if (fingers.size >= 2) angleOf(fingers) else 0f
    }

    /** Moves the ruler with the fingers; with the [visible] part of the page, 2 cm of it stays there (T7). */
    fun rulerDrag(fingers: List<Pair<Float, Float>>, visible: InkRect? = null) {
        val start = rulerStart ?: return
        val (fx, fy) = centroid(fingers)
        var pose = start.copy(x = start.x + fx - rulerFx, y = start.y + fy - rulerFy)
        if (fingers.size >= 2) {
            val (cx, cy) = RulerMath.center(pose)
            pose = RulerMath.rotate(pose, angleOf(fingers) - rulerAngle0, cx, cy)
        }
        val current = canvas.state.ruler
        if (visible != null && current != null) pose = RulerMath.limited(current, pose, visible)
        canvas.setRuler(pose)
    }

    /** Ends the drag; true when it snapped to a common angle, for a haptic tick. */
    fun rulerDragEnd(): Boolean {
        rulerStart = null
        val pose = canvas.state.ruler ?: return false
        val g = geometry ?: return false
        if (!canvas.state.prefs.snapAngles) return false
        val (snappedPose, snapped) = RulerMath.snapped(pose) { g.snapRulerAngle(it) }
        canvas.setRuler(snappedPose)
        return snapped
    }

    private fun centroid(f: List<Pair<Float, Float>>): Pair<Float, Float> =
        (f.sumOf { it.first.toDouble() } / f.size).toFloat() to (f.sumOf { it.second.toDouble() } / f.size).toFloat()

    private fun angleOf(f: List<Pair<Float, Float>>): Float =
        Math.toDegrees(atan2((f[1].second - f[0].second).toDouble(), (f[1].first - f[0].first).toDouble())).toFloat()

    companion object {
        /**
         * The box a drag with the text tool makes (Text T1, PAG-15): its left edge and its fixed
         * width, at least 60 pt; null for a drag shorter than 40 pt, which makes nothing. As on
         * the iPad.
         */
        fun textBoxDrag(x0: Float, y0: Float, x1: Float, y1: Float): Pair<Float, Float>? =
            if (hypot(x1 - x0, y1 - y0) <= TEXT_DRAG_PT) null else min(x0, x1) to max(60f, abs(x1 - x0))

        /** How far (page pt) the text tool must be dragged to make a fixed-width box. */
        const val TEXT_DRAG_PT = 40f

        /**
         * The points a tape strip keeps (Tape T5): a straight strip only where the pen went down
         * and its end ([ex], [ey]); freehand every point.
         */
        fun tapeStrip(points: List<InkPoint>, straight: Boolean, ex: Float, ey: Float): List<InkPoint> =
            if (straight && points.isNotEmpty()) {
                listOf(points.first(), InkPoint(ex, ey, 0.5f, Float.NaN, Float.NaN, points.last().tMs))
            } else {
                points.toList()
            }

        val OWN_TOOLS = setOf(EditorTool.Shapes, EditorTool.Tape, EditorTool.Laser, EditorTool.Measure, EditorTool.Space, EditorTool.Text)

        /** Panel shapes that run from where the pen went down to where it is; a held finger leaves them alone. */
        val LINE_KINDS = setOf("line", "arrow", "doubleArrow", "curvedArrow")

        private fun plainRect(x0: Float, y0: Float, x1: Float, y1: Float) = InkRect(min(x0, x1), min(y0, y1), abs(x1 - x0), abs(y1 - y0))

        /**
         * The box a panel shape is drawn in, from pen-down ([x0], [y0]) to the pen ([x1], [y1]), with
         * the held finger's behavior (PEN-31): `keepProportions` makes it square on the longer side,
         * towards the pen (circle, square); `fromCenter` grows it around the pen-down point.
         */
        fun shapeRect(x0: Float, y0: Float, x1: Float, y1: Float, behavior: String): InkRect = when (behavior) {
            org.inkstead.app.inktools.FingerModifiers.KEEP_PROPORTIONS -> {
                val side = max(abs(x1 - x0), abs(y1 - y0))
                InkRect(if (x1 < x0) x0 - side else x0, if (y1 < y0) y0 - side else y0, side, side)
            }
            org.inkstead.app.inktools.FingerModifiers.FROM_CENTER -> {
                val dx = abs(x1 - x0)
                val dy = abs(y1 - y0)
                InkRect(x0 - dx, y0 - dy, 2 * dx, 2 * dy)
            }
            else -> plainRect(x0, y0, x1, y1)
        }

        const val TAP_SLOP_PX = 10f
        const val TOUCH_PX = 16f
        const val ANCHOR_REACH_PX = 24f
        const val ANCHOR_PX = 6f
        const val LABEL_GAP_PX = 18f
        const val LASER_DOT_PX = 7f
        const val LASER_TRAIL_PX = 4f
    }
}
