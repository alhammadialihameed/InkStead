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
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.SyncMethod
import org.inkstead.app.library.SyncWays
import org.inkstead.app.library.Transport
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.material3.OutlinedButton
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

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
    val compact = org.inkstead.app.lumen.shell.LocalLumenShell.current
    // Alone on Same Wi-Fi the line already says no other device is here: "1 device" next to it
    // reads as a contradiction, so the count stays out.
    val detail = if (compact && status.isOn && !SyncText.aloneOnWifi(status)) {
        val devices = pluralStringResource(R.plurals.shell_devices, status.deviceCount, status.deviceCount)
        val activity = if (SyncText.line(status) == SyncText.Line.UpToDate) relativeTime(status.lastSyncedMs, now) else syncDetail(status, now)
        "$devices · $activity"
    } else syncDetail(status, now)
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
            Text(title, style = if (compact) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium, color = ink.onSurface, maxLines = if (compact) Int.MAX_VALUE else 1, overflow = TextOverflow.Ellipsis)
            // Flow 1: an import running, with the sheet open or closed: "Importing, 62%".
            val importing = org.inkstead.app.ui.RunningImport.progress
            // Flow 11: a long reindex (a big folder) shows here, with a thin bar, not in a pop-up.
            val indexing = repository.indexProgress
            if (importing != null) {
                val percent = importing.runningPercent
                Text(
                    if (percent != null) stringResource(R.string.lib_importing, percent) else stringResource(R.string.lib_importing_plain),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.testTag("libraryImporting"),
                )
                val bar = Modifier.fillMaxWidth().padding(top = 3.dp, end = Spacing.s2).height(3.dp)
                if (percent != null) {
                    LinearProgressIndicator(progress = { percent / 100f }, color = ink.accent, trackColor = ink.surfaceSunken, drawStopIndicator = {}, gapSize = 0.dp, modifier = bar)
                } else {
                    LinearProgressIndicator(color = ink.accent, trackColor = ink.surfaceSunken, gapSize = 0.dp, modifier = bar)
                }
            } else if (indexing != null) {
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
                Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = if (compact) Int.MAX_VALUE else 1, overflow = TextOverflow.Ellipsis)
            }
            if (!compact) transportsLine(status)?.let { line ->
                Text(line, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        // Inside the card, so the popover is placed against it.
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
}

/**
 * Flow 7, Status A1: the popover over the sidebar's sync card. It opens beside the card (on the
 * trailing side, its foot level with the card's), or above it where there is no room beside.
 * State with icon and line; Sync, Connection and Waiting to send (Storage only once the app
 * knows it); your devices with when each was last seen; Add device and Sync settings.
 */
@Composable
private fun SyncStatusDialog(
    repository: InkRepository,
    status: SyncStatus,
    now: Long,
    onDismiss: () -> Unit,
    onOpenSyncSettings: () -> Unit,
    onAddDevice: () -> Unit,
) {
    if (org.inkstead.app.design.LocalAppLocked.current) return
    val ink = LocalInkColors.current
    val density = LocalDensity.current
    var devices by remember { mutableStateOf<List<DeviceInfo>>(emptyList()) }
    LaunchedEffect(status) {
        devices = runCatching { repository.io { devices() } }.getOrDefault(emptyList())
    }
    val gap = with(density) { Spacing.s2.roundToPx() }
    Popup(
        popupPositionProvider = remember(gap) { BesideAnchor(gap) },
        onDismissRequest = onDismiss,
        properties = PopupProperties(focusable = true),
    ) {
        Surface(
            color = ink.surfaceRaised,
            shape = MaterialTheme.shapes.large,
            shadowElevation = 8.dp,
            border = androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
            modifier = Modifier.widthIn(min = 300.dp, max = 380.dp).testTag("syncStatusDialog"),
        ) {
            Column(Modifier.heightIn(max = 560.dp).verticalScroll(rememberScrollState()).padding(vertical = Spacing.s3)) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.padding(horizontal = Spacing.s4).semantics(mergeDescendants = true) {},
                ) {
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier.size(36.dp).background(
                            if (SyncText.line(status) == SyncText.Line.UpToDate) ink.successContainer else ink.surfaceSunken,
                            MaterialTheme.shapes.small,
                        ),
                    ) {
                        Icon(
                            painterResource(syncIcon(status)),
                            contentDescription = null,
                            tint = syncTint(status),
                            modifier = Modifier.size(20.dp).inkTurning(SyncText.line(status) == SyncText.Line.Syncing),
                        )
                    }
                    Column(Modifier.padding(start = Spacing.s3)) {
                        Text(syncTitle(status), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                        Text(syncDetail(status, now), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                }
                Spacer(Modifier.height(Spacing.s2))
                HorizontalDivider(color = ink.outline)
                Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2)) {
                    SyncWays.rows(status).forEach { row ->
                        when (row) {
                            SyncWays.Row.Sync -> DetailRow(stringResource(R.string.sync_detail_sync), wayName(status))
                            SyncWays.Row.Connection -> DetailRow(stringResource(R.string.sync_detail_connection), connectionLine(status, repository.lanEnabled))
                            SyncWays.Row.Waiting -> DetailRow(
                                stringResource(R.string.sync_detail_waiting),
                                if (status.pending == 0) stringResource(R.string.sync_waiting_nothing) else status.pending.toString(),
                            )
                            SyncWays.Row.Storage -> Unit
                        }
                    }
                }
                HorizontalDivider(color = ink.outline)
                Text(
                    stringResource(R.string.sync_detail_devices).uppercase(),
                    style = MaterialTheme.typography.labelSmall,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s3, bottom = Spacing.s1),
                )
                SyncWays.ordered(devices).forEach { DeviceListRow(it, now) }
                Row(
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                ) {
                    if (TransportText.canAddDevice(status)) InkButton(stringResource(R.string.sync_add_device_short), onAddDevice, style = InkButtonStyle.Secondary, icon = painterResource(R.drawable.ic_plus), modifier = Modifier.weight(1f).testTag("syncAddDevice"))
                    InkButton(stringResource(R.string.sync_settings_button), onOpenSyncSettings, style = InkButtonStyle.Secondary, icon = painterResource(R.drawable.ic_settings), modifier = Modifier.weight(1f).testTag("syncOpenSettings"))
                }
            }
        }
    }
}

/** Beside the anchor on the trailing side, foot to foot; above it when there is no room. */
private class BesideAnchor(private val gap: Int) : PopupPositionProvider {
    override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset {
        val ltr = layoutDirection == LayoutDirection.Ltr
        val besideX = if (ltr) anchorBounds.right + gap else anchorBounds.left - gap - popupContentSize.width
        val fits = besideX >= 0 && besideX + popupContentSize.width <= windowSize.width
        return if (fits) {
            val y = (anchorBounds.bottom - popupContentSize.height).coerceIn(0, (windowSize.height - popupContentSize.height).coerceAtLeast(0))
            IntOffset(besideX, y)
        } else {
            val x = (if (ltr) anchorBounds.left else anchorBounds.right - popupContentSize.width)
                .coerceIn(0, (windowSize.width - popupContentSize.width).coerceAtLeast(0))
            IntOffset(x, (anchorBounds.top - gap - popupContentSize.height).coerceAtLeast(0))
        }
    }
}

/** "Own server", "Own cloud · Google Drive", "Same Wi-Fi only". */
@Composable
internal fun wayName(status: SyncStatus): String = when (SyncWays.methodOf(status)) {
    SyncMethod.Server -> stringResource(R.string.sync_way_server)
    SyncMethod.Cloud -> stringResource(R.string.sync_way_cloud, TransportText.providerName(SyncWays.cloudOf(status) ?: CloudProvider.GoogleDrive))
    SyncMethod.Wifi -> stringResource(R.string.sync_option_wifi)
    SyncMethod.Inkstead -> stringResource(R.string.sync_option_inkstead)
    null -> syncStateName(status.state)
}

/** "sync.example.org", "Not reachable right now", "Direct, on this Wi-Fi", "Google Drive". */
@Composable
internal fun connectionLine(status: SyncStatus, lanOn: Boolean): String {
    val server = TransportText.serverOf(status)
    return when {
        server != null -> if (Transport.Server in TransportText.active(status)) "\u2066${hostOf(server)}\u2069" else stringResource(R.string.server_unreachable)
        SyncWays.cloudOf(status) != null -> transportsSummary(status)
        lanOn && status.lanPeers > 0 -> pluralStringResource(R.plurals.lan_peers_nearby, status.lanPeers, status.lanPeers)
        lanOn -> stringResource(R.string.sync_connection_direct)
        else -> stringResource(R.string.transports_none)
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
