// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.platform.testTag
import androidx.compose.material3.HorizontalDivider
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.InputChip
import androidx.compose.material3.InputChipDefaults
import androidx.compose.material3.MenuDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.graphics.lerp
import org.inkstead.app.design.LocalEink
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * A filter that turns on and off at once (group 1, `design/elements/tag-chip.json`, "Selected filter"): Kind, a tag,
 * a deck, a speaker. Android ladder step: native, the Material 3 FilterChip; selected shows the check, the accent
 * edge (1.5 dp) and the accent container. Tags are written without #. TalkBack: "Selected, homework, filter".
 * [count] is shown after the label (how many passages a speaker has).
 */
@Composable
fun InkFilterChip(
    label: String,
    selected: Boolean,
    onSelectedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    count: String? = null,
    soft: Boolean = false,
    icon: Painter? = null,
) {
    val ink = LocalInkColors.current
    val needsEdge = needsSelectedEdge(ink, LocalEink.current, LocalLumenSelection.current)
    val gentle = soft && !needsEdge
    FilterChip(
        selected = selected,
        onClick = { onSelectedChange(!selected) },
        enabled = enabled,
        label = { Text(if (count != null) "$label $count" else label) },
        leadingIcon = if (selected) {
            { Icon(painterResource(InkIcon.Check.res), contentDescription = null, modifier = Modifier.size(FilterChipDefaults.IconSize)) }
        } else if (icon != null) {
            { Icon(icon, null, Modifier.size(FilterChipDefaults.IconSize)) }
        } else {
            null
        },
        colors = FilterChipDefaults.filterChipColors(
            containerColor = if (gentle) Color.Transparent else TagChipTokens.fill(ink),
            labelColor = TagChipTokens.label(ink),
            selectedContainerColor = if (gentle) LumenTones.secondary(ink) else TagChipTokens.selectedFill(ink),
            selectedLabelColor = if (gentle) LumenTones.onSecondary(ink) else TagChipTokens.selectedLabel(ink),
            selectedLeadingIconColor = if (gentle) LumenTones.onSecondary(ink) else TagChipTokens.check(ink),
            disabledContainerColor = TagChipTokens.disabledFill(ink),
            disabledLabelColor = TagChipTokens.disabledLabel(ink),
            disabledSelectedContainerColor = TagChipTokens.disabledFill(ink),
            disabledLeadingIconColor = TagChipTokens.disabledLabel(ink),
        ),
        border = if (selected && !needsEdge) null else FilterChipDefaults.filterChipBorder(
            enabled = enabled,
            selected = selected,
            borderColor = if (gentle) lerp(ink.surfaceGrouped, ink.outlineStrong, 0.38f) else TagChipTokens.edge(ink),
            selectedBorderColor = TagChipTokens.selectedEdge(ink),
            disabledBorderColor = TagChipTokens.disabledEdge(ink),
            disabledSelectedBorderColor = TagChipTokens.disabledEdge(ink),
            borderWidth = 1.dp,
            selectedBorderWidth = 1.5.dp,
        ),
        modifier = modifier,
    )
}

/**
 * A tag on a note (group 1, `design/elements/tag-chip.json`, "Tag" and "With clear"): a tap opens it ([onOpen]); the
 * user's [color], if any, is a dot, never a fill. With [onRemove] the chip gets its own × button, named [removeLabel]
 * ("Remove homework"). Android ladder step: native, the Material 3 InputChip.
 */
@Composable
fun InkTagChip(
    label: String,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
    color: Color? = null,
    onRemove: (() -> Unit)? = null,
    removeLabel: String? = null,
    enabled: Boolean = true,
) {
    val ink = LocalInkColors.current
    InputChip(
        selected = false,
        onClick = onOpen,
        enabled = enabled,
        label = { Text(label) },
        leadingIcon = color?.let { dot -> { Box(Modifier.size(8.dp).background(dot, CircleShape)) } },
        trailingIcon = if (onRemove != null) {
            {
                Icon(
                    painterResource(InkIcon.Close.res),
                    contentDescription = null,
                    modifier = Modifier
                        .size(InputChipDefaults.IconSize)
                        .semantics {
                            contentDescription = removeLabel ?: label
                            role = Role.Button
                        }
                        .let { m -> if (enabled) m.then(Modifier.clickableNoIndication(onRemove)) else m },
                )
            }
        } else {
            null
        },
        colors = InputChipDefaults.inputChipColors(
            containerColor = TagChipTokens.fill(ink),
            labelColor = TagChipTokens.label(ink),
            trailingIconColor = TagChipTokens.clear(ink),
            disabledContainerColor = TagChipTokens.disabledFill(ink),
            disabledLabelColor = TagChipTokens.disabledLabel(ink),
            disabledTrailingIconColor = TagChipTokens.disabledLabel(ink),
        ),
        border = InputChipDefaults.inputChipBorder(
            enabled = enabled,
            selected = false,
            borderColor = TagChipTokens.edge(ink),
            disabledBorderColor = TagChipTokens.disabledEdge(ink),
        ),
        modifier = modifier,
    )
}

/** One value in a filter's menu: its label, how many items have it, and whether it is ticked. */
class InkFilterValue(val label: String, val count: String?, val ticked: Boolean)

/**
 * Filter menu chip (group 1, `design/elements/filter-menu-chip.json`): a filter that opens a menu of [values]. With no
 * value set it shows the filter's [name] and a chevron; once set it names what it shows ([shown], "Folder: Biology")
 * with the check, and gets its own clear button ([clearLabel], "Clear filter"). Android ladder step: native, a
 * Material 3 FilterChip with the chevron and a DropdownMenu of tick boxes. A long value is cut in the middle at 24
 * characters and read in full. TalkBack: "Folder: Biology, selected, filter, drop-down list".
 */
@Composable
fun InkFilterMenuChip(
    name: String,
    values: List<InkFilterValue>,
    onToggle: (Int) -> Unit,
    onClear: () -> Unit,
    clearLabel: String,
    modifier: Modifier = Modifier,
    shown: String? = null,
    enabled: Boolean = true,
    soft: Boolean = false,
) {
    val ink = LocalInkColors.current
    val needsEdge = needsSelectedEdge(ink, LocalEink.current, LocalLumenSelection.current)
    val gentle = soft && !needsEdge
    var open by remember { mutableStateOf(false) }
    val set = shown != null
    val text = shown ?: name
    Box(modifier) {
        FilterChip(
            selected = set,
            onClick = { open = true },
            enabled = enabled,
            label = { Text(middleEllipsis(text, 24)) },
            leadingIcon = if (set) {
                { Icon(painterResource(InkIcon.Check.res), contentDescription = null, modifier = Modifier.size(FilterChipDefaults.IconSize)) }
            } else {
                null
            },
            trailingIcon = {
                if (set) {
                    Icon(
                        painterResource(InkIcon.Close.res),
                        contentDescription = null,
                        modifier = Modifier
                            .size(FilterChipDefaults.IconSize)
                            .semantics {
                                contentDescription = clearLabel
                                role = Role.Button
                            }
                            .let { m -> if (enabled) m.then(Modifier.clickableNoIndication(onClear)) else m },
                    )
                } else {
                    Icon(painterResource(InkIcon.ChevronDown.res), contentDescription = null, modifier = Modifier.size(FilterChipDefaults.IconSize))
                }
            },
            colors = FilterChipDefaults.filterChipColors(
                containerColor = if (gentle) Color.Transparent else ListMenuTokens.container(ink),
                labelColor = FilterMenuChipTokens.label(ink),
                iconColor = FilterMenuChipTokens.chevron(ink),
                selectedContainerColor = if (gentle) LumenTones.secondary(ink) else FilterMenuChipTokens.setFill(ink),
                selectedLabelColor = if (gentle) LumenTones.onSecondary(ink) else FilterMenuChipTokens.setLabel(ink),
                selectedLeadingIconColor = if (gentle) LumenTones.onSecondary(ink) else FilterMenuChipTokens.setLabel(ink),
                selectedTrailingIconColor = if (gentle) LumenTones.onSecondary(ink) else FilterMenuChipTokens.clear(ink),
                disabledContainerColor = androidx.compose.ui.graphics.Color.Transparent,
                disabledLabelColor = FilterMenuChipTokens.disabled(ink),
                disabledTrailingIconColor = FilterMenuChipTokens.disabled(ink),
            ),
            border = if (set && !needsEdge) null else FilterChipDefaults.filterChipBorder(
                enabled = enabled,
                selected = set,
                borderColor = if (gentle) lerp(ink.surfaceGrouped, ink.outlineStrong, 0.38f) else FilterMenuChipTokens.edge(ink),
                selectedBorderColor = FilterMenuChipTokens.setEdge(ink),
                disabledBorderColor = FilterMenuChipTokens.disabled(ink),
                disabledSelectedBorderColor = FilterMenuChipTokens.disabled(ink),
                borderWidth = 1.dp,
                selectedBorderWidth = 1.5.dp,
            ),
            modifier = Modifier.semantics {
                contentDescription = text
                role = Role.DropdownList
            },
        )
        DropdownMenu(
            expanded = open,
            onDismissRequest = { open = false },
            containerColor = ListMenuTokens.container(ink),
        ) {
            // Phase 5 (M3 sizes, 4.4): the chip's own clear is an 18 dp target, so the menu offers it as a full row.
            if (set) {
                DropdownMenuItem(
                    text = { Text(clearLabel) },
                    onClick = {
                        open = false
                        onClear()
                    },
                    leadingIcon = { Icon(painterResource(InkIcon.Close.res), contentDescription = null) },
                    colors = MenuDefaults.itemColors(textColor = FilterMenuChipTokens.label(ink)),
                    modifier = Modifier.testTag("filterClear"),
                )
                HorizontalDivider(color = FilterMenuChipTokens.edge(ink))
            }
            values.forEachIndexed { i, value ->
                DropdownMenuItem(
                    text = { Text(value.label) },
                    onClick = { onToggle(i) },
                    leadingIcon = {
                        InkCheckbox(checked = value.ticked, onCheckedChange = null)
                    },
                    trailingIcon = value.count?.let { c -> { Text(c, color = FilterMenuChipTokens.count(ink)) } },
                    colors = MenuDefaults.itemColors(textColor = FilterMenuChipTokens.label(ink)),
                )
            }
        }
    }
}

/** [text] cut in the middle to at most [max] characters ("Biology and Chem…istry 2"), so both ends stay readable. */
fun middleEllipsis(text: String, max: Int): String {
    if (text.length <= max) return text
    val keep = max - 1
    val head = (keep + 1) / 2
    return text.take(head) + "…" + text.takeLast(keep - head)
}

/** A click without a second ripple: the × sits inside a chip that has its own. */
private fun Modifier.clickableNoIndication(onClick: () -> Unit): Modifier =
    clickable(interactionSource = null, indication = null, onClick = onClick)
