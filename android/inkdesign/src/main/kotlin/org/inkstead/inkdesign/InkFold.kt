// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import kotlin.math.roundToInt

/*
 * Folds (M3 foldable guidance: nothing on the hinge). A half-open foldable's hinge splits the window; a control
 * across it is hard to see and to press. The pattern, the same on every platform:
 *
 *  1. The app frame provides [LocalFolds]: the hinges that separate or hide part of the window, in window pixels
 *     (Android: currentWindowAdaptiveInfo().windowPosture.hingeList, isSeparating or isOccluding).
 *  2. A bar that runs across the window watches for a fold ([rememberFoldWatch]) and, while one splits it, takes
 *     its compact form, so each half holds a phone-width bar.
 *  3. A floating bar moves clear of the fold ([clearOfFold]) to the nearer side it fits on.
 *
 * A hinge can be a line (0 px wide on the emulated Pixel Fold): an element reaching over the line is across it.
 */

/** The hinges that split the window, in window pixels; empty on a flat screen. */
val LocalFolds = compositionLocalOf<List<Rect>> { emptyList() }

/** True when [box] reaches over [fold] (a 0-px-wide fold included). */
fun crossesFold(box: Rect, fold: Rect): Boolean =
    box.left < fold.right && box.right > fold.left && box.top < fold.bottom && box.bottom > fold.top

/** The first fold that [box] reaches over, or null. */
fun foldAcross(box: Rect, folds: List<Rect>): Rect? = folds.firstOrNull { crossesFold(box, it) }

/**
 * How far to move a span starting at [x] and [width] wide, so it no longer reaches over [fold] and stays within
 * [min]..[max]: toward the side it moves least on, of the sides it fits; 0 when it fits on neither.
 */
fun shiftClearOfFold(x: Float, width: Float, fold: Rect, min: Float, max: Float): Float {
    val toStart = fold.left - (x + width)
    val toEnd = fold.right - x
    val fitsStart = x + toStart >= min
    val fitsEnd = x + width + toEnd <= max
    return when {
        fitsStart && fitsEnd -> if (-toStart <= toEnd) toStart else toEnd
        fitsStart -> toStart
        fitsEnd -> toEnd
        else -> 0f
    }
}

/**
 * Moves this element clear of a fold it would reach over, within the window: a floating bar sits wholly in one
 * half (it may leave a narrow parent, as a bar centered in a column does). Nothing changes on a flat screen.
 */
fun Modifier.clearOfFold(): Modifier = composed {
    val folds = LocalFolds.current
    if (folds.isEmpty()) {
        this
    } else {
        this.layout { measurable, constraints ->
            val placeable = measurable.measure(constraints)
            layout(placeable.width, placeable.height) {
                var dx = 0f
                coordinates?.let { c ->
                    val at = c.positionInWindow()
                    val box = Rect(at.x, at.y, at.x + placeable.width, at.y + placeable.height)
                    foldAcross(box, folds)?.let { fold ->
                        val area = c.findRootCoordinates().boundsInWindow()
                        dx = shiftClearOfFold(box.left, box.width, fold, area.left, area.right)
                    }
                }
                placeable.place(dx.roundToInt(), 0)
            }
        }
    }
}

/** Whether a fold splits the element [modifier] is on; see [rememberFoldWatch]. */
@Stable
class FoldWatch internal constructor() {
    /** True while a fold splits the watched element. */
    var split by mutableStateOf(false)
        internal set

    /** Put this on the element to watch (a bar across the window, or the screen it sits in). */
    lateinit var modifier: Modifier
        internal set
}

/** Watches whether a fold splits an element: a bar across the window then takes its compact form. */
@Composable
fun rememberFoldWatch(): FoldWatch {
    val folds = LocalFolds.current
    val watch = remember { FoldWatch() }
    watch.modifier = Modifier.onGloballyPositioned { watch.split = foldAcross(it.boundsInWindow(), folds) != null }
    SideEffect { if (folds.isEmpty()) watch.split = false }
    return watch
}
