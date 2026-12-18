// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.content.Context
import android.graphics.Canvas
import android.widget.EdgeEffect
import android.widget.FrameLayout

/**
 * The canvas inside the system's overscroll effect (Android 12+: the stretch): scrolling past
 * the first or last page of a notebook stretches it, and it springs back when the fingers lift or
 * a fling reaches the end, as every scrolling list on Android does. [InkSurfaceView] reports how
 * far a scroll went past an end; this frame draws the effect over it, and on Android 12 and later
 * the stretch also moves the canvas's surface.
 */
class StretchFrame(context: Context, val ink: InkSurfaceView) : FrameLayout(context) {
    private val top = EdgeEffect(context)
    private val bottom = EdgeEffect(context)
    private val left = EdgeEffect(context)
    private val right = EdgeEffect(context)

    init {
        setWillNotDraw(false)
        addView(ink, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        ink.onOverscroll = ::pull
        ink.onOverscrollRelease = ::release
    }

    /** The fingers moved the page [dx], [dy] px past an end, at ([x], [y]). */
    private fun pull(dx: Float, dy: Float, x: Float, y: Float) {
        // No stretch in e-ink mode: it is drawn frame by frame, each a refresh of the panel.
        if (width == 0 || height == 0 || ink.eInk) return
        // Pulling down at the top: the page would move down, past its first edge.
        if (dy > 0) top.pullBy(dy / height, x / width)
        if (dy < 0) bottom.pullBy(-dy / height, 1f - x / width)
        if (dx > 0) left.pullBy(dx / width, 1f - y / height)
        if (dx < 0) right.pullBy(-dx / width, y / height)
        postInvalidateOnAnimation()
    }

    /** The fingers lifted ([vx], [vy] 0), or a fling reached an end at that speed in px/s. */
    private fun release(vx: Float, vy: Float) {
        if (ink.eInk && top.isFinished && bottom.isFinished && left.isFinished && right.isFinished) return
        if (vx == 0f && vy == 0f) {
            for (e in listOf(top, bottom, left, right)) e.onRelease()
        } else {
            if (vy > 0) top.onAbsorb(vy.toInt())
            if (vy < 0) bottom.onAbsorb(-vy.toInt())
            if (vx > 0) left.onAbsorb(vx.toInt())
            if (vx < 0) right.onAbsorb(-vx.toInt())
        }
        postInvalidateOnAnimation()
    }

    /** Whether the last frame drew an effect: then one more frame is drawn without it. */
    private var drew = false

    override fun dispatchDraw(canvas: Canvas) {
        super.dispatchDraw(canvas)
        val anyActive = !(top.isFinished && bottom.isFinished && left.isFinished && right.isFinished)
        var more = false
        if (!top.isFinished) {
            more = top.draw(canvas) or more
        }
        if (!bottom.isFinished) {
            val save = canvas.save()
            canvas.rotate(180f, width / 2f, height / 2f)
            more = bottom.draw(canvas) or more
            canvas.restoreToCount(save)
        }
        if (!left.isFinished) {
            val save = canvas.save()
            canvas.rotate(270f)
            canvas.translate(-height.toFloat(), 0f)
            left.setSize(height, width)
            more = left.draw(canvas) or more
            canvas.restoreToCount(save)
        }
        if (!right.isFinished) {
            val save = canvas.save()
            canvas.rotate(90f)
            canvas.translate(0f, -width.toFloat())
            right.setSize(height, width)
            more = right.draw(canvas) or more
            canvas.restoreToCount(save)
        }
        // A stretch is part of the frame it was drawn in: a last frame without it leaves the page as it was.
        if (more || anyActive || drew) postInvalidateOnAnimation()
        drew = anyActive
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        top.setSize(w, h)
        bottom.setSize(w, h)
        left.setSize(h, w)
        right.setSize(h, w)
    }

    /** onPullDistance from Android 12; onPull, its older form, on Android 10 and 11. */
    private fun android.widget.EdgeEffect.pullBy(delta: Float, displacement: Float) {
        if (android.os.Build.VERSION.SDK_INT >= 31) onPullDistance(delta, displacement) else onPull(delta, displacement)
    }
}
