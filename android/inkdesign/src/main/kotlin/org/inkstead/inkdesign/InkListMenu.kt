// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MenuDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/** One row of a list menu. */
sealed class InkMenuItem {
    /** An action: its [label], an optional [icon], and [danger] for one that deletes (it goes last, after a separator). */
    class Action(val label: String, val onClick: () -> Unit, val icon: Painter? = null, val danger: Boolean = false, val enabled: Boolean = true) : InkMenuItem()

    /** A choice with a tick (sort by): [ticked] shows the tick; read as "Name, checked". */
    class Tick(val label: String, val ticked: Boolean, val tag: String? = null, val onClick: () -> Unit) : InkMenuItem()

    /** A filter with a tick box and a [count]. */
    class Box(val label: String, val checked: Boolean, val onClick: () -> Unit, val count: String? = null) : InkMenuItem()

    /** A line between groups of rows. */
    object Separator : InkMenuItem()

    /** A small muted title over a group. */
    class Title(val text: String) : InkMenuItem()
}

/**
 * List menu (group 2, `design/elements/list-menu.json`): a short list of actions or choices that opens from a button or
 * a long press and closes after one pick: the overflow (More), an item's menu, sort with ticks, filters with tick
 * boxes and counts. Android ladder step: native, the Material 3 DropdownMenu with the 1 dp edge. Destructive items go
 * last, after a [InkMenuItem.Separator], in danger. Labels wrap to two lines before they are cut. Back closes it.
 */
@Composable
fun InkListMenu(
    expanded: Boolean,
    onDismiss: () -> Unit,
    items: List<InkMenuItem>,
    modifier: Modifier = Modifier,
    offset: DpOffset = DpOffset(0.dp, 0.dp),
) {
    val ink = LocalInkColors.current
    DropdownMenu(
        expanded = mayOpenWindow(expanded),
        onDismissRequest = onDismiss,
        offset = offset,
        containerColor = ListMenuTokens.container(ink),
        border = BorderStroke(1.dp, ListMenuTokens.edge(ink)),
        shape = RoundedCornerShape(12.dp),
        modifier = modifier,
    ) {
        val colors = MenuDefaults.itemColors(
            textColor = ListMenuTokens.label(ink),
            leadingIconColor = ListMenuTokens.icon(ink),
            trailingIconColor = ListMenuTokens.count(ink),
            disabledTextColor = ListMenuTokens.disabled(ink),
            disabledLeadingIconColor = ListMenuTokens.disabled(ink),
            disabledTrailingIconColor = ListMenuTokens.disabled(ink),
        )
        val label: @Composable (String) -> Unit = { Text(it, maxLines = 2, overflow = TextOverflow.Ellipsis) }
        for (item in items) {
            when (item) {
                is InkMenuItem.Action -> DropdownMenuItem(
                    text = { label(item.label) },
                    onClick = item.onClick,
                    enabled = item.enabled,
                    leadingIcon = item.icon?.let { icon -> { Icon(icon, contentDescription = null) } },
                    colors = if (item.danger) {
                        MenuDefaults.itemColors(textColor = ListMenuTokens.danger(ink), leadingIconColor = ListMenuTokens.danger(ink), disabledTextColor = ListMenuTokens.disabled(ink))
                    } else {
                        colors
                    },
                )
                is InkMenuItem.Tick -> DropdownMenuItem(
                    text = { label(item.label) },
                    onClick = item.onClick,
                    leadingIcon = {
                        if (item.ticked) {
                            Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = ListMenuTokens.tick(ink))
                        } else {
                            Spacer(Modifier.size(24.dp))
                        }
                    },
                    colors = colors,
                    modifier = Modifier
                        .semantics {
                            role = Role.Checkbox
                            selected = item.ticked
                        }
                        .then(if (item.tag != null) Modifier.testTag(item.tag) else Modifier),
                )
                is InkMenuItem.Box -> DropdownMenuItem(
                    text = { label(item.label) },
                    onClick = item.onClick,
                    leadingIcon = { InkCheckbox(checked = item.checked, onCheckedChange = null) },
                    trailingIcon = item.count?.let { c -> { Text(c) } },
                    colors = colors,
                )
                InkMenuItem.Separator -> HorizontalDivider(color = ListMenuTokens.separator(ink))
                is InkMenuItem.Title -> Text(
                    item.text,
                    style = MaterialTheme.typography.labelMedium,
                    color = ListMenuTokens.title(ink),
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                )
            }
        }
    }
}
