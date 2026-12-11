// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.LocalEink
import kotlin.math.sign

/*
 * The Lumen motion core (review/motion/HANDOFF.md): the one place where the Lumen elements of InkDesign and the app's
 * Lumen helpers (InkMotion.kt in the app) turn a motion token into an animation. The tokens are the generated
 * Motion.quick, standard, emphasized, fade and breathe; nothing here adds a duration or a curve of its own.
 *
 * Every helper asks [lumenMotionMode] first. Reduce motion turns a move into the reduced 160 ms crossfade and holds a
 * loop still; e-ink turns every animation off, as each frame is a refresh of the panel. The app's duration scale
 * (EinkMotion) still applies on top, so "Remove animations" also ends at once.
 */

/** Reduce motion, as the app has it (Settings › Accessibility › Reduce motion). The app provides it. */
val LocalReduceMotion = staticCompositionLocalOf { false }

/** How a Lumen animation runs: in full, as the reduced crossfade, or not at all (e-ink). */
enum class LumenMotionMode { Full, Reduced, Eink }

/** The mode of the current composition: e-ink wins over Reduce motion. */
@Composable
@ReadOnlyComposable
fun lumenMotionMode(): LumenMotionMode = lumenMotionMode(reduced = LocalReduceMotion.current, eink = LocalEink.current)

fun lumenMotionMode(reduced: Boolean, eink: Boolean): LumenMotionMode = when {
    eink -> LumenMotionMode.Eink
    reduced -> LumenMotionMode.Reduced
    else -> LumenMotionMode.Full
}

/** The animation of [token] in [mode], or null when the change shows at once (or the loop holds still). */
fun Motion.Token.inMode(mode: LumenMotionMode): Motion.Named? =
    forMode(reduced = mode == LumenMotionMode.Reduced, eink = mode == LumenMotionMode.Eink)

/** The spec of [token] in the current mode, or null when the change shows at once. */
@Composable
@ReadOnlyComposable
fun <T> lumenSpec(token: Motion.Token): FiniteAnimationSpec<T>? = token.inMode(lumenMotionMode())?.spec()

/** Pure parts of the Lumen motion, shared by the elements, the app's helpers and their tests. */
object LumenMotion {
    /** Only the first six items of a list arrive one after another; the rest arrive with the sixth. */
    const val STAGGER_ITEMS: Int = 6

    /** How long item [index] waits before it arrives: Motion.stagger apart, capped at the sixth. */
    fun staggerDelayMillis(index: Int, mode: LumenMotionMode): Int =
        if (mode != LumenMotionMode.Full) 0 else index.coerceIn(0, STAGGER_ITEMS - 1) * Motion.stagger

    /** The blur of blur-to-sharp needs RenderEffect (API 31); below it an entrance only fades. */
    fun blursIn(sdk: Int): Boolean = sdk >= 31

    /** How soft an entrance starts when it [blursIn]. */
    val revealBlur: Dp = 4.dp

    /** How far an entrance or a swapped text rises (12 dp in the kit). */
    val riseDistance: Dp = 12.dp

    /**
     * Which way a rolling number moves: 1 when the new value comes up from below (it grew, or the paging went
     * forward), -1 when it drops in from above, 0 when nothing changed.
     */
    fun rollSign(from: Int, to: Int): Int = (to - from).sign

    /**
     * The sign on the x axis for a horizontal roll or slide that follows the reading direction: forward goes toward
     * the start edge, so it is mirrored in right-to-left layouts.
     */
    fun readingSign(forward: Boolean, layoutDirection: LayoutDirection): Int {
        val ltr = if (forward) -1 else 1
        return if (layoutDirection == LayoutDirection.Ltr) ltr else -ltr
    }

    /** A strike-through draws from the reading start: the left in left-to-right, the right in right-to-left. */
    fun strikeOrigin(layoutDirection: LayoutDirection): TransformOrigin =
        if (layoutDirection == LayoutDirection.Ltr) TransformOrigin(0f, 0.5f) else TransformOrigin(1f, 0.5f)

    /** A done row fades to half once its strike is drawn. */
    const val DONE_ALPHA: Float = 0.5f

    /** The breathe loop (kit glow.mo-live): from 45 % light at 96 % size to full, forward and back. */
    const val BREATHE_LOW_ALPHA: Float = 0.45f
    const val BREATHE_LOW_SCALE: Float = 0.96f
}

/**
 * The breathe loop of the one live glow: it runs only while [live] and with motion in full; with Reduce motion it
 * holds still at full light, in e-ink the glow is gone already. [content] gets the light (0.45 to 1).
 */
@Composable
fun rememberLumenBreathe(live: Boolean): () -> Float {
    val runs = live && Motion.breathe.inMode(lumenMotionMode()) != null
    if (!runs) return { 1f }
    val loop = rememberInfiniteTransition(label = "lumenBreathe")
    val light = loop.animateFloat(LumenMotion.BREATHE_LOW_ALPHA, 1f, Motion.breathe.loopSpec(), label = "lumenBreatheLight")
    return { light.value }
}

/** Scales and fades with the breathe loop: for the glow's light, never for content. */
@Composable
fun Modifier.lumenBreathe(live: Boolean): Modifier {
    val light = rememberLumenBreathe(live)
    return graphicsLayer {
        val l = light()
        alpha = l
        val s = LumenMotion.BREATHE_LOW_SCALE + (1f - LumenMotion.BREATHE_LOW_SCALE) * (l - LumenMotion.BREATHE_LOW_ALPHA) / (1f - LumenMotion.BREATHE_LOW_ALPHA)
        scaleX = s
        scaleY = s
    }
}

/** A toast rising from the bottom edge (Motion.toast); the reduced crossfade, or at once in e-ink. */
@Composable
@ReadOnlyComposable
fun lumenToastRiseIn(): EnterTransition = when (lumenMotionMode()) {
    LumenMotionMode.Full -> slideInVertically(Motion.toast.spec()) { it } + fadeIn(Motion.toast.spec())
    LumenMotionMode.Reduced -> fadeIn(Motion.reducedFade.spec())
    LumenMotionMode.Eink -> EnterTransition.None
}

/** A toast leaving: it sinks and fades with the toast's exit easing. */
@Composable
@ReadOnlyComposable
fun lumenToastSinkOut(): ExitTransition = when (lumenMotionMode()) {
    LumenMotionMode.Full -> slideOutVertically(Motion.toast.exitSpec()) { it } + fadeOut(Motion.toast.exitSpec())
    LumenMotionMode.Reduced -> fadeOut(Motion.reducedFade.exitSpec())
    LumenMotionMode.Eink -> ExitTransition.None
}
