// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BlendMode
import android.graphics.Canvas
import android.graphics.Paint
import org.inkstead.app.document.DocRect
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.document.PageText
import org.inkstead.app.editor.SceneRenderer
import org.inkstead.app.ink.StrokeView
import java.io.ByteArrayOutputStream

/**
 * The Excerpt Pen's image and text (DOC-10). The PNG is 300 dpi, at most 2,400 pixels on the
 * long side, with the reader's own ink drawn on top. Text comes only from the text layer, and
 * not at all when the PDF forbids copying (the core then gives no page text, Q-DOC-6).
 */
object Excerpts {
    private const val DPI_SCALE = 300f / 72f
    private const val MAX_SIDE = 2400f

    fun scaleFor(area: DocRect): Float = minOf(DPI_SCALE, MAX_SIDE / maxOf(area.width, area.height, 1f))

    /** Renders [area] of [page] with [strokes] on top. Blocking: run it off the main thread. */
    fun png(doc: DocumentHandle, page: Int, area: DocRect, strokes: List<StrokeView>): ByteArray {
        val scale = scaleFor(area)
        val base = doc.renderTile(page, scale, area)
        if (strokes.isEmpty()) return base
        val decoded = BitmapFactory.decodeByteArray(base, 0, base.size) ?: return base
        val bitmap = decoded.copy(Bitmap.Config.ARGB_8888, true)
        val canvas = Canvas(bitmap)
        canvas.scale(bitmap.width / area.width, bitmap.height / area.height)
        canvas.translate(-area.x, -area.y)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
        for (s in strokes) {
            val r = s.bbox
            if (r.x > area.right || r.right < area.x || r.y > area.bottom || r.bottom < area.y) continue
            val rs = SceneRenderer.renderStroke(s)
            paint.color = rs.argb
            paint.blendMode = if (rs.highlighter) BlendMode.MULTIPLY else null
            canvas.drawPath(rs.path, paint)
        }
        return ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        }
    }

    /** The text inside [area], in reading order. */
    fun text(pageText: PageText?, area: DocRect): String {
        val t = pageText ?: return ""
        val inside = t.glyphs.indices.filter { i ->
            val b = t.glyphs[i].box
            area.contains(b.centerX, b.centerY)
        }
        if (inside.isEmpty()) return ""
        return t.textOf(inside.first()..inside.last())
    }
}
