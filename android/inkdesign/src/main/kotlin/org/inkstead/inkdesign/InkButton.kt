// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.IconToggleButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/** The kinds of Button (`design/elements/button.json`, variants). */
enum class InkButtonStyle {
    /** The one main action of a screen or sheet (Import PDF, Save); at most one per view. */
    Primary,

    /** Other actions next to a primary one (Choose folder). */
    Secondary,

    /** Cancel, Done, the text buttons in sheet headers, actions in bars. */
    Quiet,

    /** Delete forever, Erase, Sign out; always after a Dialog that asks first. */
    Danger,

    /** A destructive action among quiet ones (Remove, Delete this recording): red text, no fill. */
    QuietDanger,
}

/**
 * Button (group 1, `design/elements/button.json`): a labeled action whose [text] is a verb. Android ladder step:
 * native, Material 3 Button (primary and danger), OutlinedButton (secondary) and TextButton (quiet), in the
 * element's colors with no alpha; FilledTonal is not used. 48 dp tall at least; the label never truncates.
 */
@Composable
fun InkButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    style: InkButtonStyle = InkButtonStyle.Primary,
    enabled: Boolean = true,
    /** An icon before the label (Back to page, Add page); it doesn't mirror unless the drawable does. */
    icon: androidx.compose.ui.graphics.painter.Painter? = null,
) {
    InkButton(onClick, modifier, style, enabled) {
        if (icon != null) {
            Icon(icon, contentDescription = null, modifier = Modifier.size(ButtonDefaults.IconSize))
            androidx.compose.foundation.layout.Spacer(Modifier.size(ButtonDefaults.IconSpacing))
        }
        Text(text, style = MaterialTheme.typography.labelLarge, textAlign = TextAlign.Center)
    }
}

/**
 * The same Button with its own [content] where the label is more than a verb: a choice with its menu arrow (Sort),
 * a step of a folder path that ellipsizes, a progress ring while signing in. Same styles, colors, height and focus
 * ring; a Text in [content] that sets its own color keeps it.
 */
@Composable
fun InkButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    style: InkButtonStyle = InkButtonStyle.Primary,
    enabled: Boolean = true,
    content: @Composable RowScope.() -> Unit,
) {
    val ink = LocalInkColors.current
    val interactions = remember { MutableInteractionSource() }
    val shaped = modifier
        .heightIn(min = 48.dp)
        .inkFocusRing(interactions, ButtonTokens.focus(ink), corner = 24.dp)
    val label: @Composable RowScope.() -> Unit = content
    when (style) {
        InkButtonStyle.Primary, InkButtonStyle.Danger -> Button(
            onClick = onClick,
            enabled = enabled,
            interactionSource = interactions,
            colors = ButtonDefaults.buttonColors(
                containerColor = if (style == InkButtonStyle.Danger) ButtonTokens.dangerFill(ink) else ButtonTokens.primaryFill(ink),
                contentColor = if (style == InkButtonStyle.Danger) ButtonTokens.dangerLabel(ink) else ButtonTokens.primaryLabel(ink),
                disabledContainerColor = ButtonTokens.disabledFill(ink),
                disabledContentColor = ButtonTokens.disabledLabel(ink),
            ),
            modifier = shaped,
            content = label,
        )
        InkButtonStyle.Secondary -> OutlinedButton(
            onClick = onClick,
            enabled = enabled,
            interactionSource = interactions,
            border = BorderStroke(1.dp, if (enabled) ButtonTokens.secondaryEdge(ink) else ButtonTokens.disabledEdge(ink)),
            colors = ButtonDefaults.outlinedButtonColors(
                containerColor = ButtonTokens.secondaryFill(ink),
                contentColor = ButtonTokens.secondaryLabel(ink),
                disabledContainerColor = ButtonTokens.disabledFill(ink),
                disabledContentColor = ButtonTokens.disabledLabel(ink),
            ),
            modifier = shaped,
            content = label,
        )
        InkButtonStyle.Quiet, InkButtonStyle.QuietDanger -> TextButton(
            onClick = onClick,
            enabled = enabled,
            interactionSource = interactions,
            colors = ButtonDefaults.textButtonColors(
                contentColor = if (style == InkButtonStyle.QuietDanger) ButtonTokens.quietDangerLabel(ink) else ButtonTokens.quietLabel(ink),
                disabledContentColor = ButtonTokens.disabledLabel(ink),
            ),
            modifier = shaped,
            content = label,
        )
    }
}

/**
 * The icon variant of Button: a known action without a label (More, Close). [label] is what TalkBack says
 * ("More, button"). Material 3 IconButton, 48 dp. Icons without a direction (More, Close) don't mirror.
 */
@Composable
fun InkIconButton(
    icon: InkIcon,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val ink = LocalInkColors.current
    val interactions = remember { MutableInteractionSource() }
    IconButton(
        onClick = onClick,
        enabled = enabled,
        interactionSource = interactions,
        colors = IconButtonDefaults.iconButtonColors(
            contentColor = ButtonTokens.icon(ink),
            disabledContentColor = ButtonTokens.disabledLabel(ink),
        ),
        modifier = modifier
            .size(48.dp)
            .inkFocusRing(interactions, ButtonTokens.focus(ink), corner = 24.dp)
            .semantics { contentDescription = label },
    ) {
        Icon(painterResource(icon.res), contentDescription = null)
    }
}

/**
 * The icon variant of Button with one of the app's own icons ([painter]), for icons design/icons doesn't have yet.
 * [label] is what TalkBack says; null when the caller's [modifier] already gives the description. [tint] keeps an
 * icon's own color where it carries a state (on, chosen, danger); otherwise the button's icon token.
 */
@Composable
fun InkIconButton(
    painter: Painter,
    label: String?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    tint: Color? = null,
    iconModifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val interactions = remember { MutableInteractionSource() }
    IconButton(
        onClick = onClick,
        enabled = enabled,
        interactionSource = interactions,
        colors = IconButtonDefaults.iconButtonColors(
            contentColor = ButtonTokens.icon(ink),
            disabledContentColor = ButtonTokens.disabledLabel(ink),
        ),
        modifier = modifier
            .inkFocusRing(interactions, ButtonTokens.focus(ink), corner = 24.dp)
            .then(if (label != null) Modifier.semantics { contentDescription = label } else Modifier),
    ) {
        if (tint != null) Icon(painter, contentDescription = null, tint = if (enabled) tint else ButtonTokens.disabledLabel(ink), modifier = iconModifier)
        else Icon(painter, contentDescription = null, modifier = iconModifier)
    }
}

/**
 * The icon variant of Button that stays on or off (Star a card): Material 3 IconToggleButton, 48 dp, read as a
 * toggle with [label] and, while on, [onText] ("Star, Starred, switch"). [tint] gives the icon its color in each
 * state; the button's icon token otherwise.
 */
@Composable
fun InkIconToggleButton(
    painter: Painter,
    label: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    onText: String? = null,
    tint: Color? = null,
) {
    val ink = LocalInkColors.current
    val interactions = remember { MutableInteractionSource() }
    IconToggleButton(
        checked = checked,
        onCheckedChange = onCheckedChange,
        enabled = enabled,
        interactionSource = interactions,
        modifier = modifier
            .inkFocusRing(interactions, ButtonTokens.focus(ink), corner = 24.dp)
            .semantics {
                contentDescription = label
                stateDescription = if (checked) onText.orEmpty() else ""
            },
    ) {
        Icon(painter, contentDescription = null, tint = if (!enabled) ButtonTokens.disabledLabel(ink) else tint ?: ButtonTokens.icon(ink))
    }
}

/**
 * A row of buttons, the primary action last, so it sits at the trailing end (the left in Arabic). When they don't
 * fit side by side (a narrow window, the largest text sizes), they stack, each the full width, the primary on top.
 */
@Composable
fun InkButtonRow(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Layout(content, modifier) { measurables, constraints ->
        val gap = 8.dp.roundToPx()
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val natural = measurables.map { it.maxIntrinsicWidth(constraints.maxHeight.coerceAtMost(Constraints.Infinity)) }
        val fits = constraints.maxWidth == Constraints.Infinity ||
            natural.sum() + gap * (measurables.size - 1).coerceAtLeast(0) <= constraints.maxWidth
        if (fits) {
            val placeables = measurables.map { it.measure(loose) }
            val height = placeables.maxOfOrNull { it.height } ?: 0
            val width = if (constraints.hasBoundedWidth) constraints.maxWidth else placeables.sumOf { it.width } + gap * (placeables.size - 1)
            layout(width, height) {
                // Trailing end: placeRelative mirrors in right to left.
                var x = width - placeables.sumOf { it.width } - gap * (placeables.size - 1).coerceAtLeast(0)
                for (p in placeables) {
                    p.placeRelative(x, (height - p.height) / 2)
                    x += p.width + gap
                }
            }
        } else {
            val full = loose.copy(minWidth = constraints.maxWidth, maxWidth = constraints.maxWidth)
            // The primary (last) on top.
            val placeables = measurables.reversed().map { it.measure(full) }
            val height = placeables.sumOf { it.height } + gap * (placeables.size - 1).coerceAtLeast(0)
            layout(constraints.maxWidth, height) {
                var y = 0
                for (p in placeables) {
                    p.placeRelative(0, y)
                    y += p.height + gap
                }
            }
        }
    }
}
