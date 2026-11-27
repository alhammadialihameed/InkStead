// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.interaction.MutableInteractionSource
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

/**
 * Segmented control (group 1, `design/elements/segmented-control.json`): two to four choices of one kind side by
 * side, exactly one chosen, applied at once (Pages, Outline, Bookmarks). Android ladder step: native, Material 3
 * SingleChoiceSegmentedButtonRow; the check beside the chosen label is the selection mark. Segments keep equal
 * widths; at the largest text a label wraps to two lines. TalkBack: "Selected, Pages, radio button, 1 of 3".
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
                shape = SegmentedButtonDefaults.itemShape(index = i, count = options.size),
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
