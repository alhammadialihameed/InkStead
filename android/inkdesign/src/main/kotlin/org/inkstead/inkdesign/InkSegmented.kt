// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.AbsoluteRoundedCornerShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.material3.Surface
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.PrimaryTabRow
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRowDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.CollectionItemInfo
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.collectionItemInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

internal fun segmentShape(index: Int, count: Int, rtl: Boolean): AbsoluteRoundedCornerShape {
    val position = if (rtl) count - 1 - index else index
    val left = if (position == 0) 50 else 0
    val right = if (position == count - 1) 50 else 0
    return AbsoluteRoundedCornerShape(left, right, right, left)
}

/** From this font scale on, text is at the accessibility sizes (Android's 150 % and up; the app's own large-text line). */
const val ACCESSIBILITY_FONT_SCALE = 1.5f

/**
 * Segmented control (group 1, `design/elements/segmented-control.json`): two to four choices of one kind side by
 * side, exactly one chosen, applied at once (Pages, Outline, Bookmarks). Android ladder step: native, Material 3
 * SingleChoiceSegmentedButtonRow; the check beside the chosen label is the selection mark. Segments keep equal
 * widths. At the accessibility sizes (#741, `large_text`) two segments still fit, a label wrapping to two lines; three
 * or more become a menu: the chosen label with a chevron, the choices ticked in a list menu. Icon segments stay.
 * TalkBack: "Selected, Pages, radio button, 1 of 3".
 *
 * [icons], when given, show an icon per segment (Grid or List) and [options] are then only read out.
 */
@Composable
fun InkSegmented(
    options: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    icons: List<InkIcon>? = null,
    /** A test tag for each segment, where screens and their tests name them. */
    tags: List<String>? = null,
) {
    require(options.size in 2..4) { "a segmented control has two to four choices; use a menu for more" }
    if (segmentedAsMenu(options.size, icons != null, LocalDensity.current.fontScale)) {
        SegmentedMenu(options, selected, onSelect, modifier, enabled, tags)
        return
    }
    val ink = LocalInkColors.current
    val colors = SegmentedButtonDefaults.colors(
        activeContainerColor = SegmentedControlTokens.fillSelected(ink),
        activeContentColor = SegmentedControlTokens.labelOnFill(ink),
        activeBorderColor = SegmentedControlTokens.edge(ink),
        inactiveContainerColor = androidx.compose.ui.graphics.Color.Transparent,
        inactiveContentColor = SegmentedControlTokens.label(ink),
        inactiveBorderColor = SegmentedControlTokens.edge(ink),
        disabledActiveContainerColor = SegmentedControlTokens.track(ink),
        disabledActiveContentColor = SegmentedControlTokens.labelDisabled(ink),
        disabledActiveBorderColor = SegmentedControlTokens.edgeDisabled(ink),
        disabledInactiveContainerColor = androidx.compose.ui.graphics.Color.Transparent,
        disabledInactiveContentColor = SegmentedControlTokens.labelDisabled(ink),
        disabledInactiveBorderColor = SegmentedControlTokens.edgeDisabled(ink),
    )
    // A dialog's drawing layer can have a different direction from its Compose row.
    // Resolve the outer corners once in the direction that places the segments.
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    SingleChoiceSegmentedButtonRow(
        modifier = modifier
            .fillMaxWidth()
            .semantics { collectionInfo = CollectionInfo(rowCount = 1, columnCount = options.size) },
    ) {
        options.forEachIndexed { i, option ->
            val interactions = remember { MutableInteractionSource() }
            SegmentedButton(
                selected = i == selected,
                onClick = { onSelect(i) },
                enabled = enabled,
                shape = segmentShape(i, options.size, rtl),
                colors = colors,
                interactionSource = interactions,
                icon = { SegmentedButtonDefaults.Icon(active = i == selected) },
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = 48.dp)
                    .inkFocusRing(interactions, SegmentedControlTokens.focus(ink), corner = 20.dp)
                    .semantics {
                        collectionItemInfo = CollectionItemInfo(rowIndex = 0, rowSpan = 1, columnIndex = i, columnSpan = 1)
                        if (icons != null) contentDescription = option
                    }
                    .then(if (tags != null) Modifier.testTag(tags[i]) else Modifier),
            ) {
                if (icons != null) {
                    Icon(painterResource(icons[i].res), contentDescription = null)
                } else {
                    Text(option, style = MaterialTheme.typography.labelLarge, maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
                }
            }
        }
    }
}

/** Whether the control shows as a menu (#741): three or more text segments at the accessibility sizes. */
fun segmentedAsMenu(count: Int, icons: Boolean, fontScale: Float): Boolean =
    !icons && count >= 3 && fontScale >= ACCESSIBILITY_FONT_SCALE

/** The segmented control as a menu at the accessibility sizes: the chosen label and a chevron; the choices ticked. */
@Composable
private fun SegmentedMenu(
    options: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier,
    enabled: Boolean,
    tags: List<String>?,
) {
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    val interactions = remember { MutableInteractionSource() }
    Box(modifier.fillMaxWidth()) {
        Surface(
            onClick = { open = true },
            enabled = enabled,
            shape = RoundedCornerShape(20.dp),
            color = SegmentedControlTokens.fillSelected(ink),
            contentColor = if (enabled) SegmentedControlTokens.labelOnFill(ink) else SegmentedControlTokens.labelDisabled(ink),
            border = BorderStroke(1.dp, if (enabled) SegmentedControlTokens.edge(ink) else SegmentedControlTokens.edgeDisabled(ink)),
            interactionSource = interactions,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
                .inkFocusRing(interactions, SegmentedControlTokens.focus(ink), corner = 20.dp)
                .semantics { role = Role.DropdownList }
                .testTag("segmentedMenu"),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp)) {
                Text(options[selected], style = MaterialTheme.typography.labelLarge, modifier = Modifier.weight(1f))
                Icon(painterResource(InkIcon.ChevronDown.res), contentDescription = null, modifier = Modifier.size(20.dp))
            }
        }
        InkListMenu(
            expanded = open,
            onDismiss = { open = false },
            items = options.mapIndexed { i, option ->
                InkMenuItem.Tick(option, i == selected, tags?.getOrNull(i)) { open = false; onSelect(i) }
            },
        )
    }
}

/**
 * Tabs (group 1, `design/elements/tabs.json`): switches between whole views of one screen (Decks and Statistics).
 * Android ladder step: native, Material 3 PrimaryTabRow, the accent bar under the chosen tab as the selection mark,
 * the hairline under the row. Tabs keep equal widths; a label wraps to two lines before it is cut. TalkBack:
 * "Selected, Decks, tab, 1 of 2". [disabled] holds the indexes of tabs that can't be chosen now.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkTabs(
    tabs: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    disabled: Set<Int> = emptySet(),
    /** A test tag for each tab, where screens and their tests name them. */
    tags: List<String>? = null,
) {
    val ink = LocalInkColors.current
    PrimaryTabRow(
        selectedTabIndex = selected,
        containerColor = androidx.compose.ui.graphics.Color.Transparent,
        contentColor = TabsTokens.labelActive(ink),
        indicator = {
            TabRowDefaults.PrimaryIndicator(
                modifier = Modifier.tabIndicatorOffset(selected, matchContentSize = true),
                color = TabsTokens.indicator(ink),
            )
        },
        divider = { HorizontalDivider(color = TabsTokens.divider(ink)) },
        modifier = modifier.semantics { collectionInfo = CollectionInfo(rowCount = 1, columnCount = tabs.size) },
    ) {
        tabs.forEachIndexed { i, tab ->
            val interactions = remember { MutableInteractionSource() }
            val enabled = i !in disabled
            Tab(
                selected = i == selected,
                onClick = { onSelect(i) },
                enabled = enabled,
                selectedContentColor = TabsTokens.labelActive(ink),
                unselectedContentColor = if (enabled) TabsTokens.label(ink) else TabsTokens.labelDisabled(ink),
                interactionSource = interactions,
                text = { Text(tab, maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center) },
                modifier = Modifier
                    .heightIn(min = 48.dp)
                    .inkFocusRing(interactions, TabsTokens.focus(ink), corner = 8.dp)
                    .semantics { collectionItemInfo = CollectionItemInfo(rowIndex = 0, rowSpan = 1, columnIndex = i, columnSpan = 1) }
                    .then(tags?.getOrNull(i)?.let { Modifier.testTag(it) } ?: Modifier),
            )
        }
    }
}
