// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors

/**
 * Lumen surfaces (review/side-by-side/kit-changes.md, roles canvas and card): list places sit on the grouped canvas
 * (surface-grouped, the grey of Apple's grouped background) with white cards on it (surface-raised) that carry a soft
 * shadow in the light themes. Dark cards have no shadow and stand out by their fill; e-ink cards have an edge instead.
 * Reading and writing places keep the page; these are for the places around them.
 */
object LumenSurfaces {
    /** The kit's card radius (20 dp); between the Radius tokens l and xl. */
    val cardRadius: Dp = 20.dp

    /** The soft shadow of a card in the light themes. */
    val cardShadow: Dp = 2.dp

    /** The shadow's own color: a light grey haze, never a dark edge. */
    val shadowColor: Color = Color.Black.copy(alpha = 0.08f)

    /** No shadow in e-ink, nor on a dark surface (dark and high-contrast dark). */
    fun cardShadow(colors: InkTokens.Colors, eink: Boolean): Dp =
        if (eink || colors.surface.luminance() < 0.5f) 0.dp else cardShadow
}

/** The grouped canvas of a Lumen list place: fills the [modifier]'s bounds with surface-grouped. */
@Composable
fun LumenCanvas(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    Box(modifier.background(LocalInkColors.current.surfaceGrouped), content = content)
}

/** The fill, shape and shadow of a Lumen card, for a card that lays out its own content. */
@Composable
@ReadOnlyComposable
fun Modifier.lumenCard(radius: Dp = LumenSurfaces.cardRadius): Modifier {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(radius)
    val eink = LocalEink.current
    val shadow = LumenSurfaces.cardShadow(ink, eink)
    val lifted = if (shadow > 0.dp) {
        shadow(shadow, shape, clip = false, ambientColor = LumenSurfaces.shadowColor, spotColor = LumenSurfaces.shadowColor)
    } else {
        this
    }
    val card = lifted.clip(shape).background(ink.surfaceRaised, shape)
    // E-ink canvas and card are both white: the card shows by its edge.
    return if (eink) card.border(1.dp, ink.outlineStrong, shape) else card
}

/** A white card on the grouped canvas, its content in a column. Not clickable: put a row or button inside. */
@Composable
fun LumenCard(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.lumenCard(), content = content)
}

/**
 * Lets a horizontally scrolling row inside a padded list extend across [margin] on both edges
 * so chips scroll cleanly under the screen edge instead of clipping inside the page margin.
 */
fun Modifier.bleedHorizontal(margin: Dp): Modifier =
    if (margin <= 0.dp) this else layout { measurable, constraints ->
        val extra = margin.roundToPx()
        val wide = constraints.copy(
            minWidth = (constraints.minWidth + extra * 2).coerceAtLeast(0),
            maxWidth = if (constraints.maxWidth == Constraints.Infinity) Constraints.Infinity else constraints.maxWidth + extra * 2,
        )
        val placeable = measurable.measure(wide)
        layout(constraints.maxWidth, placeable.height) {
            placeable.placeRelative(-extra, 0)
        }
    }
