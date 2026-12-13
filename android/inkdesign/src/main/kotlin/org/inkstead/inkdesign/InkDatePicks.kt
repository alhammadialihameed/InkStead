// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.CollectionItemInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.collectionItemInfo
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * Date quick picks (group 1, `design/elements/date-quick-picks.json`): sets a task's date in one tap. The [picks]
 * (Today, Tomorrow, Next week, Pick a date…, No date) are Material 3 FilterChips read as radio buttons ("Selected,
 * Tomorrow, radio button, 2 of 5"); [chosen] is the selected one, or -1 when the Calendar chose a day. Picks wrap
 * onto more lines and never truncate. Put [InkPickRow]s (Remind me, Repeat, Priority) under them.
 */
@Composable
fun InkDatePicks(picks: List<String>, chosen: Int, onPick: (Int) -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val ink = LocalInkColors.current
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = modifier
            .fillMaxWidth()
            .selectableGroup()
            .semantics { collectionInfo = CollectionInfo(rowCount = 1, columnCount = picks.size) },
    ) {
        picks.forEachIndexed { i, pick ->
            val selected = i == chosen
            FilterChip(
                selected = selected,
                onClick = { onPick(i) },
                enabled = enabled,
                label = { Text(pick) },
                leadingIcon = if (selected) {
                    { Icon(painterResource(InkIcon.Check.res), contentDescription = null, modifier = Modifier.size(FilterChipDefaults.IconSize)) }
                } else {
                    null
                },
                colors = FilterChipDefaults.filterChipColors(
                    containerColor = DateQuickPicksTokens.chipFill(ink),
                    labelColor = DateQuickPicksTokens.chipLabel(ink),
                    selectedContainerColor = DateQuickPicksTokens.chosenFill(ink),
                    selectedLabelColor = DateQuickPicksTokens.chosenLabel(ink),
                    selectedLeadingIconColor = DateQuickPicksTokens.chosenLabel(ink),
                    disabledContainerColor = androidx.compose.ui.graphics.Color.Transparent,
                    disabledLabelColor = DateQuickPicksTokens.disabled(ink),
                    disabledSelectedContainerColor = androidx.compose.ui.graphics.Color.Transparent,
                ),
                border = if (selected && !needsSelectedEdge(ink, org.inkstead.app.design.LocalEink.current, LocalLumenSelection.current)) null else FilterChipDefaults.filterChipBorder(
                    enabled = enabled,
                    selected = selected,
                    borderColor = DateQuickPicksTokens.chipEdge(ink),
                    selectedBorderColor = DateQuickPicksTokens.chosenEdge(ink),
                    disabledBorderColor = DateQuickPicksTokens.disabled(ink),
                    disabledSelectedBorderColor = DateQuickPicksTokens.disabled(ink),
                    borderWidth = 1.dp,
                    selectedBorderWidth = 1.5.dp,
                ),
                modifier = Modifier
                    .heightIn(min = 48.dp)
                    .semantics {
                        role = Role.RadioButton
                        collectionItemInfo = CollectionItemInfo(0, 1, i, 1)
                    },
            )
        }
    }
}

/**
 * A row under the picks: [label] (Remind me), its [value] (9:00), a [divider] above it; a tap opens its choices.
 * The value goes under the label when it no longer fits beside it. TalkBack: "Remind me, 9:00".
 */
@Composable
fun InkPickRow(label: String, value: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, divider: Boolean = true) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth()) {
        if (divider) HorizontalDivider(color = DateQuickPicksTokens.divider(ink))
        SideOrUnder(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
                .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
                .semantics(mergeDescendants = true) {}
                .padding(horizontal = 16.dp, vertical = 12.dp),
        ) {
            Text(label, style = MaterialTheme.typography.bodyLarge, color = if (enabled) DateQuickPicksTokens.rowLabel(ink) else DateQuickPicksTokens.disabled(ink))
            Text(value, style = MaterialTheme.typography.bodyLarge, color = if (enabled) DateQuickPicksTokens.rowValue(ink) else DateQuickPicksTokens.disabled(ink))
        }
    }
}
