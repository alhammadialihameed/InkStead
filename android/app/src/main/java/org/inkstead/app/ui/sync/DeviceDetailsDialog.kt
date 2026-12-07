// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.DeviceDetails
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.library.Transport
import org.inkstead.app.library.TransportText
import org.inkstead.app.sync.DeviceAuth
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton

/**
 * Settings › Sync and devices › Device details (Flow 7, SYN-07):
 * shows the device's grouped cryptographic fingerprint with a copy action, platform,
 * join date, last seen, transports, waiting items, status, and revoke action.
 */
@Composable
fun DeviceDetailsDialog(
    repository: InkRepository,
    device: DeviceInfo,
    now: Long,
    onDismiss: () -> Unit,
    onRevoke: ((DeviceInfo) -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    var loaded by remember(device.id) { mutableStateOf<DeviceDetails?>(null) }
    var copied by remember(device.id) { mutableStateOf(false) }

    LaunchedEffect(device.id) {
        loaded = runCatching { repository.io { deviceDetails(device.id) } }.getOrNull()
    }

    val status = repository.syncStatus
    val fallbackFingerprint = remember(device.id, device.fingerprint) {
        device.fingerprint.ifBlank { runCatching { repository.deviceFingerprint(device.id) }.getOrDefault("") }
    }
    val current = loaded ?: DeviceDetails(
        id = device.id,
        name = device.name,
        platform = device.platform,
        lastSeenMs = device.lastSeenMs,
        thisDevice = device.thisDevice,
        fingerprint = fallbackFingerprint,
        joinedMs = device.joinedMs,
        transports = status.transports,
        pending = if (device.thisDevice) status.pending else 0,
        online = device.thisDevice || (now - device.lastSeenMs < 10 * 60 * 1000L),
    )

    val statusText = when {
        current.thisDevice -> stringResource(R.string.sync_this_device)
        current.online -> stringResource(R.string.sync_state_online)
        else -> stringResource(R.string.sync_state_offline)
    }
    val joinedText = remember(current.joinedMs) {
        if (current.joinedMs <= 0L) {
            null
        } else {
            Instant.ofEpochMilli(current.joinedMs)
                .atZone(ZoneId.systemDefault())
                .format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM))
        }
    } ?: stringResource(R.string.sync_device_unknown)
    val lastSeenText = if (current.thisDevice) {
        stringResource(R.string.sync_device_now)
    } else {
        relativeTime(current.lastSeenMs, now)
    }
    val transportsText = formatTransports(current.transports)

    InkDialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = ink.surfaceRaised,
            shape = MaterialTheme.shapes.large,
            modifier = Modifier
                .padding(Spacing.s4)
                .widthIn(max = 520.dp)
                .fillMaxWidth()
                .testTag("deviceDetailsDialog"),
        ) {
            Column {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .padding(start = Spacing.s4, end = Spacing.s2, top = Spacing.s2, bottom = Spacing.s1),
                    contentAlignment = Alignment.CenterStart,
                ) {
                    Text(
                        stringResource(R.string.sync_device_details_title),
                        style = MaterialTheme.typography.titleLarge,
                        color = ink.onSurface,
                        modifier = Modifier.semantics { heading() },
                    )
                    InkIconButton(
                        painterResource(R.drawable.ic_close),
                        stringResource(R.string.close),
                        onDismiss,
                        modifier = Modifier.align(Alignment.CenterEnd).testTag("deviceDetailsClose"),
                        tint = ink.onSurface,
                    )
                }
                HorizontalDivider(color = ink.outline)
                Column(
                    verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(Spacing.s4),
                ) {
                    // Header
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                        modifier = Modifier.fillMaxWidth().semantics(mergeDescendants = true) {},
                    ) {
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier
                                .size(44.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(if (current.thisDevice) ink.accentContainer else ink.surfaceSunken),
                        ) {
                            Icon(
                                painterResource(R.drawable.ic_device),
                                contentDescription = null,
                                tint = if (current.thisDevice) ink.onAccentContainer else ink.onSurfaceMuted,
                                modifier = Modifier.size(22.dp),
                            )
                        }
                        Column(Modifier.weight(1f)) {
                            Text(
                                current.name,
                                style = MaterialTheme.typography.titleMedium,
                                color = ink.onSurface,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.testTag("deviceDetailsName"),
                            )
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
                            ) {
                                Box(
                                    Modifier
                                        .size(7.dp)
                                        .clip(CircleShape)
                                        .background(if (current.online || current.thisDevice) ink.success else ink.outlineStrong),
                                )
                                Text(
                                    statusText,
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ink.onSurfaceMuted,
                                    modifier = Modifier.testTag("deviceDetailsStatus"),
                                )
                            }
                        }
                    }

                    // Fingerprint
                    Text(
                        stringResource(R.string.sync_device_fingerprint_title),
                        style = MaterialTheme.typography.titleSmall,
                        color = ink.onSurface,
                    )
                    Surface(
                        color = ink.surfaceSunken,
                        shape = MaterialTheme.shapes.medium,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(
                            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                            modifier = Modifier.padding(Spacing.s3),
                        ) {
                            if (current.fingerprint.isBlank()) {
                                Text(
                                    stringResource(R.string.sync_device_fingerprint_unavailable),
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = ink.onSurfaceMuted,
                                )
                            } else {
                                Text(
                                    current.fingerprint,
                                    style = MaterialTheme.typography.titleMedium.copy(
                                        fontFamily = FontFamily.Monospace,
                                        textDirection = TextDirection.Ltr,
                                    ),
                                    color = ink.onSurface,
                                    modifier = Modifier.testTag("deviceDetailsFingerprint"),
                                )
                                InkButton(
                                    text = stringResource(if (copied) R.string.sync_device_fingerprint_copied else R.string.sync_device_copy_fingerprint),
                                    onClick = {
                                        DeviceAuth.copy(context, uiResources.getString(R.string.sync_device_fingerprint_title), current.fingerprint)
                                        copied = true
                                    },
                                    style = InkButtonStyle.Secondary,
                                    icon = painterResource(if (copied) R.drawable.ic_check else R.drawable.ic_copy),
                                    modifier = Modifier.testTag("deviceDetailsCopyFingerprint"),
                                )
                            }
                        }
                    }
                    Text(
                        stringResource(R.string.sync_device_fingerprint_hint),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                    )

                    HorizontalDivider(color = ink.outline)

                    // Details
                    DetailRow(stringResource(R.string.sync_device_platform), platformName(current.platform))
                    DetailRow(stringResource(R.string.sync_device_added), joinedText)
                    DetailRow(stringResource(R.string.sync_device_last_seen), lastSeenText)
                    DetailRow(stringResource(R.string.diag_state), statusText)
                    DetailRow(stringResource(R.string.sync_device_transports), transportsText)
                    DetailRow(stringResource(R.string.sync_detail_waiting), current.pending.toString())

                    if (!current.thisDevice && onRevoke != null) {
                        HorizontalDivider(color = ink.outline)
                        InkButton(
                            text = stringResource(R.string.sync_revoke_device),
                            onClick = {
                                onDismiss()
                                onRevoke(device)
                            },
                            style = InkButtonStyle.QuietDanger,
                            modifier = Modifier.testTag("deviceDetailsRevoke"),
                        )
                    }
                }
                HorizontalDivider(color = ink.outline)
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                    horizontalArrangement = Arrangement.End,
                ) {
                    InkButton(stringResource(R.string.done), onDismiss, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("deviceDetailsDone"))
                }
            }
        }
    }
}

@Composable
private fun formatTransports(transports: List<Transport>): String {
    if (transports.isEmpty()) return stringResource(R.string.diag_none)
    return transports.distinct().map { t ->
        when (t) {
            Transport.Server -> stringResource(R.string.sync_way_server)
            Transport.Lan -> stringResource(R.string.sync_way_lan)
            Transport.WebDav -> stringResource(R.string.sync_webdav_title)
            else -> TransportText.providerOf(t)?.let { TransportText.providerName(it) } ?: t.name
        }
    }.joinToString(" · ")
}
