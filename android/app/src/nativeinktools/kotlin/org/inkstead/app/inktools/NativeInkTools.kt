// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.inktools

import org.inkstead.app.core.NativeLibrary
import org.inkstead.app.core.NativeNotebook
import org.inkstead.app.core.NativePage
import org.inkstead.app.core.toFfi
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.core.FillStroke
import org.inkstead.core.FingerModifierTracker
import org.inkstead.core.InkLibrary
import org.inkstead.core.MathSettings
import org.inkstead.core.Rect
import org.inkstead.core.fingerModifierFor
import org.inkstead.core.snapStraightLine
import org.inkstead.core.FingerModifiers as FfiFingerModifiers
import org.inkstead.core.FingerVerdict as FfiFingerVerdict
import org.inkstead.core.LiveMathLine as FfiLiveMathLine

/**
 * [InkToolsApi] on top of the M10 UniFFI bindings. Only translates types. InkToolsBridge finds
 * this object by name; it is compiled only when the bindings carry the M10 ink tools (see
 * app/build.gradle.kts).
 */
object NativeInkTools : InkToolsFactory {
    override fun forLibrary(library: InkLibraryHandle): InkToolsApi? = (library as? NativeLibrary)?.let { Native(it.lib) }

    private class Native(private val lib: InkLibrary) : InkToolsApi {
        override val isNative: Boolean get() = true

        override fun fingerModifiers(): FingerModifiers = lib.fingerModifiers().toApp()

        override fun setFingerModifiers(value: FingerModifiers) = lib.setFingerModifiers(value.toFfi())

        override fun fillGapMm(): Float = lib.fillGapMm()

        override fun setFillGapMm(mm: Float) = lib.setFillGapMm(mm)

        override fun newTracker(): ModifierTracker = Tracker(FingerModifierTracker())

        override fun behaviorFor(settings: FingerModifiers, tool: String, fingerDrawing: Boolean, readMode: Boolean): String =
            fingerModifierFor(settings.toFfi(), tool, fingerDrawing, readMode)

        override fun snap(x0: Float, y0: Float, x1: Float, y1: Float): Pair<Float, Float> {
            val e = snapStraightLine(x0, y0, x1, y1)
            return e[0] to e[1]
        }

        override fun beginFill(page: InkPageHandle, x: Float, y: Float, view: InkRect, widthMm: Float, gapMm: Float): FillSession? {
            val p = (page as? NativePage)?.page ?: return null
            return Fill(p.beginFill(x, y, Rect(view.x, view.y, view.width, view.height), widthMm, gapMm, null))
        }

        override fun commitFill(page: InkPageHandle, fill: FillSession, color: String, opacity: Float): Boolean {
            val p = (page as? NativePage)?.page ?: return false
            val f = (fill as? Fill)?.inner ?: return false
            return p.commitFill(f, color, opacity) != null
        }

        override fun liveMathMode(notebook: InkNotebookHandle, pageId: String): LiveMathMode {
            val nb = (notebook as? NativeNotebook)?.nb ?: return LiveMathMode.Off
            return LiveMathMode.of(nb.liveMathMode(pageId))
        }

        override fun setLiveMathMode(notebook: InkNotebookHandle, pageId: String, mode: LiveMathMode) {
            (notebook as? NativeNotebook)?.nb?.setLiveMathMode(pageId, mode.key)
        }

        override fun liveMath(page: InkPageHandle, settings: LiveMathSettings): LiveMathPage {
            val p = (page as? NativePage)?.page ?: return LiveMathPage()
            val r = p.liveMath(MathSettings(settings.decimals.toUInt(), settings.degrees, settings.separator))
            return LiveMathPage(
                on = r.on,
                lines = r.lines.map { it.toApp() },
                changed = r.changed,
                updated = r.updated.map { it.toInt() },
            )
        }
    }

    private class Tracker(private val t: FingerModifierTracker) : ModifierTracker {
        override fun fingerDown(id: Long, x: Float, y: Float, radius: Float?, onPage: Boolean): FingerVerdict =
            t.fingerDown(id.toULong(), x, y, radius, onPage).toApp()

        override fun fingerMove(id: Long, x: Float, y: Float): FingerVerdict = t.fingerMove(id.toULong(), x, y).toApp()

        override fun fingerUp(id: Long): FingerVerdict = t.fingerUp(id.toULong()).toApp()

        override val isHeld: Boolean get() = t.isHeld()

        override fun heldAt(): Pair<Float, Float>? = t.heldAt().takeIf { it.size == 2 }?.let { it[0] to it[1] }

        override fun reset() = t.reset()
    }

    private class Fill(val inner: FillStroke) : FillSession {
        override fun addPoints(points: List<InkPoint>): FloatArray = inner.addPoints(points.map { it.toFfi() }).toFloatArray()

        override fun outline(): FloatArray = inner.outline().toFloatArray()

        override val canPaint: Boolean get() = inner.canPaint()
    }
}

private fun FfiFingerVerdict.toApp(): FingerVerdict = when (this) {
    FfiFingerVerdict.MODIFIER -> FingerVerdict.Modifier
    FfiFingerVerdict.GESTURE -> FingerVerdict.Gesture
    FfiFingerVerdict.IGNORE -> FingerVerdict.Ignore
    FfiFingerVerdict.RELEASED -> FingerVerdict.Released
}

private fun FfiFingerModifiers.toApp() = FingerModifiers(enabled, highlighter, pen, eraser, lasso, shapes)

private fun FingerModifiers.toFfi() = FfiFingerModifiers(enabled, highlighter, pen, eraser, lasso, shapes)

private fun List<Double>.rect(): InkRect =
    if (size == 4) InkRect(this[0].toFloat(), this[1].toFloat(), (this[2] - this[0]).toFloat(), (this[3] - this[1]).toFloat()) else InkRect(0f, 0f, 0f, 0f)

private fun FfiLiveMathLine.toApp() = LiveMathLine(
    line = line.toInt(),
    text = text,
    bbox = bbox.rect(),
    strokes = strokes,
    name = name,
    nameSpan = nameSpan?.bbox?.rect(),
    showsAnswer = showsAnswer,
    status = status,
    value = value,
    answer = answer,
    answerX = answerAt.getOrElse(0) { 0.0 }.toFloat(),
    answerY = answerAt.getOrElse(1) { 0.0 }.toFloat(),
    missing = missing,
    loopLines = loopLines.map { it.toInt() },
    duplicates = duplicates.map { it.toInt() },
    active = active,
    uses = uses,
    latex = latex,
    filled = filled,
    detail = detail,
)
