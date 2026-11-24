// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Shape geometry for the stub core: a rough stand-in for the core's recognizer, good enough to
 * try the shape tools without the native library. Outlines are centre lines (`x0, y0, ...`),
 * closed shapes end where they start.
 */
object StubCanvasGeometry : CanvasGeometry {

    /** The 24 shapes of the shape panel (PEN-19), in panel order. */
    val panelKinds = listOf(
        "line", "arrow", "doubleArrow", "curvedArrow", "rectangle", "roundedRectangle", "square", "circle",
        "ellipse", "triangle", "rightTriangle", "diamond", "parallelogram", "trapezoid", "pentagon", "hexagon",
        "octagon", "star", "heart", "cloud", "speechBubble", "cylinder", "cube", "axes",
    )

    /** The panel's three groups (PEN-33), as the core has them (`shapes::PANEL_GROUPS`). */
    val panelGroups = listOf(
        ShapePanelGroup(
            "basic",
            listOf(
                "line", "arrow", "doubleArrow", "curvedArrow", "rectangle", "roundedRectangle", "square", "circle",
                "ellipse", "triangle", "rightTriangle", "diamond", "parallelogram", "trapezoid", "pentagon", "hexagon",
                "octagon", "star", "heart", "cloud", "cylinder", "cube",
            ),
        ),
        ShapePanelGroup("lines", listOf("polyline", "polygon", "curve", "arc", "sine", "axes")),
        ShapePanelGroup("marks", listOf("pie", "brace", "callout", "speechBubble")),
    )

    /** The shapes new in M12 (PEN-33). */
    val newKinds = listOf("polyline", "polygon", "curve", "arc", "sine", "pie", "brace", "callout")

    /** How near (pt) a tap must be to a point to close or finish a point-by-point shape, as the core. */
    const val POINT_HIT_PT = 22f

    /** Over this many points a point-by-point shape is thinned, as the core. */
    const val MAX_SHAPE_POINTS = 500

    override fun recognizeShape(style: PenStyle, points: List<InkPoint>, always: Boolean): ShapeFit? {
        if (points.size < 2) return null
        val xs = points.map { it.x }
        val ys = points.map { it.y }
        val box = InkRect(xs.min(), ys.min(), xs.max() - xs.min(), ys.max() - ys.min())
        // Small strokes are handwriting ("o"), not shapes (PEN-18), unless the shape tool asks.
        if (!always && max(box.width, box.height) < PenDefaults.mm(8f)) return null
        val first = points.first()
        val last = points.last()
        val chord = hypot(last.x - first.x, last.y - first.y)
        val length = StrokeInput.length(points)
        if (length <= 0f) return null
        // Nearly straight: a line. The highlighter only gets lines.
        val deviation = points.maxOf { Geometry.distanceToSegment(it.x, it.y, first.x, first.y, last.x, last.y) }
        if (chord > 0f && deviation < 0.06f * chord + 1f) {
            val (ex, ey) = snapEnd(first.x, first.y, last.x, last.y)
            return line(first.x, first.y, ex, ey, if (style.heads != "none") "arrow" else "line", style.heads)
        }
        if (style.tool == PenTool.Highlighter) return null
        val closed = chord < 0.2f * length
        if (!closed) return if (always) null else null
        // Closed: a circle or ellipse when points keep their distance to the centre, otherwise
        // a rectangle when they hug the box.
        val cx = box.x + box.width / 2
        val cy = box.y + box.height / 2
        val rx = box.width / 2
        val ry = box.height / 2
        if (rx <= 0f || ry <= 0f) return null
        val ellipseError = points.map { abs(hypot((it.x - cx) / rx, (it.y - cy) / ry) - 1f) }.average()
        val boxError = points.map { p ->
            min(min(abs(p.x - box.x), abs(p.x - box.right)), min(abs(p.y - box.y), abs(p.y - box.bottom))) / max(rx, ry)
        }.average()
        return if (ellipseError <= boxError) {
            if (abs(rx - ry) < 0.1f * max(rx, ry)) {
                val r = (rx + ry) / 2
                panelShape("circle", InkRect(cx - r, cy - r, 2 * r, 2 * r))
            } else {
                panelShape("ellipse", box)
            }
        } else {
            panelShape("rectangle", box)
        }
    }

    /** Lines snap to 0, 45 and 90 degrees within 5 (PEN-18). */
    private fun snapEnd(x0: Float, y0: Float, x1: Float, y1: Float): Pair<Float, Float> {
        val angle = atan2(y1 - y0, x1 - x0) * 180f / PI.toFloat()
        val snapped = (angle / 45f).roundToInt() * 45f
        if (abs(angle - snapped) > 5f) return x1 to y1
        val len = hypot(x1 - x0, y1 - y0)
        val rad = snapped * PI.toFloat() / 180f
        return (x0 + len * cos(rad)) to (y0 + len * sin(rad))
    }

    private fun line(x0: Float, y0: Float, x1: Float, y1: Float, type: String, heads: String): ShapeFit {
        val params = Json.write(linkedMapOf("type" to type, "points" to listOf(listOf(x0, y0), listOf(x1, y1)), "heads" to heads))
        return ShapeFit(type, params, floatArrayOf(x0, y0, x1, y1))
    }

    override fun adjustShape(fit: ShapeFit, x: Float, y: Float): ShapeFit {
        val o = fit.outline
        if (o.size < 4) return fit
        return when (fit.kind) {
            "line", "arrow", "doubleArrow" -> {
                val heads = Json.obj(fit.params)["heads"] as? String ?: "none"
                line(o[0], o[1], x, y, fit.kind, heads)
            }
            else -> {
                // Size: the far corner follows the pen, the near one stays.
                val box = Geometry.boundsOf(o) ?: return fit
                val rect = InkRect(min(box.x, x), min(box.y, y), abs(x - box.x), abs(y - box.y))
                if (rect.width < 1f || rect.height < 1f) fit else panelShape(fit.kind, rect)
            }
        }
    }

    override fun panelShape(kind: String, rect: InkRect): ShapeFit {
        val l = rect.x
        val t = rect.y
        val r = rect.right
        val b = rect.bottom
        val w = rect.width
        val h = rect.height
        val cx = l + w / 2
        val cy = t + h / 2
        val pts: List<Float> = when (kind) {
            "line" -> listOf(l, t, r, b)
            "arrow", "doubleArrow" -> listOf(l, cy, r, cy)
            "curvedArrow" -> arc(cx, b, w / 2, h, PI.toFloat(), 2 * PI.toFloat(), open = true)
            "rectangle", "square", "roundedRectangle" -> listOf(l, t, r, t, r, b, l, b, l, t)
            "circle", "ellipse" -> arc(cx, cy, w / 2, h / 2, 0f, 2 * PI.toFloat(), open = false)
            "triangle" -> listOf(cx, t, r, b, l, b, cx, t)
            "rightTriangle" -> listOf(l, t, r, b, l, b, l, t)
            "diamond" -> listOf(cx, t, r, cy, cx, b, l, cy, cx, t)
            "parallelogram" -> listOf(l + w * 0.25f, t, r, t, r - w * 0.25f, b, l, b, l + w * 0.25f, t)
            "trapezoid" -> listOf(l + w * 0.2f, t, r - w * 0.2f, t, r, b, l, b, l + w * 0.2f, t)
            "pentagon" -> polygon(cx, cy, w / 2, h / 2, 5, 0f)
            "hexagon" -> polygon(cx, cy, w / 2, h / 2, 6, PI.toFloat() / 6)
            "octagon" -> polygon(cx, cy, w / 2, h / 2, 8, PI.toFloat() / 8)
            "star" -> star(cx, cy, w / 2, h / 2, 5)
            "heart" -> heart(cx, cy, w / 2, h / 2)
            "cloud" -> cloud(cx, cy, w / 2, h / 2)
            "speechBubble" -> listOf(l, t, r, t, r, t + h * 0.75f, l + w * 0.35f, t + h * 0.75f, l + w * 0.2f, b, l + w * 0.22f, t + h * 0.75f, l, t + h * 0.75f, l, t)
            "cylinder" -> arc(cx, t + h * 0.1f, w / 2, h * 0.1f, 0f, 2 * PI.toFloat(), open = false) +
                listOf(l, t + h * 0.1f, l, b - h * 0.1f) + arc(cx, b - h * 0.1f, w / 2, h * 0.1f, PI.toFloat(), 0f, open = true) +
                listOf(r, b - h * 0.1f, r, t + h * 0.1f)
            "cube" -> {
                val d = min(w, h) * 0.25f
                listOf(l, t + d, r - d, t + d, r - d, b, l, b, l, t + d, l + d, t, r, t, r, b - d, r - d, b, r - d, t + d, r, t)
            }
            "axes" -> listOf(l, cy, r, cy, cx, cy, cx, t, cx, b)
            "polyline" -> listOf(l, b, l + w * 0.3f, t + h * 0.2f, l + w * 0.6f, t + h * 0.7f, r, t)
            "polygon" -> listOf(l + w * 0.1f, b, l, t + h * 0.3f, l + w * 0.55f, t, r, t + h * 0.45f, l + w * 0.75f, b, l + w * 0.1f, b)
            "curve" -> curve(listOf(l to b, l + w * 0.35f to t, l + w * 0.65f to b, r to t))
            "arc" -> arc(cx, b, w / 2, h, PI.toFloat(), 2 * PI.toFloat(), open = true)
            "sine" -> (0..48).flatMap { i -> listOf(l + w * i / 48f, cy - h / 2 * sin(4 * PI.toFloat() * i / 48f)) }
            "pie" -> pie(cx, cy, min(w, h) / 2, 60f)
            "brace" -> listOf(
                l + w * 0.6f, t, l + w * 0.45f, t + h * 0.05f, l + w * 0.45f, t + h * 0.42f, l, cy,
                l + w * 0.45f, t + h * 0.58f, l + w * 0.45f, t + h * 0.95f, l + w * 0.6f, b,
            )
            "callout" -> listOf(l, t, r, t, r, t + h * 0.7f, l + w * 0.4f, t + h * 0.7f, l + w * 0.1f, b, l + w * 0.2f, t + h * 0.7f, l, t + h * 0.7f, l, t)
            else -> listOf(l, t, r, t, r, b, l, b, l, t)
        }
        val fields = linkedMapOf<String, Any?>("type" to kind, "rect" to listOf(l, t, w, h))
        if (kind == "pie") fields["percent"] = 60f
        if (isPointKind(kind)) fields["points"] = pts.chunked(2).map { listOf(it[0], it[1]) }
        return ShapeFit(kind, Json.write(fields), pts.toFloatArray())
    }

    private fun pie(cx: Float, cy: Float, r: Float, percent: Float): List<Float> {
        val from = -PI.toFloat() / 2
        return listOf(cx, cy) + arc(cx, cy, r, r, from, from + 2 * PI.toFloat() * percent / 100f, open = true) + listOf(cx, cy)
    }

    /** A smooth curve through the points (Catmull-Rom), as a curve shape draws them. */
    private fun curve(pts: List<Pair<Float, Float>>, closed: Boolean = false): List<Float> {
        if (pts.size < 3) return pts.flatMap { listOf(it.first, it.second) }
        val ring = if (closed) pts + pts.first() else pts
        val out = ArrayList<Float>()
        for (i in 0 until ring.size - 1) {
            val p0 = ring[if (i == 0) (if (closed) pts.size - 1 else 0) else i - 1]
            val p1 = ring[i]
            val p2 = ring[i + 1]
            val p3 = ring[if (i + 2 < ring.size) i + 2 else if (closed) 1 else ring.size - 1]
            for (k in 0 until 8) {
                val t = k / 8f
                val t2 = t * t
                val t3 = t2 * t
                fun c(a: Float, b: Float, cc: Float, d: Float) = 0.5f * (2 * b + (-a + cc) * t + (2 * a - 5 * b + 4 * cc - d) * t2 + (-a + 3 * b - 3 * cc + d) * t3)
                out += c(p0.first, p1.first, p2.first, p3.first); out += c(p0.second, p1.second, p2.second, p3.second)
            }
        }
        out += ring.last().first; out += ring.last().second
        return out
    }

    // More shapes (PEN-33), a stand-in for the core's `shapes` module.

    override fun shapePanelGroups(): List<ShapePanelGroup> = panelGroups

    override fun shapeNewKinds(): List<String> = newKinds

    override fun isPointKind(kind: String): Boolean = canonical(kind) in setOf("polyline", "polygon", "curve")

    /** The core's name for a kind; the panel's own spellings name the same shape. */
    fun canonical(kind: String): String = when (kind) {
        "closedPolyline", "polygon-free", "closed-polyline" -> "polygon"
        "wave" -> "sine"
        "braces" -> "brace"
        else -> kind
    }

    override fun pointShape(kind: String, points: FloatArray, closed: Boolean): PointShape? {
        var pts = ArrayList<Pair<Float, Float>>()
        for (i in 0 until points.size / 2) {
            val p = points[2 * i] to points[2 * i + 1]
            if (!p.first.isFinite() || !p.second.isFinite()) continue
            val last = pts.lastOrNull()
            if (last == null || hypot(last.first - p.first, last.second - p.second) >= 0.01f) pts += p
        }
        if (pts.size < 2) return null
        val thinned = pts.size > MAX_SHAPE_POINTS
        if (thinned) pts = ArrayList((0 until MAX_SHAPE_POINTS).map { i -> pts[i * (pts.size - 1) / (MAX_SHAPE_POINTS - 1)] })
        val k = canonical(kind)
        val isClosed = (closed || k == "polygon") && pts.size >= 3
        val type = when {
            k == "curve" -> "curve"
            isClosed -> "polygon"
            else -> "polyline"
        }
        val outline = if (type == "curve") curve(pts, isClosed) else (if (isClosed) pts + pts.first() else pts).flatMap { listOf(it.first, it.second) }
        val fields = linkedMapOf<String, Any?>("type" to type, "points" to pts.map { listOf(it.first, it.second) })
        if (type != "polyline") fields["closed"] = isClosed
        return PointShape(ShapeFit(type, Json.write(fields), outline.toFloatArray()), thinned)
    }

    override fun pointShapeTap(points: FloatArray, x: Float, y: Float, doubleTap: Boolean): String {
        val n = points.size / 2
        fun near(i: Int) = hypot(points[2 * i] - x, points[2 * i + 1] - y) <= POINT_HIT_PT
        return when {
            doubleTap -> "finish"
            n >= 3 && near(0) -> "close"
            n >= 2 && near(n - 1) -> "finish"
            else -> "add"
        }
    }

    private fun pointsOf(m: Map<String, Any?>): List<Pair<Float, Float>> =
        (m["points"] as? List<*>).orEmpty().mapNotNull { p ->
            val xy = p as? List<*> ?: return@mapNotNull null
            val x = (xy.getOrNull(0) as? Number)?.toFloat() ?: return@mapNotNull null
            val y = (xy.getOrNull(1) as? Number)?.toFloat() ?: return@mapNotNull null
            x to y
        }

    private fun rectOf(m: Map<String, Any?>): InkRect? {
        val r = (m["rect"] as? List<*>)?.mapNotNull { (it as? Number)?.toFloat() } ?: return null
        return if (r.size == 4) InkRect(r[0], r[1], r[2], r[3]) else null
    }

    /** The stub's handles: a point shape's points and a pie's angle. */
    override fun shapeHandles(params: String): List<ShapeHandle> {
        val m = runCatching { Json.obj(params) }.getOrNull() ?: return emptyList()
        val kind = m["type"] as? String ?: return emptyList()
        if (isPointKind(kind)) return pointsOf(m).mapIndexed { i, p -> ShapeHandle("p$i", p.first, p.second) }
        if (kind == "pie") {
            val r = rectOf(m) ?: return emptyList()
            val percent = (m["percent"] as? Number)?.toFloat() ?: 60f
            val rad = min(r.width, r.height) / 2
            val a = -PI.toFloat() / 2 + 2 * PI.toFloat() * percent / 100f
            return listOf(ShapeHandle("angle", r.x + r.width / 2 + rad * cos(a), r.y + r.height / 2 + rad * sin(a)))
        }
        return emptyList()
    }

    override fun watercolorTile(): ByteArray = Watercolor.tile()

    override fun watercolorTileCellPt(): Float = Watercolor.TILE_CELL_PT

    override fun watercolorWetnessSteps(): List<Float> = Watercolor.WETNESS_STEPS

    override fun watercolorImageDiff(a: ByteArray, b: ByteArray, tolerance: Int): Float {
        if (a.size != b.size || a.isEmpty()) return 1f
        var differ = 0
        for (p in 0 until a.size / 4) {
            if ((0 until 4).any { c -> abs((a[4 * p + c].toInt() and 0xff) - (b[4 * p + c].toInt() and 0xff)) > tolerance }) differ++
        }
        return differ.toFloat() / (a.size / 4)
    }

    override fun circleToLassoAllowed(tool: PenTool, fillMode: Boolean): Boolean = when (tool) {
        PenTool.Highlighter -> !fillMode
        PenTool.Tape -> false
        else -> true
    }

    override fun circleToLassoClosePt(): Float = PenDefaults.mm(8f)

    /**
     * Whether a stroke is a closed loop (PEN-35), as the core decides: at least 8 mm across, its ends
     * within 8 mm (and half its size), turning at least 270° on its way round.
     */
    fun isLoop(points: FloatArray): Boolean {
        val pts = ArrayList<Pair<Float, Float>>()
        for (i in 0 until points.size / 2) {
            val p = points[2 * i] to points[2 * i + 1]
            if (!p.first.isFinite() || !p.second.isFinite()) continue
            val last = pts.lastOrNull()
            if (last == null || hypot(last.first - p.first, last.second - p.second) >= 0.5f) pts += p
        }
        if (pts.size < 8) return false
        val w = pts.maxOf { it.first } - pts.minOf { it.first }
        val h = pts.maxOf { it.second } - pts.minOf { it.second }
        val diag = hypot(w, h)
        val gap = hypot(pts.last().first - pts.first().first, pts.last().second - pts.first().second)
        // 8 mm across both ways, as the core.
        if (minOf(w, h) < PenDefaults.mm(8f) || gap > circleToLassoClosePt() || gap > diag * 0.5f) return false
        val kept = arrayListOf(pts[0])
        for (p in pts.drop(1)) if (hypot(p.first - kept.last().first, p.second - kept.last().second) >= 2f) kept += p
        var turn = 0.0
        for (i in 0 until kept.size - 2) {
            val ax = (kept[i + 1].first - kept[i].first).toDouble()
            val ay = (kept[i + 1].second - kept[i].second).toDouble()
            val cx = (kept[i + 2].first - kept[i + 1].first).toDouble()
            val cy = (kept[i + 2].second - kept[i + 1].second).toDouble()
            turn += kotlin.math.atan2(ax * cy - ay * cx, ax * cx + ay * cy)
        }
        return Math.toDegrees(abs(turn)) >= 270.0
    }

    override fun shapeHandleAt(params: String, x: Float, y: Float, radius: Float): String? =
        shapeHandles(params).map { it to hypot(it.x - x, it.y - y) }.filter { it.second <= radius }.minByOrNull { it.second }?.first?.id

    override fun dragShapeHandle(params: String, id: String, x: Float, y: Float, all: Boolean): ShapeHandleDrag? {
        val m = runCatching { Json.obj(params) }.getOrNull() ?: return null
        val kind = m["type"] as? String ?: return null
        if (isPointKind(kind) && id.startsWith("p")) {
            val i = id.drop(1).toIntOrNull() ?: return null
            val pts = pointsOf(m).toMutableList()
            if (i !in pts.indices) return null
            pts[i] = x to y
            val flat = pts.flatMap { listOf(it.first, it.second) }.toFloatArray()
            val shape = pointShape(kind, flat, m["closed"] == true) ?: return null
            return ShapeHandleDrag(shape.fit, "none", 0f)
        }
        if (kind == "pie" && id == "angle") {
            val r = rectOf(m) ?: return null
            var a = atan2(y - (r.y + r.height / 2), x - (r.x + r.width / 2)) + PI.toFloat() / 2
            if (a <= 0f) a += 2 * PI.toFloat()
            val percent = ((a / (2 * PI.toFloat()) * 100f / 5f).roundToInt() * 5f).coerceIn(5f, 95f)
            val fields = LinkedHashMap(m)
            fields["percent"] = percent
            val rad = min(r.width, r.height) / 2
            val outline = pie(r.x + r.width / 2, r.y + r.height / 2, rad, percent).toFloatArray()
            return ShapeHandleDrag(ShapeFit("pie", Json.write(fields), outline), "percent", percent)
        }
        return null
    }

    private fun arc(cx: Float, cy: Float, rx: Float, ry: Float, from: Float, to: Float, open: Boolean): List<Float> {
        val n = 48
        val out = ArrayList<Float>((n + 1) * 2)
        for (i in 0..n) {
            val a = from + (to - from) * i / n
            out += cx + rx * cos(a); out += cy + ry * sin(a)
        }
        if (!open) { out[out.size - 2] = out[0]; out[out.size - 1] = out[1] }
        return out
    }

    private fun polygon(cx: Float, cy: Float, rx: Float, ry: Float, n: Int, offset: Float): List<Float> {
        val out = ArrayList<Float>()
        for (i in 0..n) {
            val a = -PI.toFloat() / 2 + offset + 2 * PI.toFloat() * (i % n) / n
            out += cx + rx * cos(a); out += cy + ry * sin(a)
        }
        return out
    }

    private fun star(cx: Float, cy: Float, rx: Float, ry: Float, points: Int): List<Float> {
        val out = ArrayList<Float>()
        val n = points * 2
        for (i in 0..n) {
            val a = -PI.toFloat() / 2 + 2 * PI.toFloat() * (i % n) / n
            val k = if (i % 2 == 0) 1f else 0.42f
            out += cx + rx * k * cos(a); out += cy + ry * k * sin(a)
        }
        return out
    }

    private fun heart(cx: Float, cy: Float, rx: Float, ry: Float): List<Float> {
        val out = ArrayList<Float>()
        val n = 64
        for (i in 0..n) {
            val t = 2 * PI.toFloat() * (i % n) / n
            val x = 16 * sin(t) * sin(t) * sin(t)
            val y = 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)
            out += cx + rx * x / 16f; out += cy - ry * y / 16f
        }
        return out
    }

    private fun cloud(cx: Float, cy: Float, rx: Float, ry: Float): List<Float> {
        val out = ArrayList<Float>()
        val n = 96
        for (i in 0..n) {
            val t = 2 * PI.toFloat() * (i % n) / n
            val k = 0.85f + 0.15f * abs(sin(4 * t))
            out += cx + rx * k * cos(t); out += cy + ry * k * sin(t)
        }
        return out
    }

    override fun snapRulerAngle(deg: Float): Float {
        val snapped = (deg / 15f).roundToInt() * 15f
        return if (abs(deg - snapped) <= 1.5f) snapped else deg
    }

    /** Centre-line points of a fit, as pen samples for a stroke. */
    fun samples(fit: ShapeFit): List<InkPoint> {
        val o = fit.outline
        return (0 until o.size / 2).map { i -> InkPoint(o[2 * i], o[2 * i + 1], 0.5f, Float.NaN, Float.NaN, i) }
    }

    /** Shoelace area of a closed polyline. */
    fun area(xy: FloatArray): Float {
        var sum = 0.0
        val n = xy.size / 2
        for (i in 0 until n) {
            val j = (i + 1) % n
            sum += xy[2 * i].toDouble() * xy[2 * j + 1] - xy[2 * j].toDouble() * xy[2 * i + 1]
        }
        return abs(sum / 2).toFloat()
    }

    fun length(xy: FloatArray): Float {
        var sum = 0f
        for (i in 1 until xy.size / 2) sum += hypot(xy[2 * i] - xy[2 * i - 2], xy[2 * i + 1] - xy[2 * i - 1])
        return sum
    }

    internal fun sqr(v: Float) = v * v

    internal fun dist(ax: Float, ay: Float, bx: Float, by: Float) = sqrt(sqr(ax - bx) + sqr(ay - by))
}
