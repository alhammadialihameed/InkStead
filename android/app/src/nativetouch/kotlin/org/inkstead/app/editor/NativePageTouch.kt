// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.core.NativeNotebook
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ui.PalmSize
import org.inkstead.core.PageFlowDirection
import org.inkstead.core.PageFlowLayout
import org.inkstead.core.PageFlowSize
import org.inkstead.core.pageFlowGap
import org.inkstead.core.TouchHoldToShape
import org.inkstead.core.TouchMeaning as FfiMeaning
import org.inkstead.core.TouchModel
import org.inkstead.core.TouchPalmSize
import org.inkstead.core.TouchPhase as FfiPhase
import org.inkstead.core.TouchPointer as FfiPointer
import org.inkstead.core.TouchHand
import org.inkstead.core.TouchRules
import org.inkstead.core.TouchTapAction
import org.inkstead.core.palmRadiusPt

/**
 * [PageTouchModel] on the core's touch model (ADR 0001). Only translates types. PageTouches
 * finds this object by name; it is compiled only when the bindings carry the touch model (see
 * app/build.gradle.kts).
 */
object NativePageTouch : PageTouchFactory {
    override fun newModel(recordTo: String?): PageTouchModel = Model(TouchModel().also { m -> recordTo?.let { m.recordTo(it) } })

    override fun palmRadius(size: PalmSize): Float = palmRadiusPt(
        when (size) {
            PalmSize.Small -> TouchPalmSize.SMALL
            PalmSize.Medium -> TouchPalmSize.MEDIUM
            PalmSize.Large -> TouchPalmSize.LARGE
        },
    )

    override fun pageFlow(sizes: List<Pair<Float, Float>>, row: Boolean, rightToLeft: Boolean): NotebookPageFlow {
        val ffi = sizes.map { (w, h) -> PageFlowSize(w.toDouble(), h.toDouble()) }
        return Flow(if (row) PageFlowLayout.row(ffi, pageFlowGap(), rightToLeft) else PageFlowLayout(ffi, pageFlowGap()), row)
    }

    override fun flowDirection(notebook: InkNotebookHandle): FlowDirection? =
        (notebook as? NativeNotebook)?.nb?.pageFlow()?.let { if (it == PageFlowDirection.HORIZONTAL) FlowDirection.Horizontal else FlowDirection.Vertical }

    override fun setFlowDirection(notebook: InkNotebookHandle, direction: FlowDirection): Boolean {
        val nb = (notebook as? NativeNotebook)?.nb ?: return false
        nb.setPageFlow(if (direction == FlowDirection.Horizontal) PageFlowDirection.HORIZONTAL else PageFlowDirection.VERTICAL)
        return true
    }

    private class Flow(private val layout: PageFlowLayout, override val isRow: Boolean) : NotebookPageFlow {
        override val slots: List<InkRect> = layout.slots().map { InkRect(it.x.toFloat(), it.y.toFloat(), it.width.toFloat(), it.height.toFloat()) }
        override val width: Float = layout.width().toFloat()
        override val height: Float = layout.height().toFloat()

        override fun pageAt(start: Float, length: Float): Int = layout.pageAt(start.toDouble(), length.toDouble()).toInt()

        override fun near(start: Float, length: Float, margin: Float): IntRange {
            val r = layout.near(start.toDouble(), length.toDouble(), margin.toDouble())
            return r.start.toInt() until maxOf(r.start, r.end).toInt()
        }

        override fun rest(page: Int, start: Float, length: Float): Float =
            layout.rest(page.coerceAtLeast(0).toUInt(), start.toDouble(), length.toDouble()).toFloat()

        override fun settle(from: Int, start: Float, projected: Float, length: Float, speed: Float): Pair<Int, Float> {
            val r = layout.settle(from.coerceAtLeast(0).toUInt(), start.toDouble(), projected.toDouble(), length.toDouble(), speed.toDouble())
            return r.page.toInt() to r.start.toFloat()
        }
    }

    private class Model(private val model: TouchModel) : PageTouchModel {
        override fun setRules(rules: PageTouchRules) = model.setRules(
            TouchRules(
                fingerDrawing = rules.fingerDrawing,
                palmRadiusPt = rules.palmRadius,
                undoTap = rules.undoTap,
                redoTap = rules.redoTap,
                readMode = rules.readMode,
                holdToShape = when (rules.holdToShape) {
                    HoldToShape.Off -> TouchHoldToShape.OFF
                    HoldToShape.Short -> TouchHoldToShape.SHORT
                    HoldToShape.Long -> TouchHoldToShape.LONG
                },
                writingHand = when (rules.writingHand) {
                    org.inkstead.app.ui.WritingHand.Left -> TouchHand.LEFT
                    org.inkstead.app.ui.WritingHand.Right -> TouchHand.RIGHT
                    null -> null
                },
            ),
        )

        override fun setWhiteboard(whiteboard: Boolean) = model.setWhiteboard(whiteboard)

        override fun touch(id: Long, pointer: TouchPointer, phase: TouchPhase, x: Float, y: Float, radius: Float?, timeMs: Double, onObject: Boolean): TouchMeaning {
            val meaning = model.touch(id.toULong(), pointer.ffi, phase.ffi, x, y, radius, timeMs, onObject)
            return when (meaning) {
                FfiMeaning.DRAWING_STROKE -> TouchMeaning.DrawingStroke
                FfiMeaning.SCROLL -> TouchMeaning.Scroll
                FfiMeaning.PALM -> TouchMeaning.Palm
                FfiMeaning.HELD_FINGER -> TouchMeaning.HeldFinger
                FfiMeaning.OBJECT_TAP -> TouchMeaning.ObjectTap
                FfiMeaning.LONG_PRESS -> TouchMeaning.LongPress
            }
        }

        override val heldFinger: Pair<Float, Float>?
            get() = model.heldFinger().takeIf { it.size == 2 }?.let { it[0] to it[1] }

        override fun scrollBlocked(nowMs: Double): Boolean = model.scrollBlocked(nowMs)

        override fun longPress(nowMs: Double): Boolean = model.longPress(nowMs)

        override fun shapeHoldIn(nowMs: Double): Double? = model.shapeHoldIn(nowMs).takeIf { it >= 0.0 }

        override fun tap(fingers: Int, taps: Int, startMs: Double, endMs: Double): PageTapAction =
            when (model.tap(fingers.toUInt(), taps.toUInt(), startMs, endMs)) {
                TouchTapAction.UNDO -> PageTapAction.Undo
                TouchTapAction.REDO -> PageTapAction.Redo
                TouchTapAction.SWITCH_ZOOM -> PageTapAction.SwitchZoom
                TouchTapAction.FIT_EVERYTHING -> PageTapAction.FitEverything
                TouchTapAction.NOTHING -> PageTapAction.Nothing
            }

        override val doubleTapFingers: Int get() = model.doubleTapFingers().toInt()

        override fun zoomLimits(pageWidth: Float, wholePage: Float?): ClosedFloatingPointRange<Float> {
            val limits = model.zoomLimits(pageWidth.toDouble(), wholePage?.toDouble())
            return limits.min.toFloat()..maxOf(limits.min, limits.max).toFloat()
        }

        override fun isPalmSized(radius: Float): Boolean = model.isPalmSized(radius)

        override fun wouldDraw(pointer: TouchPointer, radius: Float?, nowMs: Double): Boolean = model.wouldDraw(pointer.ffi, radius, nowMs)

        override fun switchZoom(current: Float, pageWidth: Float): Float = model.switchZoom(current.toDouble(), pageWidth.toDouble()).toFloat()

        override fun letGoHeldFinger(timeMs: Double): Boolean = model.letGoHeldFinger(timeMs)

        override val downIds: List<Long> get() = model.downIds().map { it.toLong() }

        override fun reset() = model.reset()
    }

    private val TouchPointer.ffi: FfiPointer
        get() = when (this) {
            TouchPointer.Pen -> FfiPointer.PEN
            TouchPointer.Finger -> FfiPointer.FINGER
            TouchPointer.Mouse -> FfiPointer.MOUSE
        }

    private val TouchPhase.ffi: FfiPhase
        get() = when (this) {
            TouchPhase.Down -> FfiPhase.DOWN
            TouchPhase.Move -> FfiPhase.MOVE
            TouchPhase.Up -> FfiPhase.UP
            TouchPhase.Cancel -> FfiPhase.CANCEL
        }
}
