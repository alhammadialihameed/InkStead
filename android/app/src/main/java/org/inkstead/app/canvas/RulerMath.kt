// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.Geometry
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.RulerPose
import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * The drawing side of the ruler, set square and protractor (PEN-21), in page pt. The pose's
 * point is where the measuring edge starts (the centre for the protractor); the edge runs at
 * the pose angle. The core decides what a stroke along an edge becomes; this draws the tool and
 * formats what it shows. The tool always measures at paper scale, so zoom needs nothing here.
 */
object RulerMath {
    val RULER_LENGTH = PenDefaults.mm(300f)
    val RULER_DEPTH = PenDefaults.mm(40f)
    val SQUARE_LENGTH = PenDefaults.mm(160f)
    val PROTRACTOR_RADIUS = PenDefaults.mm(80f)

    /** Within this distance of an edge, a stroke follows it (4 mm). */
    val EDGE_REACH = PenDefaults.mm(4f)

    /** At least this much of the tool stays on screen, across and along (ruler T7: 2 cm). */
    val KEEP_VISIBLE = PenDefaults.mm(20f)

    class Tick(val x1: Float, val y1: Float, val x2: Float, val y2: Float, val label: String?, val lx: Float, val ly: Float)

    private fun dir(pose: RulerPose): Pair<Float, Float> {
        val a = pose.angleDeg * PI.toFloat() / 180f
        return cos(a) to sin(a)
    }

    /** The tool's body as a closed polygon. */
    fun outline(pose: RulerPose): FloatArray {
        val (ux, uy) = dir(pose)
        // The normal points to the body side ("below" the edge when the angle is 0).
        val nx = -uy
        val ny = ux
        fun p(t: Float, n: Float) = listOf(pose.x + ux * t + nx * n, pose.y + uy * t + ny * n)
        return when (pose.kind) {
            "setsquare" -> (p(0f, 0f) + p(SQUARE_LENGTH, 0f) + p(SQUARE_LENGTH / 2, SQUARE_LENGTH / 2)).toFloatArray()
            "protractor" -> {
                val out = ArrayList<Float>()
                for (i in 0..36) {
                    val a = PI.toFloat() * i / 36
                    out += p(-PROTRACTOR_RADIUS * cos(a), PROTRACTOR_RADIUS * sin(a))
                }
                out.toFloatArray()
            }
            else -> (p(0f, 0f) + p(RULER_LENGTH, 0f) + p(RULER_LENGTH, RULER_DEPTH) + p(0f, RULER_DEPTH)).toFloatArray()
        }
    }

    fun contains(pose: RulerPose, x: Float, y: Float): Boolean = Geometry.pointInPolygon(x, y, outline(pose))

    /** Distance from ([x], [y]) to the measuring edge (the straight edge of each tool). */
    fun edgeDistance(pose: RulerPose, x: Float, y: Float): Float {
        val (ux, uy) = dir(pose)
        val len = when (pose.kind) {
            "setsquare" -> SQUARE_LENGTH
            "protractor" -> PROTRACTOR_RADIUS
            else -> RULER_LENGTH
        }
        val start = if (pose.kind == "protractor") -len else 0f
        return Geometry.distanceToSegment(x, y, pose.x + ux * start, pose.y + uy * start, pose.x + ux * len, pose.y + uy * len)
    }

    fun nearEdge(pose: RulerPose, x: Float, y: Float): Boolean = edgeDistance(pose, x, y) <= EDGE_REACH

    /** Projects ([x], [y]) onto the edge line; the wet preview of a ruled line uses it. */
    fun project(pose: RulerPose, x: Float, y: Float): Pair<Float, Float> {
        val (ux, uy) = dir(pose)
        val t = (x - pose.x) * ux + (y - pose.y) * uy
        return (pose.x + ux * t) to (pose.y + uy * t)
    }

    /**
     * Tick marks along the edge: every mm (or 1/8 inch), longer every 5 mm, labelled every cm (or
     * inch). Protractor ticks every degree, labelled every 10. Labels follow [eastern] digits.
     */
    fun ticks(pose: RulerPose, unit: String, eastern: Boolean): List<Tick> {
        val (ux, uy) = dir(pose)
        val nx = -uy
        val ny = ux
        val out = ArrayList<Tick>()
        if (pose.kind == "protractor") {
            for (deg in 0..180) {
                val a = PI.toFloat() * deg / 180f
                val cx = -cos(a)
                val cy = sin(a)
                val r1 = PROTRACTOR_RADIUS
                val r2 = r1 - when {
                    deg % 10 == 0 -> PenDefaults.mm(5f)
                    deg % 5 == 0 -> PenDefaults.mm(3.5f)
                    else -> PenDefaults.mm(2f)
                }
                fun px(t: Float, n: Float) = pose.x + ux * t + nx * n
                fun py(t: Float, n: Float) = pose.y + uy * t + ny * n
                val label = if (deg % 10 == 0) digits(deg.toString(), eastern) else null
                val rl = r1 - PenDefaults.mm(8f)
                out += Tick(px(cx * r1, cy * r1), py(cx * r1, cy * r1), px(cx * r2, cy * r2), py(cx * r2, cy * r2), label, px(cx * rl, cy * rl), py(cx * rl, cy * rl))
            }
            return out
        }
        val length = if (pose.kind == "setsquare") SQUARE_LENGTH else RULER_LENGTH
        val inches = unit == "in"
        val step = if (inches) 72f / 8f else PenDefaults.mm(1f)
        val count = (length / step).toInt()
        for (i in 0..count) {
            val t = i * step
            val major = if (inches) i % 8 == 0 else i % 10 == 0
            val half = if (inches) i % 4 == 0 else i % 5 == 0
            val len = when {
                major -> PenDefaults.mm(6f)
                half -> PenDefaults.mm(4f)
                else -> PenDefaults.mm(2.5f)
            }
            val label = if (major) digits((if (inches) i / 8 else i / 10).toString(), eastern) else null
            val lt = len + PenDefaults.mm(3f)
            out += Tick(
                pose.x + ux * t, pose.y + uy * t, pose.x + ux * t + nx * len, pose.y + uy * t + ny * len,
                label, pose.x + ux * t + nx * lt, pose.y + uy * t + ny * lt,
            )
        }
        return out
    }

    /**
     * A length for display: [scale] is the drawing scale (100 for 1:100), so 1 cm on paper reads
     * as 1 m. One decimal.
     */
    fun formatLength(pt: Float, unit: String, scale: Float, eastern: Boolean): String {
        val text = if (unit == "in") {
            "%.1f in".format(Locale.ROOT, pt / 72f * scale)
        } else {
            val cm = pt * 2.54f / 72f * scale
            when {
                cm >= 100_000f -> "%.1f km".format(Locale.ROOT, cm / 100_000f)
                cm >= 100f && scale > 1f -> "%.1f m".format(Locale.ROOT, cm / 100f)
                else -> "%.1f cm".format(Locale.ROOT, cm)
            }
        }
        return digits(text, eastern)
    }

    fun formatAngle(deg: Float, eastern: Boolean): String = digits("%.1f°".format(Locale.ROOT, normalize(deg)), eastern)

    /** 0 to 360. */
    fun normalize(deg: Float): Float = ((deg % 360f) + 360f) % 360f

    /** Western digits to Eastern Arabic ones (Q-PEN-15), with the Arabic decimal separator. */
    fun digits(text: String, eastern: Boolean): String {
        if (!eastern) return text
        val sb = StringBuilder(text.length)
        for (c in text) {
            sb.append(
                when (c) {
                    in '0'..'9' -> '٠' + (c - '0')
                    '.' -> '٫'
                    else -> c
                },
            )
        }
        return sb.toString()
    }

    /**
     * The width and height of the part of [body] (x, y pairs) inside [view]: the box around the
     * body cut to the view. Zero when nothing of it shows.
     */
    fun visibleSize(body: FloatArray, view: InkRect): Pair<Float, Float> {
        val clipped = clip(body, view)
        if (clipped.isEmpty()) return 0f to 0f
        var minX = Float.MAX_VALUE; var minY = Float.MAX_VALUE; var maxX = -Float.MAX_VALUE; var maxY = -Float.MAX_VALUE
        for (i in clipped.indices step 2) {
            minX = minOf(minX, clipped[i]); maxX = maxOf(maxX, clipped[i])
            minY = minOf(minY, clipped[i + 1]); maxY = maxOf(maxY, clipped[i + 1])
        }
        return (maxX - minX) to (maxY - minY)
    }

    /** Whether enough of the tool shows in [view]: 2 cm each way, or all of it where it is smaller. */
    fun showsEnough(pose: RulerPose, view: InkRect): Boolean {
        if (view.width <= 0f || view.height <= 0f) return true
        val body = outline(pose)
        val (fw, fh) = visibleSize(body, InkRect(-1e7f, -1e7f, 2e7f, 2e7f))
        val (w, h) = visibleSize(body, view)
        return w + 0.5f >= minOf(KEEP_VISIBLE, fw) && h + 0.5f >= minOf(KEEP_VISIBLE, fh)
    }

    /**
     * The move from [old] to [new], cut short where the tool would leave less than 2 cm on screen
     * (ruler T7). A tool already mostly off screen (after a zoom) may move back freely.
     */
    fun limited(old: RulerPose, new: RulerPose, view: InkRect): RulerPose {
        if (showsEnough(new, view) || !showsEnough(old, view)) return new
        fun at(t: Float) = new.copy(x = old.x + (new.x - old.x) * t, y = old.y + (new.y - old.y) * t)
        var lo = 0f
        var hi = 1f
        repeat(20) {
            val mid = (lo + hi) / 2
            if (showsEnough(at(mid), view)) lo = mid else hi = mid
        }
        return at(lo)
    }

    /**
     * An angle typed by the person (ruler T5): "37.5", "37,5", "37.5°" or in Eastern Arabic digits,
     * to 0.1°, in [0, 360). Null when it is not a number.
     */
    fun typedAngle(text: String): Float? {
        val plain = buildString {
            for (c in text.trim()) {
                append(
                    when (c) {
                        in '٠'..'٩' -> '0' + (c - '٠')
                        '٫', ',' -> '.'
                        '°' -> ' '
                        else -> c
                    },
                )
            }
        }.trim()
        val value = plain.toDoubleOrNull()?.takeIf { it.isFinite() } ?: return null
        val rounded = Math.round(value * 10) / 10.0
        return normalize(rounded.toFloat())
    }

    /** [polygon] (x, y pairs) cut to [r] (Sutherland–Hodgman). */
    private fun clip(polygon: FloatArray, r: InkRect): FloatArray {
        var pts = (polygon.indices step 2).map { polygon[it] to polygon[it + 1] }
        val edges: List<Pair<(Pair<Float, Float>) -> Boolean, (Pair<Float, Float>, Pair<Float, Float>) -> Pair<Float, Float>>> = listOf(
            { p: Pair<Float, Float> -> p.first >= r.x } to { a, b -> atX(a, b, r.x) },
            { p: Pair<Float, Float> -> p.first <= r.right } to { a, b -> atX(a, b, r.right) },
            { p: Pair<Float, Float> -> p.second >= r.y } to { a, b -> atY(a, b, r.y) },
            { p: Pair<Float, Float> -> p.second <= r.bottom } to { a, b -> atY(a, b, r.bottom) },
        )
        for ((inside, cross) in edges) {
            if (pts.isEmpty()) break
            val input = pts
            val out = ArrayList<Pair<Float, Float>>()
            var prev = input.last()
            for (p in input) {
                if (inside(p)) {
                    if (!inside(prev)) out += cross(prev, p)
                    out += p
                } else if (inside(prev)) {
                    out += cross(prev, p)
                }
                prev = p
            }
            pts = out
        }
        return pts.flatMap { listOf(it.first, it.second) }.toFloatArray()
    }

    private fun atX(a: Pair<Float, Float>, b: Pair<Float, Float>, x: Float) = x to a.second + (b.second - a.second) * (x - a.first) / (b.first - a.first)

    private fun atY(a: Pair<Float, Float>, b: Pair<Float, Float>, y: Float) = a.first + (b.first - a.first) * (y - a.second) / (b.second - a.second) to y

    /**
     * Whether ([x], [y]) is on the angle shown in the middle of the ruler or set square, within
     * [reach] pt (a tap there types an angle, T5). The protractor shows none.
     */
    fun angleHit(pose: RulerPose, x: Float, y: Float, reach: Float): Boolean {
        if (pose.kind == "protractor") return false
        val (cx, cy) = center(pose)
        return kotlin.math.hypot(x - cx, y - cy) <= reach
    }

    /** Rotates the pose around ([cx], [cy]) by [deltaDeg]. */
    fun rotate(pose: RulerPose, deltaDeg: Float, cx: Float, cy: Float): RulerPose {
        val a = deltaDeg * PI.toFloat() / 180f
        val dx = pose.x - cx
        val dy = pose.y - cy
        return pose.copy(x = cx + dx * cos(a) - dy * sin(a), y = cy + dx * sin(a) + dy * cos(a), angleDeg = normalize(pose.angleDeg + deltaDeg))
    }

    /** The centre of the tool body, the natural pivot for two-finger rotation. */
    fun center(pose: RulerPose): Pair<Float, Float> {
        val o = outline(pose)
        val n = o.size / 2
        return (0 until n).sumOf { o[2 * it].toDouble() }.toFloat() / n to (0 until n).sumOf { o[2 * it + 1].toDouble() }.toFloat() / n
    }

    /**
     * Snaps the pose angle with [snap] (the core's snapRulerAngle) when it is close, keeping the
     * tool centre in place. Returns the pose and whether it snapped (for the haptic tap).
     */
    fun snapped(pose: RulerPose, snap: (Float) -> Float): Pair<RulerPose, Boolean> {
        val target = snap(pose.angleDeg)
        if (abs(target - pose.angleDeg) < 1e-3f) return pose to false
        val (cx, cy) = center(pose)
        return rotate(pose, target - pose.angleDeg, cx, cy) to true
    }
}
