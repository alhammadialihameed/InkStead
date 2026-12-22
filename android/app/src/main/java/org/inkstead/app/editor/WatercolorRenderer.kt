// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import org.inkstead.app.ink.CanvasGeometry
import org.inkstead.app.ink.CanvasPage
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.ink.Watercolor
import org.inkstead.app.ink.WatercolorPaint
import java.util.Collections
import java.util.WeakHashMap

/**
 * The watercolor brush on screen (PEN-34 T2, T5): each stroke in the layers the core describes
 * ([WatercolorPaint]), in its own layer so the paint never builds up within one stroke:
 *
 * 1. the bleed: the outline blurred by `bleedPt`, outside the body only;
 * 2. the body: the outline filled once;
 * 3. the rim: the outline stroked, clipped to itself and blurred, as the core's band inside the
 *    edge (`edgeWidthPt` deep, softened by half of it);
 * 4. the pools: soft discs, full in the middle and clear at the rim, clipped to the outline;
 * 5. the paper: the layer's alpha multiplied by the core's tile (`1 + strength * (t - 0.5) * 2`),
 *    as a mask of factor / (1 + strength) and the layer scaled back by 1 + strength on restore.
 *
 * Paint comes from the core once per stroke on the main thread ([prefetch]); the render thread only
 * reads the cache. A stroke without its paint yet is drawn as its plain body.
 */
object WatercolorRenderer {
    private class Entry(val dark: Boolean, val eInk: Boolean, val paint: WatercolorPaint?)

    /** Per stroke view: a changed stroke is a new view, so its paint is asked for again. */
    private val cache: MutableMap<StrokeView, Entry> = Collections.synchronizedMap(WeakHashMap())

    @Volatile private var tile: ByteArray? = null
    @Volatile private var cellPt: Float = Watercolor.TILE_CELL_PT
    private val masks = HashMap<Float, BitmapShader>()

    /** Asks the core for the paint of every watercolor stroke in [views] not asked for yet. Main thread. */
    fun prefetch(views: List<StrokeView>, page: CanvasPage?, geometry: CanvasGeometry?, dark: Boolean, eInk: Boolean) {
        if (page == null) return
        if (tile == null && geometry != null) {
            runCatching { geometry.watercolorTile() }.getOrNull()?.takeIf { it.size == Watercolor.TILE_SIZE * Watercolor.TILE_SIZE }?.let { t ->
                cellPt = runCatching { geometry.watercolorTileCellPt() }.getOrDefault(Watercolor.TILE_CELL_PT)
                tile = t
            }
        }
        for (v in views) {
            if (v.style.tool != PenTool.Watercolor) continue
            val e = cache[v]
            if (e != null && e.dark == dark && e.eInk == eInk) continue
            cache[v] = Entry(dark, eInk, runCatching { page.watercolorPaint(v.id, dark, eInk) }.getOrNull())
        }
    }

    /** The cached paint of [view], or null when it has none yet. */
    fun paintOf(view: StrokeView): WatercolorPaint? = cache[view]?.paint

    private class Paints {
        val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
        val rim = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeJoin = Paint.Join.ROUND; strokeCap = Paint.Cap.ROUND }
        val pool = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
        val mask = Paint().apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_IN); isFilterBitmap = false }
        val layer = Paint()
    }

    private val paints = ThreadLocal.withInitial { Paints() }

    /**
     * The Gaussian σ (px) that matches the core's reference blur of [sigmaPx]: three box blurs of
     * radius r = round(σ √3), whose spread is √(r (r + 1)), as the iPad and HarmonyOS draw it
     * (`referenceBlur`); null under half a pixel, where the core doesn't blur.
     */
    internal fun referenceSigmaPx(sigmaPx: Float): Float? {
        if (sigmaPx < 0.5f) return null
        val r = maxOf(1, Math.round(sigmaPx * Math.sqrt(3.0).toFloat()))
        return Math.sqrt(r * (r + 1.0)).toFloat()
    }

    /**
     * The [BlurMaskFilter] radius, in page pt, for the core's blur of [sigmaPt] pt at [scale] px per pt.
     * Android turns a radius into σ = 0.57735 × radius + 0.5 in the canvas's own units (pt here) and
     * scales that by the canvas's matrix, so the radius is worked out in pt. A σ under half a pt can't
     * be asked for that way; the smallest radius gives half a pt.
     */
    internal fun blurRadiusPt(sigmaPt: Float, scale: Float): Float? {
        val sigmaPx = referenceSigmaPx(sigmaPt * scale) ?: return null
        return maxOf(0.01f, (sigmaPx / scale - 0.5f) / 0.57735f)
    }

    /** Draws one watercolor stroke; [alpha] fades it (the eraser's preview, a layer's opacity). */
    fun draw(canvas: Canvas, r: RenderStroke, w: WatercolorPaint, scale: Float, alpha: Float) {
        val p = paints.get()!!
        val v = r.view
        // E-ink mode: the core's flat tint (PEN-34 T7), in black like the other ink (UI-10).
        val rgb = if (r.eInk) org.inkstead.app.ink.EinkInk.INK_RGB else InkColor.toArgb(w.color) and 0xFFFFFF
        val colorAlpha = (InkColor.toArgb(w.color) ushr 24) / 255f
        fun argb(a: Float) = ((a * colorAlpha).coerceIn(0f, 1f) * 255f + 0.5f).toInt() shl 24 or rgb
        // The bleed reaches three of its (reference) σ past the outline: the core's three box blurs of radius r.
        val bleedReach = referenceSigmaPx(w.bleedPt * scale)?.let { it / scale * 3f } ?: 0f
        val reach = bleedReach + w.edgeWidthPt + 2f
        val bounds = RectF(v.bbox.x - reach, v.bbox.y - reach, v.bbox.right + reach, v.bbox.bottom + reach)
        val texture = w.textureStrength > 0f && tile != null
        p.layer.alpha = (alpha.coerceIn(0f, 1f) * 255f + 0.5f).toInt()
        p.layer.colorFilter = if (texture) {
            // The mask below divides by 1 + strength; scaling alpha back here keeps the factor above 1.
            ColorMatrixColorFilter(ColorMatrix().apply { setScale(1f, 1f, 1f, 1f + w.textureStrength) })
        } else {
            null
        }
        val save = canvas.saveLayer(bounds, p.layer)
        // 1. The bleed, outside the body only.
        if (w.bleedAlpha > 0f && w.bleedPt > 0f) {
            val blur = blurRadiusPt(w.bleedPt, scale)
            canvas.save()
            canvas.clipOutPath(r.path)
            p.fill.color = argb(w.bleedAlpha)
            p.fill.maskFilter = blur?.let { BlurMaskFilter(it, BlurMaskFilter.Blur.NORMAL) }
            canvas.drawPath(r.path, p.fill)
            p.fill.maskFilter = null
            canvas.restore()
        }
        // 2. The body, filled once.
        p.fill.color = argb(w.bodyAlpha)
        canvas.drawPath(r.path, p.fill)
        canvas.save()
        canvas.clipPath(r.path)
        // 3. The rim: a band edgeWidthPt deep inside the edge, softened by half of it.
        if (w.edgeAlpha > 0f && w.edgeWidthPt > 0f) {
            p.rim.color = argb(w.edgeAlpha)
            p.rim.strokeWidth = w.edgeWidthPt * 2f
            p.rim.maskFilter = blurRadiusPt(w.edgeWidthPt / 2f, scale)?.let { BlurMaskFilter(it, BlurMaskFilter.Blur.NORMAL) }
            canvas.drawPath(r.path, p.rim)
            p.rim.maskFilter = null
        }
        // 4. The pools.
        val st = w.stamps
        var i = 0
        while (i + 3 < st.size) {
            val radius = st[i + 2]
            if (radius > 0f) {
                p.pool.shader = RadialGradient(st[i], st[i + 1], radius, argb(st[i + 3]), argb(0f), Shader.TileMode.CLAMP)
                canvas.drawCircle(st[i], st[i + 1], radius, p.pool)
            }
            i += 4
        }
        p.pool.shader = null
        canvas.restore()
        // 5. The paper.
        if (texture) {
            p.mask.shader = maskShader(w.textureStrength)
            canvas.drawRect(bounds, p.mask)
            p.mask.shader = null
        }
        canvas.restoreToCount(save)
    }

    /** The paper as an alpha mask, one pixel per tile cell, repeating from the page's corner. */
    private fun maskShader(strength: Float): BitmapShader? = synchronized(masks) {
        masks[strength]?.let { return it }
        val t = tile ?: return null
        val alphas = Watercolor.textureMask(t, strength)
        val bitmap = Bitmap.createBitmap(Watercolor.TILE_SIZE, Watercolor.TILE_SIZE, Bitmap.Config.ALPHA_8)
        bitmap.copyPixelsFromBuffer(java.nio.ByteBuffer.wrap(alphas))
        val shader = BitmapShader(bitmap, Shader.TileMode.REPEAT, Shader.TileMode.REPEAT)
        shader.setLocalMatrix(Matrix().apply { setScale(cellPt, cellPt) })
        masks[strength] = shader
        shader
    }
}
