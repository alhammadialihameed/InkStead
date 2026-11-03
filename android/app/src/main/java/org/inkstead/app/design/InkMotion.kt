// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.design

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import org.inkstead.app.design.InkTokens.Motion

/*
 * Hand-written glue around the named animations in the generated Tokens.kt (design/motion.md).
 * Every animation in the app goes through here or through a Motion.<name>.spec(), so the iPad,
 * Android and HarmonyOS apps move with the same durations, curves and springs.
 *
 * Reduced motion: Android's "Remove animations" sets the animator duration scale to 0, and
 * e-ink mode turns animations off; both reach every composition through EinkMotion
 * (display/EinkMode.kt), so every change then happens at once. Nothing here has to check them.
 */

/** The edge a bar, toast or panel belongs to; Start and End follow the layout direction. */
enum class InkEdge { Top, Bottom, Start, End }

/** Slides in from [edge] and fades in, with the named animation's spec. */
@Composable
@ReadOnlyComposable
fun inkSlideIn(edge: InkEdge, named: Motion.Named = Motion.bar): EnterTransition {
    val fade = fadeIn(named.spec())
    val spec = named.spec<IntOffset>()
    val left = fromLeft(edge)
    return fade + when (edge) {
        InkEdge.Top -> slideInVertically(spec) { -it }
        InkEdge.Bottom -> slideInVertically(spec) { it }
        else -> slideInHorizontally(spec) { if (left) -it else it }
    }
}

/** Slides out to [edge] and fades out, with the named animation's exit easing. */
@Composable
@ReadOnlyComposable
fun inkSlideOut(edge: InkEdge, named: Motion.Named = Motion.bar): ExitTransition {
    val fade = fadeOut(named.exitSpec())
    val spec = named.exitSpec<IntOffset>()
    val left = fromLeft(edge)
    return fade + when (edge) {
        InkEdge.Top -> slideOutVertically(spec) { -it }
        InkEdge.Bottom -> slideOutVertically(spec) { it }
        else -> slideOutHorizontally(spec) { if (left) -it else it }
    }
}

@Composable
@ReadOnlyComposable
private fun fromLeft(edge: InkEdge): Boolean =
    (edge == InkEdge.Start) == (LocalLayoutDirection.current == LayoutDirection.Ltr)

/** Popovers and menus: fade in and grow from Motion.scaleEnter at [origin], their anchor. */
fun inkPopIn(origin: TransformOrigin = TransformOrigin.Center): EnterTransition =
    fadeIn(Motion.popover.spec()) + scaleIn(Motion.popover.spec(), initialScale = Motion.scaleEnter, transformOrigin = origin)

/** Popovers and menus leaving: fade out and shrink back toward [origin]. */
fun inkPopOut(origin: TransformOrigin = TransformOrigin.Center): ExitTransition =
    fadeOut(Motion.popover.exitSpec()) + scaleOut(Motion.popover.exitSpec(), targetScale = Motion.scaleEnter, transformOrigin = origin)

/**
 * Content that pops in when it first appears, such as the lasso menu once a selection is made;
 * it leaves at once with its state.
 */
@Composable
fun PopsIn(origin: TransformOrigin = TransformOrigin.Center, content: @Composable () -> Unit) {
    val shown = remember { MutableTransitionState(false) }.apply { targetState = true }
    AnimatedVisibility(shown, enter = inkPopIn(origin), exit = ExitTransition.None) { content() }
}

/** A part of a list or card opening in place: it fades in while the space for it grows. */
fun inkRevealIn(): EnterTransition = fadeIn(Motion.disclosure.spec()) + expandVertically(Motion.disclosure.spec())

fun inkRevealOut(): ExitTransition = fadeOut(Motion.disclosure.exitSpec()) + shrinkVertically(Motion.disclosure.exitSpec())

/** A change in place, by default the crossfade. */
fun inkFadeIn(named: Motion.Named = Motion.crossfade): EnterTransition = fadeIn(named.spec())

fun inkFadeOut(named: Motion.Named = Motion.crossfade): ExitTransition = fadeOut(named.exitSpec())
