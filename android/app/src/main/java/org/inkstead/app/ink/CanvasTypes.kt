// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/*
 * The app's copy of the M4 canvas types in the core API (advanced pen and canvas). Same rule as
 * Model.kt: the editor only uses these, and the native adapter maps them one to one. Names follow
 * the core, except the core's `Selection`, which is [CanvasSelection] here because the M1 editor
 * already has a `Selection` (the lasso box on screen).
 */

enum class LineStyle { Solid, Dashed, Dotted }

/**
 * The full pen style for new strokes and shapes (PEN-08, PEN-19, PEN-28). [StrokeStyle] stays the
 * M1 input record; this one adds line style, opacity, the nib of the calligraphy pen, fill,
 * arrowheads and the tape pattern.
 */
data class PenStyle(
    val tool: PenTool,
    val color: String,
    val width: Float,
    val lineStyle: LineStyle = LineStyle.Solid,
    val opacity: Float = 1f,
    /** Calligraphy nib angle in degrees, 0 to 90 (PEN-28). */
    val nibAngle: Float = 30f,
    /** Thick to thin ratio of the nib, 6 means 6:1. */
    val ratio: Float = 6f,
    /** Fill color for shapes, "#RRGGBBAA", or null for none. */
    val fill: String? = null,
    /** none, start, end or both. */
    val heads: String = "none",
    /** Tape pattern: solid, stripes, dots, checks or washi. */
    val pattern: String = "solid",
    /** Watercolor (PEN-34): how wet, 0 (dry) to 1 (very wet). */
    val wetness: Float = Watercolor.DEFAULT_WETNESS,
    /** Watercolor: the paper texture. */
    val texture: Boolean = true,
) {
    val strokeStyle: StrokeStyle get() = StrokeStyle(tool, color, width)

    companion object {
        fun of(style: StrokeStyle) = PenStyle(style.tool, style.color, style.width)
    }
}

/** A recognized or panel shape: [kind], the `.inkj` shape JSON in [params], and its outline. */
class ShapeFit(val kind: String, val params: String, val outline: FloatArray) {
    override fun equals(other: Any?): Boolean =
        other is ShapeFit && other.kind == kind && other.params == params && other.outline.contentEquals(outline)

    override fun hashCode(): Int = (kind.hashCode() * 31 + params.hashCode()) * 31 + outline.contentHashCode()

    override fun toString(): String = "ShapeFit($kind, $params)"
}

/** A group of the shape panel (PEN-33): `basic`, `lines` ("Lines and curves") or `marks`, in panel order. */
data class ShapePanelGroup(val id: String, val kinds: List<String>)

/** A polyline, closed polyline or curve made point by point; [thinned] when over 500 points were thinned (say so once). */
data class PointShape(val fit: ShapeFit, val thinned: Boolean)

/** One handle of a shape (PEN-33), in the shape's own coordinates. */
data class ShapeHandle(val id: String, val x: Float, val y: Float)

/**
 * A shape after a handle drag, and what to show next to the pen: [valueKind] is `none`, `percent`
 * (a pie: "60 % · 40 %"), `cornerRadius` ("Corner 40") or `periods` (a wave).
 */
data class ShapeHandleDrag(val fit: ShapeFit, val valueKind: String, val value: Float)

/** The mirror axis of PEN-29. [kind] is vertical, horizontal or both. */
data class MirrorAxis(val kind: String, val x: Float, val y: Float, val angleDeg: Float = 0f)

/** Where the ruler, set square or protractor lies on the page (PEN-21), and the drawing scale. */
data class RulerPose(val kind: String, val x: Float, val y: Float, val angleDeg: Float, val scale: Float = 1f)

/** [strokeId]: the new stroke's id, made at pen-down (pencil T3); null: the core makes one. */
data class CommitOptions(
    val scribble: Boolean = false,
    val mirror: MirrorAxis? = null,
    val ruler: RulerPose? = null,
    val strokeId: String? = null,
)

/** What a pen-up did: [kind] is stroke, scribble or ruled; [lengthPt] the length of a ruled line. */
data class CommitResult(val change: PageChange, val kind: String, val lengthPt: Float)

/** A measurement (PEN-21): [kind] is length, angle, area or perimeter; [label] is ready to show. */
data class Measurement(val kind: String, val value: Float, val label: String)

enum class ObjectKind { Text, Table, Image, Sticker, Link, LinkCard, Frame, Connector, Checkbox, Unknown }

/**
 * An object on a page (PAG-19). The base fields are copied out of [json], which holds the whole
 * object as the `.inkj` stores it. [h] below zero means the height grows with the content.
 * [path] is a computed outline or polyline the renderer draws, for connectors and frames.
 */
class CanvasObject(
    val id: String,
    val kind: ObjectKind,
    val layer: String,
    val z: String,
    val x: Float,
    val y: Float,
    val w: Float,
    val h: Float,
    val rot: Float,
    val locked: Boolean,
    val group: String?,
    val link: String?,
    val json: String,
    val path: FloatArray = FloatArray(0),
    /**
     * True when [path] is a polygon to fill (the native core: a connector's line and arrowheads
     * already styled), false when it is the centre line (the stub).
     */
    val pathIsOutline: Boolean = false,
) {
    val bounds: InkRect get() = InkRect(x, y, maxOf(w, 0f), if (h < 0f && kind == ObjectKind.Text) grownTextHeight else maxOf(h, 0f))

    /**
     * The height of a text box that grows with its text, estimated as the core does
     * (`objects::text_height`), so taps, links and long presses reach it.
     */
    private val grownTextHeight: Float by lazy {
        val m = runCatching { Json.obj(json) }.getOrDefault(emptyMap())
        val size = ((m["style"] as? Map<*, *>)?.get("size") as? Number)?.toFloat() ?: 14f
        val width = maxOf((m["w"] as? Number)?.toFloat() ?: 200f, 20f)
        val perLine = maxOf(width / (size * 0.5f), 1f)
        val lines = ((m["md"] as? String).orEmpty()).split('\n').sumOf { l -> maxOf(kotlin.math.ceil(l.length / perLine).toDouble(), 1.0) }
        maxOf(lines.toFloat(), 1f) * size * 1.4f + 8f
    }

    /**
     * What the object covers on the page: [bounds] turned by [rot] degrees around its centre.
     * An image turned 90° is drawn wide although its box stays tall, so the selection and hit
     * tests use this.
     */
    val visualBounds: InkRect
        get() {
            val b = bounds
            if (rot % 360f == 0f) return b
            val a = Math.toRadians(rot.toDouble())
            val c = kotlin.math.abs(kotlin.math.cos(a)).toFloat()
            val s = kotlin.math.abs(kotlin.math.sin(a)).toFloat()
            val rw = b.width * c + b.height * s
            val rh = b.width * s + b.height * c
            val cx = b.x + b.width / 2
            val cy = b.y + b.height / 2
            return InkRect(cx - rw / 2, cy - rh / 2, rw, rh)
        }

    override fun toString(): String = "CanvasObject($id, $kind, $x, $y, $w, $h)"
}

data class Anchor(val name: String, val x: Float, val y: Float)

/** One end of a connector: on an object's [anchor], or loose at ([x], [y]) when [objectId] is null. */
data class ConnectorEnd(val objectId: String?, val anchor: String, val x: Float, val y: Float)

/** What the lasso picks up (PEN-13 settings). */
data class SelectKinds(
    val ink: Boolean = true,
    val highlights: Boolean = true,
    val shapes: Boolean = true,
    val tape: Boolean = true,
    val images: Boolean = true,
    val text: Boolean = true,
    val stickers: Boolean = true,
) {
    companion object {
        val All = SelectKinds()
    }
}

/** The core's `Selection`: strokes and objects, and how many locked items were left out. */
data class CanvasSelection(val strokes: List<String>, val objects: List<String>, val lockedSkipped: Int = 0) {
    val isEmpty: Boolean get() = strokes.isEmpty() && objects.isEmpty()
    val size: Int get() = strokes.size + objects.size
    val ids: List<String> get() = strokes + objects

    companion object {
        val None = CanvasSelection(emptyList(), emptyList())
    }
}

/** A snapped move (PEN-24): the corrected offset, guide lines `x1, y1, x2, y2, ...` and an equal spacing. */
class SnapResult(val dx: Float, val dy: Float, val guides: FloatArray, val spacing: Float?)

/** "Erase only" (PEN-11). With nothing set, everything matches. */
data class EraseFilter(
    val ink: Boolean = false,
    val highlights: Boolean = false,
    val shapes: Boolean = false,
    val tape: Boolean = false,
    val color: String? = null,
    val layer: String? = null,
) {
    val isActive: Boolean get() = ink || highlights || shapes || tape || color != null || layer != null

    companion object {
        val None = EraseFilter()
    }
}

/** A notebook layer (PEN-20) as seen from one page. */
data class LayerInfo(
    val id: String,
    val name: String,
    val order: Int,
    val visible: Boolean,
    val locked: Boolean,
    val opacity: Float,
    /** Hidden on the page the list was read for ("Hide on this page"). */
    val hiddenOnPage: Boolean,
    /** Set for layers in "Deleted layers". */
    val deletedAtMs: Long?,
) {
    val isDeleted: Boolean get() = deletedAtMs != null
    val shown: Boolean get() = visible && !hiddenOnPage && !isDeleted
}

/** An outline entry (PAG-11). [parent] is empty at the top level; [order] is a fractional index. */
data class OutlineItem(
    val id: String,
    val title: String,
    val pageId: String,
    val y: Float,
    val parent: String,
    val order: String,
    val pageDeleted: Boolean,
)

/** Where a link goes (PAG-12): [kind] is page, note, document, web or missing. */
data class LinkTarget(
    val kind: String,
    val path: String,
    val pageId: String? = null,
    val heading: String? = null,
    val page: Int? = null,
    val url: String? = null,
)

data class StickerPack(val id: String, val name: String, val builtin: Boolean, val hidden: Boolean)

/** A sticker in a pack (PAG-18). [kind] is png, svg or inkj; [path] the file to show. */
data class Sticker(val id: String, val name: String, val keywords: List<String>, val kind: String, val path: String)

/** What the planner builder asks for (PAG-22, LRN-15). Dates are ISO (`2027-01-01`). */
data class PlannerSpec(
    val title: String,
    val from: String,
    val to: String,
    /** year, month, week, day, habits, goals, notes. */
    val pages: List<String>,
    /** mon, sun or sat. */
    val weekStart: String,
    /** nl, en or ar. */
    val locale: String,
    val hijri: Boolean,
    /** light, calm or colorful. */
    val style: String,
    /** a4, a5, letter or screen. */
    val paper: String,
    /** horizontal, vertical or notes. */
    val weekLayout: String,
)

class ArtPath(val outline: FloatArray, val color: String, val fill: Boolean)

data class ArtText(val x: Float, val y: Float, val size: Float, val text: String, val weight: Int, val align: String, val rtl: Boolean)

data class Hotspot(val rect: InkRect, val pageId: String)

data class DaySlot(val date: String, val rect: InkRect)

/** A computed template (planners): what to draw under the ink, and where taps and days go. */
class TemplateArt(
    val paths: List<ArtPath>,
    val texts: List<ArtText>,
    val hotspots: List<Hotspot>,
    val slots: List<DaySlot>,
)

/** A new handwriting block in a note (MD-18). [embed] is the line to insert. */
data class InkBlockInfo(val svgPath: String, val inkjPath: String, val embed: String, val width: Float, val height: Float)
