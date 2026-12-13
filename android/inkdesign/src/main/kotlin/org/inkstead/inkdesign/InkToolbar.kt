// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.IconToggleButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.PlainTooltip
import androidx.compose.material3.Text
import androidx.compose.material3.TooltipAnchorPosition
import androidx.compose.material3.TooltipBox
import androidx.compose.material3.TooltipDefaults
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.TopAppBarScrollBehavior
import androidx.compose.material3.rememberTooltipState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors

/**
 * Toolbar (group 2, `design/elements/toolbar.json`): the bar at the top of a screen, where you are ([title], with the
 * [context] line above it, such as the notebook's folder) and what you can do here ([actions]: [InkToolbarButton] and
 * [InkToolbarToggle]). [onBack] adds Back ("Navigate up", [backLabel]), which mirrors in Arabic. Android ladder step:
 * native, the Material 3 TopAppBar (small, 64 dp) in the element's colors, with the edge under it. The title truncates
 * before any button goes; buttons show their name in a tooltip on a long press.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkToolbar(
    title: String,
    modifier: Modifier = Modifier,
    context: String? = null,
    onBack: (() -> Unit)? = null,
    backLabel: String = "",
    scrollBehavior: TopAppBarScrollBehavior? = null,
    actions: @Composable RowScope.() -> Unit = {},
) {
    val ink = LocalInkColors.current
    Column(modifier) {
        TopAppBar(
            title = {
                Column {
                    if (context != null) {
                        Text(context, style = MaterialTheme.typography.labelMedium, color = ToolbarTokens.context(ink), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Text(title, style = MaterialTheme.typography.titleMedium, color = ToolbarTokens.title(ink), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            },
            navigationIcon = {
                if (onBack != null) InkToolbarButton(painterResource(InkIcon.Back.res), backLabel, onBack)
            },
            actions = actions,
            scrollBehavior = scrollBehavior,
            colors = TopAppBarDefaults.topAppBarColors(
                containerColor = ToolbarTokens.bar(ink),
                scrolledContainerColor = ToolbarTokens.bar(ink),
                navigationIconContentColor = ToolbarTokens.icon(ink),
                actionIconContentColor = ToolbarTokens.icon(ink),
                titleContentColor = ToolbarTokens.title(ink),
            ),
        )
        HorizontalDivider(color = ToolbarTokens.divider(ink))
    }
}

/**
 * A button in a [InkToolbar]: an [icon] read by its [label] ("Undo, button"), the label shown in a tooltip on a long
 * press. [danger] colors it as a destructive action (Delete in selection mode).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkToolbarButton(
    icon: Painter,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    danger: Boolean = false,
    width: Dp = 48.dp,
) {
    val ink = LocalInkColors.current
    TooltipBox(
        positionProvider = TooltipDefaults.rememberTooltipPositionProvider(TooltipAnchorPosition.Below),
        tooltip = { PlainTooltip { Text(label) } },
        state = rememberTooltipState(),
        // The tooltip's anchor answers a long press, so it carries the button's name too (every pressable has one).
        modifier = Modifier.semantics { contentDescription = label },
    ) {
        IconButton(
            onClick = onClick,
            enabled = enabled,
            colors = IconButtonDefaults.iconButtonColors(
                contentColor = if (danger) ToolbarTokens.danger(ink) else ToolbarTokens.icon(ink),
                disabledContentColor = ToolbarTokens.iconDisabled(ink),
            ),
            modifier = modifier.size(width = width, height = 48.dp).semantics { contentDescription = label },
        ) { Icon(icon, contentDescription = null) }
    }
}

/**
 * A toggle in a [InkToolbar], such as Draw with finger: on, it sits on the accent container; high-contrast text and
 * e-ink keep the 1.5 dp accent edge. TalkBack: "Draw with finger, off, toggle".
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkToolbarToggle(
    icon: Painter,
    label: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    width: Dp = 48.dp,
) {
    val ink = LocalInkColors.current
    val needsEdge = needsSelectedEdge(ink, LocalEink.current, LocalLumenSelection.current)
    TooltipBox(
        positionProvider = TooltipDefaults.rememberTooltipPositionProvider(TooltipAnchorPosition.Below),
        tooltip = { PlainTooltip { Text(label) } },
        state = rememberTooltipState(),
        // The tooltip's anchor answers a long press, so it carries the button's name too (every pressable has one).
        modifier = Modifier.semantics { contentDescription = label },
    ) {
        IconToggleButton(
            checked = checked,
            onCheckedChange = onCheckedChange,
            enabled = enabled,
            colors = IconButtonDefaults.iconToggleButtonColors(
                contentColor = ToolbarTokens.icon(ink),
                checkedContainerColor = ToolbarTokens.onFill(ink),
                checkedContentColor = ToolbarTokens.onIcon(ink),
                disabledContentColor = ToolbarTokens.iconDisabled(ink),
            ),
            shape = CircleShape,
            modifier = modifier
                .size(width = width, height = 48.dp)
                .let { if (checked && needsEdge) it.then(Modifier.border1(ToolbarTokens.onEdge(ink))) else it }
                .semantics { contentDescription = label },
        ) { Icon(icon, contentDescription = null) }
    }
}

private fun Modifier.border1(color: androidx.compose.ui.graphics.Color): Modifier =
    border(BorderStroke(1.5.dp, color), CircleShape)
