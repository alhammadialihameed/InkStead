// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.CollectionItemInfo
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.collectionItemInfo
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * List row (group 4, `design/elements/list-row.json`): one item in a list: an [icon], the [title], one line of [meta]
 * and what sits at the end ([trailing]: a count, a dot, a state, an action). [selected] shows the selected fill and
 * edge (the edge is the mark). Android ladder step: native, the Material 3 ListItem in the element's colors, 48 dp at
 * least, read as one ("Selected, Organic chemistry, notebook, yesterday, 24 pages").
 */
@Composable
fun InkListRow(
    title: String,
    modifier: Modifier = Modifier,
    meta: String? = null,
    icon: Painter? = null,
    selected: Boolean = false,
    enabled: Boolean = true,
    onClick: (() -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(12.dp)
    ListItem(
        headlineContent = { Text(title, maxLines = 2) },
        supportingContent = meta?.let { { Text(it, maxLines = 2) } },
        leadingContent = icon?.let { { Icon(it, contentDescription = null) } },
        trailingContent = trailing,
        colors = ListItemDefaults.colors(
            containerColor = if (selected) ListRowTokens.selectedFill(ink) else Color.Transparent,
            headlineColor = when {
                !enabled -> ListRowTokens.disabled(ink)
                selected -> ListRowTokens.selectedText(ink)
                else -> ListRowTokens.title(ink)
            },
            supportingColor = if (enabled) ListRowTokens.meta(ink) else ListRowTokens.disabled(ink),
            leadingIconColor = if (enabled) ListRowTokens.icon(ink) else ListRowTokens.disabled(ink),
            trailingIconColor = ListRowTokens.meta(ink),
        ),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .let { if (selected) it.border(1.5.dp, ListRowTokens.selectedEdge(ink), shape) else it }
            .let {
                if (onClick != null) {
                    it.selectable(selected = selected, enabled = enabled, interactionSource = null, indication = ripple(), onClick = onClick)
                } else {
                    it
                }
            }
            .semantics(mergeDescendants = true) {},
    )
}

/**
 * Settings rows (group 4, `design/elements/settings-rows.json`): a group of settings under a [header] that says where
 * they live ([where]: Follows you, This device only), in a rounded container with 2 dp gaps between its rows. Android
 * ladder step: native, Material 3 Expressive ListItem rows. Put [InkSettingsValueRow], [InkSwitchRow] and
 * [InkSettingsChoices] in it.
 */
@Composable
fun InkSettingsGroup(header: String, modifier: Modifier = Modifier, where: String? = null, content: @Composable ColumnScope.() -> Unit) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 16.dp)) {
            Text(header, style = MaterialTheme.typography.labelLarge, color = SettingsRowsTokens.header(ink), modifier = Modifier.semantics { heading() })
            if (where != null) Text(where, style = MaterialTheme.typography.labelMedium, color = SettingsRowsTokens.where(ink))
        }
        Surface(shape = RoundedCornerShape(20.dp), color = SettingsRowsTokens.group(ink)) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp), content = content)
        }
    }
}

/** A setting with its [value] and a chevron that opens its choices ("Lock after, Immediately"). */
@Composable
fun InkSettingsValueRow(title: String, value: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val ink = LocalInkColors.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    SideOrUnder(
        modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .padding(horizontal = 16.dp, vertical = 12.dp),
    ) {
        Text(title, style = MaterialTheme.typography.bodyLarge, color = if (enabled) SettingsRowsTokens.title(ink) else SettingsRowsTokens.disabled(ink))
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(value, style = MaterialTheme.typography.bodyLarge, color = if (enabled) SettingsRowsTokens.value(ink) else SettingsRowsTokens.disabled(ink))
            Icon(painterResource(InkIcon.ChevronDown.res), contentDescription = null, tint = SettingsRowsTokens.chevron(ink), modifier = Modifier.size(18.dp).rotate(if (rtl) 90f else -90f))
        }
    }
}

/**
 * The radio mark of a choice row, in the settings rows' tokens. The row around it is the selectable part
 * (`Modifier.selectable(role = Role.RadioButton)`), so [onClick] stays null there; it is set only where the mark is
 * tapped on its own.
 */
@Composable
fun InkRadio(selected: Boolean, onClick: (() -> Unit)?, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val ink = LocalInkColors.current
    RadioButton(
        selected = selected,
        onClick = onClick,
        enabled = enabled,
        colors = RadioButtonDefaults.colors(
            // The chosen row's filled radio is the check (accent); an empty one the radio (outline-strong).
            selectedColor = SettingsRowsTokens.check(ink),
            unselectedColor = SettingsRowsTokens.radio(ink),
            disabledSelectedColor = SettingsRowsTokens.disabled(ink),
            disabledUnselectedColor = SettingsRowsTokens.disabled(ink),
        ),
        modifier = modifier,
    )
}

/** A choice list: one radio row per option, read as "Selected, Immediately, radio button, 1 of 3". */
@Composable
fun InkSettingsChoices(options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier.selectableGroup().semantics { collectionInfo = CollectionInfo(options.size, 1) }) {
        options.forEachIndexed { i, option ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .selectable(selected = i == selected, role = Role.RadioButton, onClick = { onSelect(i) })
                    .semantics { collectionItemInfo = CollectionItemInfo(i, 1, 0, 1) }
                    .padding(horizontal = 16.dp),
            ) {
                Text(option, style = MaterialTheme.typography.bodyLarge, color = SettingsRowsTokens.title(ink), modifier = Modifier.weight(1f))
                InkRadio(selected = i == selected, onClick = null)
            }
            if (i < options.size - 1) HorizontalDivider(color = SettingsRowsTokens.divider(ink), modifier = Modifier.padding(start = 16.dp))
        }
    }
}

/**
 * Trash row (group 4, `design/elements/trash-row.json`): one deleted item: its [name], where it came from and who
 * deleted it ([meta]), the [days] left (in danger when [soon]), Restore and Delete permanently (quiet danger). Android
 * ladder step: native, a ListItem with TextButtons; both actions are also TalkBack's custom actions.
 */
@Composable
fun InkTrashRow(
    name: String,
    meta: String,
    days: String,
    restoreLabel: String,
    onRestore: () -> Unit,
    deleteLabel: String,
    onDelete: () -> Unit,
    modifier: Modifier = Modifier,
    soon: Boolean = false,
    icon: Painter? = null,
) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth().background(TrashRowTokens.fill(ink))) {
        ListItem(
            headlineContent = { Text(name) },
            supportingContent = {
                Column {
                    Text(meta)
                    Text(days, color = if (soon) TrashRowTokens.daysSoon(ink) else TrashRowTokens.days(ink))
                }
            },
            leadingContent = icon?.let { { Icon(it, contentDescription = null) } },
            colors = ListItemDefaults.colors(
                containerColor = Color.Transparent,
                headlineColor = TrashRowTokens.name(ink),
                supportingColor = TrashRowTokens.meta(ink),
                leadingIconColor = TrashRowTokens.icon(ink),
            ),
            modifier = Modifier.semantics(mergeDescendants = true) {
                customActions = listOf(
                    CustomAccessibilityAction(restoreLabel) { onRestore(); true },
                    CustomAccessibilityAction(deleteLabel) { onDelete(); true },
                )
            },
        )
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End), modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp)) {
            TextButton(onClick = onRestore, colors = ButtonDefaults.textButtonColors(contentColor = TrashRowTokens.restore(ink))) { Text(restoreLabel) }
            TextButton(onClick = onDelete, colors = ButtonDefaults.textButtonColors(contentColor = TrashRowTokens.delete(ink))) { Text(deleteLabel) }
        }
        HorizontalDivider(color = TrashRowTokens.divider(ink))
    }
}

/** A kind of note at the top of the New sheet: its [icon], [title] and one [line] on what it is. */
class InkCaptureKind(val title: String, val line: String, val icon: Painter, val onClick: () -> Unit, val enabled: Boolean = true)

/**
 * Quick capture (group 4, `design/elements/quick-capture.json`): Notebook, Note and Whiteboard as large tiles in a row,
 * each a button ("Notebook, pages to write on, button"). Android ladder step: none, so our own OutlinedCards.
 */
@Composable
fun InkQuickCapture(kinds: List<InkCaptureKind>, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        kinds.forEach { kind ->
            Surface(
                onClick = kind.onClick,
                enabled = kind.enabled,
                shape = RoundedCornerShape(16.dp),
                color = QuickCaptureTokens.tile(ink),
                border = BorderStroke(1.dp, if (kind.enabled) QuickCaptureTokens.edge(ink) else QuickCaptureTokens.disabled(ink)),
                modifier = Modifier.weight(1f).heightIn(min = 96.dp),
            ) {
                Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Icon(kind.icon, contentDescription = null, tint = if (kind.enabled) QuickCaptureTokens.icon(ink) else QuickCaptureTokens.disabled(ink))
                    Text(kind.title, style = MaterialTheme.typography.titleSmall, color = if (kind.enabled) QuickCaptureTokens.title(ink) else QuickCaptureTokens.disabled(ink))
                    Text(kind.line, style = MaterialTheme.typography.bodySmall, color = if (kind.enabled) QuickCaptureTokens.line(ink) else QuickCaptureTokens.disabled(ink))
                }
            }
        }
    }
}
