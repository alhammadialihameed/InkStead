// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.PageVideo

/**
 * A video's frame on the page (PAG-27, flow 2 `Video on the page`): its first image, a play button and
 * its length. A video playing in place is drawn by its player over this.
 */
internal object VideoPainter {
    private val fill = ThreadLocal.withInitial { Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL } }
    private val text = ThreadLocal.withInitial { Paint(Paint.ANTI_ALIAS_FLAG).apply { isFakeBoldText = true } }

    /** Draws [o] when it is a video; false for other objects. */
    fun draw(canvas: Canvas, o: CanvasObject, images: ImageCache?): Boolean {
        val video = PageVideo.of(o) ?: return false
        val box = RectF(o.x, o.y, o.x + o.w, o.y + o.h)
        val p = fill.get()!!
        canvas.save()
        canvas.clipPath(Path().apply { addRoundRect(box, 6f, 6f, Path.Direction.CW) })
        p.color = 0xFF1A1A1A.toInt()
        canvas.drawRect(box, p)
        video.poster?.let { images?.get(it) }?.let { bmp ->
            val s = minOf(box.width() / bmp.width, box.height() / bmp.height)
            val w = bmp.width * s
            val h = bmp.height * s
            canvas.drawBitmap(bmp, null, RectF(box.centerX() - w / 2, box.centerY() - h / 2, box.centerX() + w / 2, box.centerY() + h / 2), null)
        }
        canvas.restore()
        // The play button.
        val side = minOf(56f, minOf(box.width(), box.height()) * 0.4f)
        p.color = 0xA0000000.toInt()
        canvas.drawCircle(box.centerX(), box.centerY(), side / 2, p)
        p.color = 0xFFFFFFFF.toInt()
        canvas.drawPath(
            Path().apply {
                moveTo(box.centerX() - side * 0.1f, box.centerY() - side * 0.2f)
                lineTo(box.centerX() + side * 0.22f, box.centerY())
                lineTo(box.centerX() - side * 0.1f, box.centerY() + side * 0.2f)
                close()
            },
            p,
        )
        // The length, bottom right.
        val t = text.get()!!
        t.textSize = 11f
        t.color = 0xFFFFFFFF.toInt()
        val label = PageVideo.label(video.duration)
        val w = t.measureText(label)
        val chip = RectF(box.right - w - 14f, box.bottom - 24f, box.right - 6f, box.bottom - 8f)
        p.color = 0xA0000000.toInt()
        canvas.drawRoundRect(chip, 4f, 4f, p)
        canvas.drawText(label, chip.left + 4f, chip.bottom - 4f, t)
        return true
    }
}
