// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import androidx.compose.animation.Crossfade
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkTurning
import org.inkstead.app.library.SyncText
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.TransportText

/**
 * The sync status card at the bottom of the sidebar (SYN-12). With sync off it is the old
 * "On this device / Saved as files" card. Tapping it shows the details and the devices.
 */
@Composable
fun SyncStatusCard(repository: InkRepository, onOpenSyncSettings: () -> Unit, onAddDevice: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val status = repository.syncStatus
    val now = rememberNow()
    var open by remember { mutableStateOf(false) }
    val title = syncTitle(status)
    val detail = syncDetail(status, now)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .clickable(role = Role.Button) { if (status.isOn) open = true else onOpenSyncSettings() }
            .semantics(mergeDescendants = true) {}
            .padding(horizontal = Spacing.s2, vertical = Spacing.s1)
            .testTag("syncStatus"),
    ) {
        // The icon crossfades between states, and the arrows turn while data is moving
        // (design/motion.md, Sync status).
        val moving = SyncText.line(status) == SyncText.Line.Syncing
        Crossfade(syncIcon(status) to syncTint(status), animationSpec = Motion.syncStatus.spec(), label = "syncIcon") { (icon, tint) ->
            Icon(painterResource(icon), contentDescription = null, tint = tint, modifier = Modifier.inkTurning(moving && icon == R.drawable.ic_syncing).size(20.dp))
        }
        Column(Modifier.weight(1f).padding(start = Spacing.s2)) {
            Text(title, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
            // Flow 11: a long reindex (a big folder) shows here, with a thin bar, not in a pop-up.
            val indexing = repository.indexProgress
            if (indexing != null) {
                Text(
                    stringResource(R.string.lib_indexing, indexing.percent),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.testTag("libraryIndexing"),
                )
                LinearProgressIndicator(
                    progress = { indexing.percent / 100f },
                    color = ink.accent,
                    trackColor = ink.surfaceSunken,
                    drawStopIndicator = {},
                    gapSize = 0.dp,
                    modifier = Modifier.fillMaxWidth().padding(top = 3.dp, end = Spacing.s2).height(3.dp),
                )
            } else {
                Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            transportsLine(status)?.let { line ->
                Text(line, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
    if (open) {
        SyncStatusDialog(
            repository = repository,
            status = status,
            now = now,
            onDismiss = { open = false },
            onOpenSyncSettings = {
                open = false
                onOpenSyncSettings()
            },
            onAddDevice = {
                open = false
                onAddDevice()
            },
        )
    }
}

@Composable
private fun SyncStatusDialog(
    repository: InkRepository,
    status: SyncStatus,
    now: Long,
    onDismiss: () -> Unit,
    onOpenSyncSettings: () -> Unit,
    onAddDevice: () -> Unit,
) {
    val ink = LocalInkColors.current
    var devices by remember { mutableStateOf<List<DeviceInfo>>(emptyList()) }
    LaunchedEffect(status) {
        devices = runCatching { repository.io { devices() } }.getOrDefault(emptyList())
    }
    InkDialog(onDismissRequest = onDismiss) {
        Surface(
            color = ink.surfaceRaised,
            shape = MaterialTheme.shapes.large,
            modifier = Modifier.widthIn(max = 420.dp).testTag("syncStatusDialog"),
        ) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(vertical = Spacing.s4)) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = Spacing.s4)) {
                    Icon(
                        painterResource(syncIcon(status)),
                        contentDescription = null,
                        tint = syncTint(status),
                        modifier = Modifier.inkTurning(SyncText.line(status) == SyncText.Line.Syncing),
                    )
                    Column(Modifier.padding(start = Spacing.s3)) {
                        Text(syncTitle(status), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                        Text(syncDetail(status, now), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                }
                Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3)) {
                    DetailRow(stringResource(R.string.sync_detail_sync), syncStateName(status.state))
                    DetailRow(
                        stringResource(R.string.sync_detail_server),
                        TransportText.serverOf(status)?.let(::hostOf) ?: stringResource(R.string.server_none),
                        ltr = TransportText.serverOf(status) != null,
                    )
                    DetailRow(stringResource(R.string.sync_detail_transports), transportsSummary(status))
                    DetailRow(
                        stringResource(R.string.sync_detail_waiting),
                        if (status.pending == 0) stringResource(R.string.sync_waiting_nothing) else status.pending.toString(),
                    )
                    DetailRow(stringResource(R.string.sync_detail_last), relativeTime(status.lastSyncedMs, now))
                }
                HorizontalDivider(color = ink.outline)
                Text(
                    stringResource(R.string.sync_detail_devices),
                    style = MaterialTheme.typography.labelMedium,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s3, bottom = Spacing.s1),
                )
                devices.forEach { DeviceRow(it, now) }
                Row(
                    horizontalArrangement = Arrangement.End,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s2, vertical = Spacing.s2),
                ) {
                    TextButton(onClick = onOpenSyncSettings) { Text(stringResource(R.string.sync_settings_button)) }
                    TextButton(onClick = onAddDevice, modifier = Modifier.testTag("syncAddDevice")) {
                        Text(stringResource(R.string.sync_add_device))
                    }
                }
            }
        }
    }
}

@Composable
internal fun DetailRow(label: String, value: String, ltr: Boolean = false) {
    val ink = LocalInkColors.current
    Row(Modifier.fillMaxWidth().padding(vertical = Spacing.s1)) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f))
        // Server addresses and codes read left to right in every language.
        Text(if (ltr) "\u2066$value\u2069" else value, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
    }
}

/** One device: name, platform, and when it was last seen ("This device" for this one). */
@Composable
internal fun DeviceRow(device: DeviceInfo, now: Long, trailing: @Composable (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s1)
            .testTag("device-${device.id}"),
    ) {
        Icon(painterResource(R.drawable.ic_device), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
        Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
            Text(device.name, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
            val seen = if (device.thisDevice) {
                stringResource(R.string.sync_this_device)
            } else {
                stringResource(R.string.sync_last_seen, relativeTime(device.lastSeenMs, now))
            }
            Text("${platformName(device.platform)} · $seen", style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        trailing?.invoke()
    }
}
