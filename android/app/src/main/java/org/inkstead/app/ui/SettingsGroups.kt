// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

/** The fourteen groups of Settings (UI-03, flow 8), in the order of the design. */
enum class SettingsGroup(@StringRes val title: Int, @DrawableRes val icon: Int) {
    General(R.string.settings_general, R.drawable.ic_sliders),
    Appearance(R.string.settings_appearance, R.drawable.ic_palette),
    Pen(R.string.settings_group_pen, R.drawable.ic_kb_pen),
    Toolbar(R.string.display_toolbar, R.drawable.ic_menu),
    Gestures(R.string.settings_group_gestures, R.drawable.ic_kb_keyboard),
    Markdown(R.string.settings_group_markdown, R.drawable.ic_text),
    Documents(R.string.settings_group_documents, R.drawable.ic_pdf),
    Audio(R.string.settings_group_audio, R.drawable.ic_mic),
    Study(R.string.settings_group_study, R.drawable.ic_study),
    Sync(R.string.settings_sync_and_devices, R.drawable.ic_syncing),
    Backup(R.string.settings_group_backup, R.drawable.ic_cloud),
    Privacy(R.string.settings_privacy, R.drawable.ic_lock),
    Accessibility(R.string.settings_group_accessibility, R.drawable.ic_text_size),
    About(R.string.settings_group_about, R.drawable.ic_info),
}

/** Where a setting lives: in the synced settings, so it follows you, or on this device only (UI-03). */
enum class SettingScope { FollowsYou, ThisDevice }

/** "Follows you" in the accent color, or "This tablet only" in muted text, under a setting's name. */
@Composable
fun ScopeLabel(scope: SettingScope, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val phone = LocalConfiguration.current.smallestScreenWidthDp < 600
    val color = if (scope == SettingScope.FollowsYou) ink.accent else ink.onSurfaceMuted
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp), modifier = modifier) {
        Icon(
            painterResource(if (scope == SettingScope.FollowsYou) R.drawable.ic_synced else R.drawable.ic_device),
            contentDescription = null,
            tint = color,
            modifier = Modifier.size(12.dp),
        )
        Text(
            stringResource(
                when {
                    scope == SettingScope.FollowsYou -> R.string.scope_follows_you
                    phone -> R.string.scope_this_phone
                    else -> R.string.scope_this_tablet
                },
            ),
            style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Medium),
            color = color,
        )
    }
}

/** A section's header: its name, and where its settings live when they all live in one place. */
@Composable
fun SettingsSectionHeader(title: String, scope: SettingScope? = null, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val lumen = LocalAppSettings.current?.lumen?.settings == true
    Row(
        verticalAlignment = Alignment.Bottom,
        modifier = modifier.fillMaxWidth().padding(start = Spacing.s1, end = Spacing.s1, top = Spacing.s6, bottom = Spacing.s2),
    ) {
        Text(
            title,
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
            color = if (lumen) ink.accent else ink.onSurfaceMuted,
            modifier = Modifier.weight(1f),
        )
        if (scope != null) ScopeLabel(scope)
    }
}

/** A setting's name with, under it, an optional line that explains it and where the setting lives. */
@Composable
fun SettingTitle(title: String, modifier: Modifier = Modifier, detail: String? = null, scope: SettingScope? = null, enabled: Boolean = true) {
    val ink = LocalInkColors.current
    Column(modifier) {
        // Off reads in the muted color (no opacity, flow 8).
        Text(title, style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Medium), color = if (enabled) ink.onSurface else ink.onSurfaceMuted)
        if (detail != null) {
            Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.padding(top = 2.dp))
        }
        if (scope != null) ScopeLabel(scope, Modifier.padding(top = 2.dp))
    }
}

/**
 * The leading column of Settings: its title, the search field, and the groups, or the search
 * results while there is a query (flow 8). [selected] is null on a phone, where a group opens on
 * top of the list.
 */
@Composable
fun SettingsGroupList(
    selected: SettingsGroup?,
    query: String,
    onQuery: (String) -> Unit,
    onSelect: (SettingsGroup) -> Unit,
    onPick: (SettingsTarget) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    Column(modifier) {
        SettingsSearchField(query, onQuery)
        if (query.isNotBlank()) {
            SettingsSearchResults(query, onPick)
        } else {
            if (selected == null) {
                // The phone's list (flow 8): four groups on raised cards, each row with a round accent tile and no chevron.
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4), modifier = Modifier.padding(top = Spacing.s3)) {
                    PHONE_BLOCKS.forEach { block ->
                        androidx.compose.material3.Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
                            Column {
                                block.forEachIndexed { i, group ->
                                    if (i > 0) androidx.compose.material3.HorizontalDivider(color = ink.outline, modifier = Modifier.padding(start = 64.dp))
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clickable(role = Role.Button) { onSelect(group) }
                                            .heightIn(min = 56.dp)
                                            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                                            .testTag("settingsGroup-${group.name}"),
                                    ) {
                                        Box(contentAlignment = Alignment.Center, modifier = Modifier.size(32.dp).background(ink.accent, androidx.compose.foundation.shape.CircleShape)) {
                                            Icon(painterResource(group.icon), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(18.dp))
                                        }
                                        Text(
                                            stringResource(group.title),
                                            style = MaterialTheme.typography.bodyLarge,
                                            color = ink.onSurface,
                                            maxLines = 2,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f),
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
                return@Column
            }
            Column(verticalArrangement = Arrangement.spacedBy(1.dp), modifier = Modifier.padding(top = Spacing.s3)) {
                SettingsGroup.entries.forEach { group ->
                    val on = selected == group
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                        modifier = Modifier
                            .fillMaxWidth()
                            .then(if (on) Modifier.shadow(1.dp, RoundedCornerShape(Radius.m)) else Modifier)
                            .background(if (on) ink.surfaceRaised else androidx.compose.ui.graphics.Color.Transparent, RoundedCornerShape(Radius.m))
                            .clickable(role = Role.Tab) { onSelect(group) }
                            .semantics { this.selected = on }
                            .heightIn(min = Size.hitTarget)
                            .padding(horizontal = 10.dp, vertical = Spacing.s1)
                            .testTag("settingsGroup-${group.name}"),
                    ) {
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier
                                .size(28.dp)
                                .background(if (on) ink.accentContainer else androidx.compose.ui.graphics.Color.Transparent, RoundedCornerShape(8.dp)),
                        ) {
                            Icon(painterResource(group.icon), contentDescription = null, tint = if (on) ink.accent else ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
                        }
                        Text(
                            stringResource(group.title),
                            style = MaterialTheme.typography.bodyLarge.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal),
                            color = if (on) ink.accent else ink.onSurface,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        if (selected == null) {
                            Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
                        }
                    }
                }
            }
        }
    }
}

/** The phone's four blocks of groups, as the design groups them. */
private val PHONE_BLOCKS = listOf(
    listOf(SettingsGroup.General, SettingsGroup.Appearance, SettingsGroup.Pen, SettingsGroup.Toolbar, SettingsGroup.Gestures),
    listOf(SettingsGroup.Markdown, SettingsGroup.Documents, SettingsGroup.Audio, SettingsGroup.Study),
    listOf(SettingsGroup.Sync, SettingsGroup.Backup, SettingsGroup.Privacy),
    listOf(SettingsGroup.Accessibility, SettingsGroup.About),
)

/** A row that points somewhere else: another group, a screen, or the system's settings. */
@Composable
fun SettingsLinkRow(title: String, onClick: () -> Unit, tag: String, detail: String? = null, scope: SettingScope? = null, value: String? = null) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag(tag),
    ) {
        SettingTitle(title, Modifier.weight(1f), detail, scope)
        if (value != null) Text(value, style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted, modifier = Modifier.padding(start = Spacing.s2))
        Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
    }
}
