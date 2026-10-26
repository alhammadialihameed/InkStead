// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationDrawerItem
import androidx.compose.material3.NavigationDrawerItemDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

/**
 * The app sidebar from design/app-frame.md: search field, Recent, Pinned, All notes, folders,
 * Tags, Voice notes, Study, Tasks, Trash, then sync status and the settings gear at the bottom.
 */
@Composable
fun ColumnScope.Sidebar(
    selected: SidebarDestination,
    onSelect: (SidebarDestination) -> Unit,
    onOpenSettings: () -> Unit,
) {
    Column(
        modifier = Modifier
            .weight(1f)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = Spacing.s3, vertical = Spacing.s3),
    ) {
        SearchField(
            selected = selected == SidebarDestination.Search,
            onClick = { onSelect(SidebarDestination.Search) },
        )
        Spacer(Modifier.size(Spacing.s2))
        SidebarItem(SidebarDestination.Recent, selected, onSelect)
        SidebarItem(SidebarDestination.Pinned, selected, onSelect)
        SidebarItem(SidebarDestination.AllNotes, selected, onSelect)

        SectionHeader(stringResource(R.string.folders))
        Text(
            text = stringResource(R.string.no_folders),
            style = MaterialTheme.typography.bodyMedium,
            color = LocalInkColors.current.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        )
        Spacer(Modifier.size(Spacing.s2))

        SidebarItem(SidebarDestination.Tags, selected, onSelect)
        SidebarItem(SidebarDestination.VoiceNotes, selected, onSelect)
        SidebarItem(SidebarDestination.Study, selected, onSelect)
        SidebarItem(SidebarDestination.Tasks, selected, onSelect)
        SidebarItem(SidebarDestination.Trash, selected, onSelect)
    }
    HorizontalDivider(color = LocalInkColors.current.outline)
    SidebarFooter(onOpenSettings)
}

@Composable
private fun SearchField(selected: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        color = if (selected) ink.accentContainer else ink.surfaceSunken,
        contentColor = if (selected) ink.onAccentContainer else ink.onSurfaceMuted,
        shape = MaterialTheme.shapes.medium,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .clickable(role = Role.Button, onClick = onClick),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(horizontal = Spacing.s3, vertical = Spacing.s2),
        ) {
            Icon(painterResource(R.drawable.ic_search), contentDescription = null, modifier = Modifier.size(20.dp))
            Text(stringResource(R.string.search), style = MaterialTheme.typography.bodyLarge)
        }
    }
}

@Composable
private fun SidebarItem(
    destination: SidebarDestination,
    selected: SidebarDestination,
    onSelect: (SidebarDestination) -> Unit,
) {
    val ink = LocalInkColors.current
    NavigationDrawerItem(
        label = { Text(stringResource(destination.label), style = MaterialTheme.typography.bodyLarge) },
        icon = { Icon(painterResource(destination.icon), contentDescription = null) },
        selected = destination == selected,
        onClick = { onSelect(destination) },
        shape = MaterialTheme.shapes.medium,
        colors = NavigationDrawerItemDefaults.colors(
            selectedContainerColor = ink.accentContainer,
            selectedTextColor = ink.onAccentContainer,
            selectedIconColor = ink.onAccentContainer,
            unselectedContainerColor = ink.surface,
            unselectedTextColor = ink.onSurface,
            unselectedIconColor = ink.onSurface,
        ),
        modifier = Modifier.heightIn(min = Size.hitTarget),
    )
}

@Composable
private fun SectionHeader(text: String) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s4, bottom = Spacing.s1),
    )
}

@Composable
private fun SidebarFooter(onOpenSettings: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = Spacing.s4, end = Spacing.s2, top = Spacing.s1, bottom = Spacing.s1),
    ) {
        Icon(
            painterResource(R.drawable.ic_synced),
            contentDescription = null,
            tint = ink.onSurfaceMuted,
            modifier = Modifier.size(20.dp),
        )
        Text(
            text = stringResource(R.string.sync_status_up_to_date),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier
                .weight(1f)
                .padding(start = Spacing.s2),
        )
        IconButton(onClick = onOpenSettings) {
            Icon(
                painterResource(R.drawable.ic_settings),
                contentDescription = stringResource(R.string.settings),
                tint = ink.onSurface,
            )
        }
    }
}
