// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max

/**
 * How to draw one watercolor stroke (PEN-34), in layers: the outline blurred by [bleedPt] at
 * [bleedAlpha] (outside the body only), the outline filled once at [bodyAlpha], a rim along the
 * edge [edgeWidthPt] wide at [edgeAlpha], the soft pools in [stamps] (`x, y, radius, alpha` each)
 * and all of it multiplied by the paper texture ([textureStrength], 0 when off). [color] is
 * `#RRGGBBAA`, already lightened on a dark page. The core's `ink::watercolor::Paint`.
 */
class WatercolorPaint(
    val color: String,
    val bodyAlpha: Float,
    val edgeAlpha: Float,
    val edgeWidthPt: Float,
    val bleedPt: Float,
    val bleedAlpha: Float,
    val textureStrength: Float,
    val stamps: FloatArray,
) {
    override fun equals(other: Any?): Boolean =
        other is WatercolorPaint && other.color == color && other.bodyAlpha == bodyAlpha && other.edgeAlpha == edgeAlpha &&
            other.edgeWidthPt == edgeWidthPt && other.bleedPt == bleedPt && other.bleedAlpha == bleedAlpha &&
            other.textureStrength == textureStrength && other.stamps.contentEquals(stamps)

    override fun hashCode(): Int = (color.hashCode() * 31 + bodyAlpha.hashCode()) * 31 + stamps.contentHashCode()
}

/**
 * The watercolor brush's numbers without the core (PEN-34): the core's `ink::watercolor` in Kotlin,
 * the same integer steps, so the stub draws what the core would and a renderer can turn the paper
 * tile into a mask without a call per cell. WatercolorTest pins it to the core's reference values.
 */
object Watercolor {
    /** The paper tile's size in cells; it repeats across the page from its corner. */
    const val TILE_SIZE = 64

    /** One tile cell on the paper, in pt. */
    const val TILE_CELL_PT = 0.75f

    const val MAX_STAMPS = 160

    const val DEFAULT_WETNESS = 0.5f

    /** The pen panel's wetness steps: Dry, Medium, Wet. */
    val WETNESS_STEPS = listOf(0f, 0.5f, 1f)

    private fun mix(v: Int): Int {
        var x = v
        x = x xor (x ushr 16)
        x *= 0x7feb352d
        x = x xor (x ushr 15)
        x *= 0x846ca68b.toInt()
        x = x xor (x ushr 16)
        return x
    }

    private fun unit(h: Int): Double = (h ushr 8).toDouble() / 16_777_215.0

    /** The paper tile: 64 × 64 values 0 to 255, row by row; soft noise plus fine grain, seamless. */
    fun tile(): ByteArray {
        val lattice = 8
        val step = TILE_SIZE / lattice
        fun at(i: Int, j: Int): Double {
            val a = i % lattice
            val b = j % lattice
            return unit(mix(0x1f3a5c7e xor mix((a * 0x27d4eb2d) xor mix(b + 0x165667b1))))
        }
        fun smooth(t: Double) = t * t * (3.0 - 2.0 * t)
        val out = ByteArray(TILE_SIZE * TILE_SIZE)
        for (y in 0 until TILE_SIZE) {
            for (x in 0 until TILE_SIZE) {
                val ci = x / step
                val cj = y / step
                val fx = smooth((x % step).toDouble() / step)
                val fy = smooth((y % step).toDouble() / step)
                val top = at(ci, cj) * (1 - fx) + at(ci + 1, cj) * fx
                val bottom = at(ci, cj + 1) * (1 - fx) + at(ci + 1, cj + 1) * fx
                val soft = top * (1 - fy) + bottom * fy
                val fine = unit(mix(0x7a1ce3b5 xor mix(x xor mix(y xor 0x3c6ef372))))
                val v = 0.65 * soft + 0.35 * fine
                out[y * TILE_SIZE + x] = Math.round(v * 255.0).coerceIn(0, 255).toByte()
            }
        }
        return out
    }

    /** The tile's value (0 to 1) under the page point ([x], [y]) pt. */
    fun tileAt(tile: ByteArray, x: Double, y: Double): Double {
        val cx = Math.floorMod(floor(x / TILE_CELL_PT).toLong(), TILE_SIZE.toLong()).toInt()
        val cy = Math.floorMod(floor(y / TILE_CELL_PT).toLong(), TILE_SIZE.toLong()).toInt()
        return (tile[cy * TILE_SIZE + cx].toInt() and 0xff) / 255.0
    }

    /** How the texture changes the paint's alpha at a tile value [t]: `1 + strength * (t - 0.5) * 2`. */
    fun textureFactor(strength: Float, t: Double): Double = max(0.0, 1.0 + strength * (t - 0.5) * 2.0)

    /**
     * The texture as an alpha mask a renderer multiplies a stroke's layer by: each cell's factor
     * divided by the largest one (`1 + strength`), which the layer is then scaled back up by.
     */
    fun textureMask(tile: ByteArray, strength: Float): ByteArray {
        val top = 1.0 + strength
        return ByteArray(tile.size) { i ->
            Math.round(textureFactor(strength, (tile[i].toInt() and 0xff) / 255.0) / top * 255.0).coerceIn(0, 255).toByte()
        }
    }

    /** A color mixed 45 % towards white for a dark page, so the paint stays visible. */
    fun paintColor(color: String, darkPage: Boolean): String {
        if (!darkPage) return color
        val hex = color.trimStart('#')
        fun byte(i: Int) = hex.substring(i, minOf(i + 2, hex.length)).toIntOrNull(16) ?: 0
        fun lighter(v: Int) = Math.round(v + (255 - v) * 0.45).toInt()
        val a = if (hex.length >= 8) byte(6) else 255
        return "#%02X%02X%02X%02X".format(lighter(byte(0)), lighter(byte(2)), lighter(byte(4)), a)
    }

    /** The core's `paint`: how stroke [id] with [style] and filled [outline] is drawn. */
    fun paint(style: PenStyle, id: String, outline: FloatArray, darkPage: Boolean, eInk: Boolean): WatercolorPaint {
        val w = style.wetness.takeIf { it.isFinite() }?.coerceIn(0f, 1f) ?: DEFAULT_WETNESS
        val width = max(style.width, 0.5f).toDouble()
        val color = paintColor(style.color, darkPage)
        val extra = style.opacity.coerceIn(0f, 1f).toDouble()
        if (eInk) return WatercolorPaint(color, (0.45 * extra).toFloat(), 0f, 0f, 0f, 0f, 0f, FloatArray(0))
        return WatercolorPaint(
            color = color,
            bodyAlpha = ((0.42 - 0.12 * w) * extra).toFloat(),
            edgeAlpha = ((0.16 + 0.20 * w) * extra).toFloat(),
            edgeWidthPt = (width * (0.10 + 0.08 * w)).toFloat(),
            bleedPt = (width * (0.04 + 0.16 * w)).toFloat(),
            bleedAlpha = ((0.10 + 0.10 * w) * extra).toFloat(),
            textureStrength = if (style.texture) 0.35f else 0f,
            stamps = stamps(id, outline, width, w.toDouble(), extra),
        )
    }

    private fun inside(px: Double, py: Double, xs: DoubleArray, ys: DoubleArray): Boolean {
        var inside = false
        var j = xs.size - 1
        for (i in xs.indices) {
            if ((ys[i] > py) != (ys[j] > py)) {
                val x = xs[i] + (py - ys[i]) * (xs[j] - xs[i]) / (ys[j] - ys[i])
                if (px < x) inside = !inside
            }
            j = i
        }
        return inside
    }

    /** Pigment pools inside the outline, about one per width² of area, at spots picked by the id. */
    private fun stamps(id: String, outline: FloatArray, width: Double, wet: Double, extra: Double): FloatArray {
        val xsL = ArrayList<Double>()
        val ysL = ArrayList<Double>()
        for (k in 0 until outline.size / 2) {
            val x = outline[2 * k].toDouble()
            val y = outline[2 * k + 1].toDouble()
            if (x.isFinite() && y.isFinite()) { xsL += x; ysL += y }
        }
        if (xsL.size < 3) return FloatArray(0)
        val xs = xsL.toDoubleArray()
        val ys = ysL.toDoubleArray()
        val minX = xs.min(); val maxX = xs.max(); val minY = ys.min(); val maxY = ys.max()
        var sum = 0.0
        for (i in xs.indices) {
            val j = (i + 1) % xs.size
            sum += xs[i] * ys[j] - xs[j] * ys[i]
        }
        val area = abs(sum) / 2.0
        val want = Math.round(area / (width * width)).toInt().coerceIn(1, MAX_STAMPS)
        val s = PencilGrain.seed(id)
        val out = ArrayList<Float>(want * 4)
        var i = 0
        while (out.size < want * 4 && i < want * 4) {
            val hx = mix(s xor mix(i * 0x9e3779b9.toInt()))
            val hy = mix(hx xor 0x5bd1e995)
            val hr = mix(hy xor 0x2545f491)
            val ha = mix(hr xor 0x68e31da4)
            i++
            val px = minX + unit(hx) * (maxX - minX)
            val py = minY + unit(hy) * (maxY - minY)
            if (!inside(px, py, xs, ys)) continue
            val r = width * (0.15 + 0.25 * unit(hr))
            val a = (0.03 + 0.05 * unit(ha)) * (0.6 + 0.8 * wet) * extra
            out += px.toFloat(); out += py.toFloat(); out += r.toFloat(); out += a.toFloat()
        }
        return out.toFloatArray()
    }

    /** Index of the wetness step nearest to [wetness] (0 Dry, 1 Medium, 2 Wet). */
    fun wetnessStep(wetness: Float, steps: List<Float> = WETNESS_STEPS): Int =
        steps.indices.minByOrNull { abs(steps[it] - wetness) } ?: 1
}
