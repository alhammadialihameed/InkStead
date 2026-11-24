// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * Section header (group 2, `design/elements/section-header.json`): names a group of rows: [title] and its [count]
 * ("2 tasks"). With [expanded] and [onToggle] the group folds (the chevron, read as "Expanded" or "Collapsed", with
 * [expandedLabel] and [collapsedLabel] in the app's language); the count stays when folded. [overdue] colors the title
 * in danger. [actionLabel] adds one quiet action (Move to today). [small] is the Settings group title, small and muted.
 * Android ladder step: native, a ListItem-like row with heading semantics, 48 dp; put it in a LazyColumn stickyHeader.
 */
@Composable
fun InkSectionHeader(
    title: String,
    modifier: Modifier = Modifier,
    count: String? = null,
    expanded: Boolean? = null,
    onToggle: (() -> Unit)? = null,
    expandedLabel: String = "",
    collapsedLabel: String = "",
    overdue: Boolean = false,
    small: Boolean = false,
    actionLabel: String? = null,
    onAction: () -> Unit = {},
) {
    val ink = LocalInkColors.current
    val rtl = androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl
    SideOrUnder(modifier.fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = 16.dp)) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .heightIn(min = 48.dp)
                .let { if (onToggle != null) it.clickable(onClick = onToggle) else it }
                .semantics(mergeDescendants = true) {
                    heading()
                    if (expanded != null) stateDescription = if (expanded) expandedLabel else collapsedLabel
                },
        ) {
            if (expanded != null) {
                Icon(
                    painterResource(InkIcon.ChevronDown.res),
                    contentDescription = null,
                    tint = SectionHeaderTokens.chevron(ink),
                    // Folded, it points along the text: to the right, or to the left in Arabic.
                    modifier = Modifier.size(20.dp).rotate(if (expanded) 0f else if (rtl) 90f else -90f),
                )
            }
            Text(
                title,
                style = if (small) MaterialTheme.typography.labelLarge else MaterialTheme.typography.titleSmall,
                color = when {
                    small -> SectionHeaderTokens.small(ink)
                    overdue -> SectionHeaderTokens.overdue(ink)
                    else -> SectionHeaderTokens.title(ink)
                },
            )
            if (count != null) Text(count, style = MaterialTheme.typography.labelLarge, color = SectionHeaderTokens.count(ink))
        }
        if (actionLabel != null) {
            TextButton(onClick = onAction, colors = ButtonDefaults.textButtonColors(contentColor = SectionHeaderTokens.action(ink))) { Text(actionLabel) }
        } else {
            androidx.compose.foundation.layout.Spacer(Modifier)
        }
    }
}
