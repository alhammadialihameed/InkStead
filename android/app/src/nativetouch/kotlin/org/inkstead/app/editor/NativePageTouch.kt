// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.ui.PalmSize
import org.inkstead.core.TouchHoldToShape
import org.inkstead.core.TouchMeaning as FfiMeaning
import org.inkstead.core.TouchModel
import org.inkstead.core.TouchPalmSize
import org.inkstead.core.TouchPhase as FfiPhase
import org.inkstead.core.TouchPointer as FfiPointer
import org.inkstead.core.TouchRules
import org.inkstead.core.TouchTapAction
import org.inkstead.core.palmRadiusPt

/**
 * [PageTouchModel] on the core's touch model (ADR 0001). Only translates types. PageTouches
 * finds this object by name; it is compiled only when the bindings carry the touch model (see
 * app/build.gradle.kts).
 */
object NativePageTouch : PageTouchFactory, PalmRadii {
    override fun newModel(): PageTouchModel = Model(TouchModel())

    override fun palmRadius(size: PalmSize): Float = palmRadiusPt(
        when (size) {
            PalmSize.Small -> TouchPalmSize.SMALL
            PalmSize.Medium -> TouchPalmSize.MEDIUM
            PalmSize.Large -> TouchPalmSize.LARGE
        },
    )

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
