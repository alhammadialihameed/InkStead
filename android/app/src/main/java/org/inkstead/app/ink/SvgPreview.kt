// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * Reads the SVG previews the core writes for each page (PEN-16): a viewBox in pt and plain
 * `path`, `line`, `circle` and `rect` elements, and `image` elements for pictures in the notebook
 * (`assets/…`, a scan saved as pages). This is not a general SVG parser. Groups, CSS and
 * transforms are ignored, which is enough for thumbnails.
 */
object SvgPreview {

    /** One shape as SVG path data with its paint. Colors are ARGB with the opacity applied. */
    data class Shape(val pathData: String, val fill: Int?, val stroke: Int?, val strokeWidth: Float)

    /**
     * A picture drawn in [x], [y], [width], [height] (pt), scaled to fit and centred; [href] is
     * `assets/<file>`. It comes after the first [after] shapes (the paper is under it, the ink over it).
     */
    data class Picture(val href: String, val x: Float, val y: Float, val width: Float, val height: Float, val after: Int = 0)

    data class Image(
        val viewX: Float,
        val viewY: Float,
        val viewWidth: Float,
        val viewHeight: Float,
        val shapes: List<Shape>,
        val pictures: List<Picture> = emptyList(),
    )

    // One java.util.regex Matcher per text, not Kotlin's Regex.findAll: on Android, findAll hands
    // the whole text to ICU again for every match, so a page's preview cost time in its length
    // times its shapes. The performance notebook's thumbnails took 0.5 to 1 s of CPU after each
    // open (#183).
    private val elementPattern = java.util.regex.Pattern.compile("""<(path|line|circle|rect|svg|g|image)\b([^>]*)>""", java.util.regex.Pattern.CASE_INSENSITIVE)
    private val attrPattern = java.util.regex.Pattern.compile("""([a-zA-Z:-]+)\s*=\s*("([^"]*)"|'([^']*)')""")

    fun parse(svg: String): Image? {
        if (svg.isBlank()) return null
        var view: FloatArray? = null
        val shapes = ArrayList<Shape>()
        val pictures = ArrayList<Picture>()
        var groupAttrs: Map<String, String> = emptyMap()
        val m = elementPattern.matcher(svg)
        while (m.find()) {
            val tag = m.group(1).lowercase()
            val attrs = attributes(m.group(2))
            when (tag) {
                "svg" -> view = viewBox(attrs)
                // Only the paint of the innermost open group is inherited. Good enough for the
                // flat files the core writes.
                "g" -> groupAttrs = attrs
                "image" -> pictureOf(attrs, shapes.size)?.let { pictures += it }
                else -> shapeOf(tag, groupAttrs + attrs)?.let { shapes += it }
            }
        }
        val v = view ?: return null
        return Image(v[0], v[1], v[2], v[3], shapes, pictures)
    }

    private fun pictureOf(a: Map<String, String>, after: Int): Picture? {
        val href = (a["href"] ?: a["xlink:href"])?.replace("&amp;", "&")?.takeIf { it.startsWith("assets/") } ?: return null
        val w = a["width"]?.let(::number) ?: return null
        val h = a["height"]?.let(::number) ?: return null
        if (w <= 0f || h <= 0f) return null
        return Picture(href, a["x"]?.let(::number) ?: 0f, a["y"]?.let(::number) ?: 0f, w, h, after)
    }

    private fun attributes(text: String): Map<String, String> {
        val out = HashMap<String, String>()
        val m = attrPattern.matcher(text)
        while (m.find()) out[m.group(1).lowercase()] = m.group(3) ?: m.group(4) ?: ""
        return out
    }

    private fun viewBox(attrs: Map<String, String>): FloatArray? {
        attrs["viewbox"]?.let { box ->
            val n = box.trim().split(Regex("[\\s,]+")).mapNotNull { it.toFloatOrNull() }
            if (n.size == 4 && n[2] > 0f && n[3] > 0f) return n.toFloatArray()
        }
        val w = attrs["width"]?.let(::number)
        val h = attrs["height"]?.let(::number)
        return if (w != null && h != null && w > 0f && h > 0f) floatArrayOf(0f, 0f, w, h) else null
    }

    private fun number(s: String): Float? = s.trim().removeSuffix("pt").removeSuffix("px").toFloatOrNull()

    private fun shapeOf(tag: String, a: Map<String, String>): Shape? {
        fun f(name: String) = a[name]?.let(::number) ?: 0f
        val d = when (tag) {
            "path" -> a["d"]?.takeIf { it.isNotBlank() } ?: return null
            "line" -> "M${f("x1")} ${f("y1")}L${f("x2")} ${f("y2")}"
            "circle" -> {
                val r = f("r")
                if (r <= 0f) return null
                val cx = f("cx")
                val cy = f("cy")
                "M${cx - r} ${cy}a$r $r 0 1 0 ${2 * r} 0a$r $r 0 1 0 ${-2 * r} 0Z"
            }
            "rect" -> {
                val w = f("width")
                val h = f("height")
                if (w <= 0f || h <= 0f) return null
                "M${f("x")} ${f("y")}h${w}v${h}h${-w}Z"
            }
            else -> return null
        }
        val opacity = a["opacity"]?.toFloatOrNull() ?: 1f
        // SVG fills black by default; lines have no fill.
        val defaultFill = if (tag == "line") "none" else "#000000"
        val fill = color(a["fill"] ?: defaultFill, opacity * (a["fill-opacity"]?.toFloatOrNull() ?: 1f))
        val stroke = color(a["stroke"] ?: "none", opacity * (a["stroke-opacity"]?.toFloatOrNull() ?: 1f))
        if (fill == null && stroke == null) return null
        return Shape(d, fill, stroke, a["stroke-width"]?.let(::number) ?: 1f)
    }

    /** "#RGB", "#RRGGBB" or "#RRGGBBAA" with an extra opacity, as ARGB. Null for "none". */
    internal fun color(value: String, opacity: Float): Int? {
        val v = value.trim()
        if (!v.startsWith("#")) return if (v == "none" || v == "transparent") null else 0xFF000000.toInt()
        val hex = v.substring(1)
        val full = when (hex.length) {
            3 -> hex.map { "$it$it" }.joinToString("") + "FF"
            6 -> hex + "FF"
            8 -> hex
            else -> return null
        }
        val argb = InkColor.toArgb("#$full")
        val alpha = (((argb ushr 24) and 0xFF) * opacity.coerceIn(0f, 1f)).toInt()
        return (alpha shl 24) or (argb and 0xFFFFFF)
    }
}
