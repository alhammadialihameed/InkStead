// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationDrawerItem
import androidx.compose.material3.NavigationDrawerItemDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * Sidebar (group 2, `design/elements/sidebar.json`): the library's navigation on tablets and a foldable's inner
 * screen, beside the rail: places (Recent, Pinned), folders, tags, saved searches, the sync card at its foot. Android
 * ladder step: own style, the list pane of a list-detail layout with Material's navigation items ([InkSidebarRow]) in
 * the element's colors. Put [InkSidebarHeading]s between groups. The edge line is at its trailing side.
 */
@Composable
fun InkSidebar(modifier: Modifier = Modifier, width: Dp = 300.dp, content: @Composable ColumnScope.() -> Unit) {
    val ink = LocalInkColors.current
    Row(modifier.fillMaxHeight()) {
        Surface(color = SidebarTokens.pane(ink), modifier = Modifier.width(width).fillMaxHeight()) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 8.dp), content = content)
        }
        VerticalDivider(color = SidebarTokens.edge(ink))
    }
}

/** A group's name in the sidebar (Folders, Tags), read as a heading. */
@Composable
fun InkSidebarHeading(text: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Text(
        text,
        style = MaterialTheme.typography.labelLarge,
        color = SidebarTokens.subtitle(ink),
        modifier = modifier.padding(start = 16.dp, top = 16.dp, bottom = 4.dp).semantics { heading() },
    )
}

/**
 * A place in the sidebar: its [label], [icon] and [badge] (the number of notes); the chosen one has the selected fill
 * and edge. TalkBack: "Physics, 24 notes, selected".
 */
@Composable
fun InkSidebarRow(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: Painter? = null,
    badge: String? = null,
) {
    val ink = LocalInkColors.current
    NavigationDrawerItem(
        label = { Text(label, maxLines = 2) },
        selected = selected,
        onClick = onClick,
        icon = icon?.let { i -> { Icon(i, contentDescription = null) } },
        badge = badge?.let { b -> { Text(b) } },
        colors = NavigationDrawerItemDefaults.colors(
            selectedContainerColor = SidebarTokens.selected(ink),
            unselectedContainerColor = androidx.compose.ui.graphics.Color.Transparent,
            selectedIconColor = SidebarTokens.selectedLabel(ink),
            selectedTextColor = SidebarTokens.selectedLabel(ink),
            selectedBadgeColor = SidebarTokens.selectedLabel(ink),
            unselectedIconColor = SidebarTokens.rowIcon(ink),
            unselectedTextColor = SidebarTokens.row(ink),
            unselectedBadgeColor = SidebarTokens.subtitle(ink),
        ),
        modifier = modifier
            .heightIn(min = 48.dp)
            // The edge is the selection mark (the fill alone isn't).
            .let { if (selected) it.border(BorderStroke(1.5.dp, SidebarTokens.selectedEdge(ink)), MaterialTheme.shapes.large) else it },
        shape = MaterialTheme.shapes.large,
    )
}
