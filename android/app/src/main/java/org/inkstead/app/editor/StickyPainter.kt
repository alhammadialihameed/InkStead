// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.StickyNote

/**
 * Sticky notes on the page (PAG-26, flow 2 `Sticky note: open`, `Sticky notes: folded`): paper in the
 * note's color with a soft shadow, its text, and folded the first line and a turned-down corner. The
 * note's ink is drawn with the rest of the ink.
 */
internal object StickyPainter {
    private val fill = ThreadLocal.withInitial { Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL } }
    private val text = ThreadLocal.withInitial { TextPaint(Paint.ANTI_ALIAS_FLAG) }

    /** Draws [o] when it is a sticky note; false for other objects. [editing] is the object being typed in. */
    fun draw(canvas: Canvas, o: CanvasObject, scale: Float, editing: String?): Boolean {
        val note = StickyNote.of(o) ?: return false
        val r = StickyNote.shownRect(o, note)
        val box = RectF(r.x, r.y, r.right, r.bottom)
        val p = fill.get()!!
        p.color = InkColor.toArgb(note.color)
        p.setShadowLayer(4f / maxOf(scale, 0.1f), 0f, 1.5f / maxOf(scale, 0.1f), 0x33000000)
        canvas.drawRect(box, p)
        p.clearShadowLayer()
        val t = text.get()!!
        t.color = InkColor.toArgb(StickyNote.INK)
        if (note.folded) {
            val corner = box.width() * 0.28f
            val fold = Path().apply {
                moveTo(box.right - corner, box.bottom)
                lineTo(box.right, box.bottom - corner)
                lineTo(box.right - corner, box.bottom - corner)
                close()
            }
            p.color = 0x1F000000
            canvas.drawPath(fold, p)
            drawText(canvas, t, note.firstLine, box, inset = 4f, size = 9f, lines = 3, bold = true)
            return true
        }
        if (o.id != editing) drawText(canvas, t, note.text, box, StickyNote.PADDING, StickyNote.TEXT_SIZE, lines = Int.MAX_VALUE, bold = false)
        return true
    }

    private fun drawText(canvas: Canvas, t: TextPaint, s: String, box: RectF, inset: Float, size: Float, lines: Int, bold: Boolean) {
        if (s.isEmpty()) return
        t.textSize = size
        t.isFakeBoldText = bold
        val width = (box.width() - 2 * inset).toInt().coerceAtLeast(1)
        val layout = StaticLayout.Builder.obtain(s, 0, s.length, t, width)
            .setAlignment(Layout.Alignment.ALIGN_NORMAL)
            .setMaxLines(lines)
            .setEllipsize(if (lines == Int.MAX_VALUE) null else TextUtils.TruncateAt.END)
            .build()
        canvas.save()
        canvas.clipRect(box.left + inset, box.top + inset, box.right - inset, box.bottom - inset)
        canvas.translate(box.left + inset, box.top + inset)
        layout.draw(canvas)
        canvas.restore()
    }
}
