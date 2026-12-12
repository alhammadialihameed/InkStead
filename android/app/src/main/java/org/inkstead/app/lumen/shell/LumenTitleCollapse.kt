// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableFloatState
import androidx.compose.runtime.Stable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow

/**
 * The large title of a place that draws its own ([LumenShell.ownsTitle]) moves into the shell's top app bar once the
 * page scrolls it away, as the M3 large top app bar does: the bar's title fades in when the middle of the large title
 * passes the bar's bottom edge, and out again when it comes back. Reduce motion and e-ink: it shows at once.
 *
 * The place marks its large title with [lumenLargeTitle]; the frame keeps one [LumenTitleCollapse] per page and reads
 * [LumenTitleCollapse.inBar] for its bar. Places do nothing else, and say nothing about the bar.
 */
@Stable
class LumenTitleCollapse internal constructor(private val bar: MutableFloatState) {
    private var titleMiddle by mutableFloatStateOf(Float.NaN)
    private var titles by mutableIntStateOf(0)
    private var seen by mutableStateOf(false)

    /** Whether the bar shows the place's title now. */
    val inBar: Boolean get() = inBar(seen, titles, titleMiddle, bar.floatValue)

    internal fun shown() {
        titles++
        seen = true
    }

    /** The page shows no large title (an empty folder): the bar keeps the title. */
    internal fun none() {
        seen = true
    }

    internal fun gone() {
        titles--
    }

    internal fun at(middle: Float) {
        titleMiddle = middle
    }

    companion object {
        /**
         * The bar shows the title once the page has drawn its large title and that title is gone: scrolled past the
         * bar's bottom edge ([barBottom], window px), or out of the list altogether. Before the page drew it, never, so
         * the bar does not flash the title while the page loads.
         */
        fun inBar(seen: Boolean, titles: Int, titleMiddle: Float, barBottom: Float): Boolean = when {
            !seen -> false
            titles <= 0 -> true
            titleMiddle.isNaN() || barBottom.isNaN() -> false
            else -> titleMiddle <= barBottom
        }
    }
}

/** The frame's titles, one per page, and where its bar ends. */
@Stable
class LumenTitleCollapses {
    private val barBottom = mutableFloatStateOf(Float.NaN)
    private val pages = mutableMapOf<Any, LumenTitleCollapse>()

    /** The collapse of the page [key] (a place, or a phone tab with its place). */
    fun of(key: Any): LumenTitleCollapse = pages.getOrPut(key) { LumenTitleCollapse(barBottom) }

    /** The page left the screen: the next visit starts with its title in the page, not in the bar. */
    internal fun leave(key: Any) {
        pages.remove(key)
    }

    /** On the frame's top app bar: records where the bar ends. */
    val bar: Modifier = Modifier.onGloballyPositioned { barBottom.floatValue = it.boundsInWindow().bottom }
}

@Composable
fun rememberLumenTitleCollapses(): LumenTitleCollapses = remember { LumenTitleCollapses() }

/** The collapse of the page being composed; null outside the Lumen shell. */
val LocalLumenTitleCollapse = compositionLocalOf<LumenTitleCollapse?> { null }

/** Around the page [key] of the frame: its large title reports to the page's own collapse, also during a switch. */
@Composable
fun LumenTitlePage(collapses: LumenTitleCollapses, key: Any, content: @Composable () -> Unit) {
    DisposableEffect(collapses, key) { onDispose { collapses.leave(key) } }
    CompositionLocalProvider(LocalLumenTitleCollapse provides collapses.of(key), content = content)
}

/** In a page that has no large title right now (an empty folder, an error), so that the bar shows the place's title. */
@Composable
fun LumenNoLargeTitle() {
    val collapse = LocalLumenTitleCollapse.current ?: return
    LaunchedEffect(collapse) { collapse.none() }
}

/** On a place's large title: lets the shell's bar take the title over when the page scrolls it away. */
@Composable
fun Modifier.lumenLargeTitle(): Modifier {
    val collapse = LocalLumenTitleCollapse.current ?: return this
    DisposableEffect(collapse) {
        collapse.shown()
        onDispose { collapse.gone() }
    }
    // Not boundsInWindow: that is clipped by the list, and the title's middle is where it would be unclipped.
    return onGloballyPositioned { collapse.at(it.positionInWindow().y + it.size.height / 2f) }
}
