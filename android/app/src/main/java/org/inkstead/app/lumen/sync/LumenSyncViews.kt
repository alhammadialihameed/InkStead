// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.sync

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.clip
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.lumen.shell.lumenOverline
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkTurning
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.SyncText
import org.inkstead.app.library.SyncWays
import org.inkstead.app.library.deviceForm
import org.inkstead.app.ui.isolate
import org.inkstead.app.ui.sync.platformName
import org.inkstead.app.ui.sync.relativeTime
import org.inkstead.app.ui.sync.syncDetail
import org.inkstead.app.ui.sync.syncIcon
import org.inkstead.app.ui.sync.syncTitle
import org.inkstead.app.ui.sync.transportsSummary
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.LumenCard
import org.inkstead.app.lumen.extras.TonalAction
import org.inkstead.app.design.LocalEink
import org.inkstead.inkdesign.LumenSettingsTileLook
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.LayoutDirection
import org.inkstead.inkdesign.LumenGlow
import org.inkstead.inkdesign.LumenSettingsTile
import org.inkstead.inkdesign.LumenTileHue

/**
 * The status card (board `statusCard`). In step or syncing it is the place's one glowing hero, with Sync now and Add a
 * device, and on a wide window the check in its rings; offline or with a problem it is a plain card with the state on a
 * tinted tile, in the warning or danger color. The buttons call what the classic page passes in.
 */
@Composable
fun LumenSyncStatusCard(
    status: SyncStatus,
    devices: List<DeviceInfo>,
    now: Long,
    wide: Boolean,
    onSyncNow: () -> Unit,
    onAddDevice: () -> Unit,
) {
    val ink = LocalInkColors.current
    val line = SyncText.line(status)
    val count = maxOf(status.deviceCount, devices.size)
    val synced = line == SyncText.Line.UpToDate
    val headline = if (synced) {
        stringResource(R.string.home_synced) + " · " + pluralStringResource(R.plurals.shell_devices, count, count)
    } else syncDetail(status, now)
    val words: @Composable ColumnScope.() -> Unit = {
        Text(
            (if (synced) stringResource(R.string.privacy_leaves_sync_title) else syncTitle(status)).uppercase(LocalConfiguration.current.locales[0]),
            style = lumenOverline(),
            color = when (line) {
                SyncText.Line.Offline, SyncText.Line.OfflineWaiting -> ink.warning
                SyncText.Line.Attention -> ink.danger
                else -> ink.onSurfaceMuted
            },
            modifier = Modifier.testTag("lumenSyncState"),
        )
        Text(
            headline,
            style = MaterialTheme.typography.headlineSmall.copy(fontWeight = FontWeight.SemiBold),
            color = ink.onSurface,
            modifier = Modifier.semantics { heading() }.testTag("syncHeroTitle"),
        )
        val from = SyncWays.lastChangeFrom(status, devices)
        Text(
            if (from != null) {
                stringResource(R.string.sync_last_change_from, isolate(from.name.trim()), relativeTime(status.lastChangeMs, now))
            } else {
                stringResource(R.string.sync_last_change, relativeTime(status.lastSyncedMs, now))
            },
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(top = Spacing.s1).testTag("syncLastChange"),
        )
        // On a line of its own, so a long server name never pushes the time apart.
        val ways = transportsSummary(status)
        Text(
            (if (ways.isNotEmpty()) "$ways · " else "") + stringResource(R.string.sync_e2e_lower),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
        )
    }
    val buttons: @Composable (Boolean) -> Unit = { primary ->
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(top = Spacing.s4),
        ) {
            if (primary) InkButton(
                stringResource(R.string.lumen_sync_now), onSyncNow,
                enabled = line != SyncText.Line.Syncing, icon = painterResource(R.drawable.ic_syncing),
                modifier = Modifier.testTag("lumenSyncNow"),
            ) else TonalAction(
                stringResource(R.string.lumen_sync_now), onSyncNow, Modifier.testTag("lumenSyncNow"), R.drawable.ic_syncing,
            )
            if (org.inkstead.app.library.TransportText.canAddDevice(status)) TonalAction(
                stringResource(R.string.sync_add_device), onAddDevice, Modifier.testTag("lumenSyncAddDevice"), R.drawable.ic_plus,
            )
        }
    }
    if (LumenSync.isHero(line)) {
        val busy = line != SyncText.Line.UpToDate
        SyncLight(busy) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(
                            painterResource(syncIcon(status)),
                            contentDescription = null,
                            tint = if (busy) ink.accent else ink.success,
                            modifier = Modifier.size(40.dp).inkTurning(line == SyncText.Line.Syncing),
                        )
                        Column(Modifier.weight(1f), content = words)
                    }
                    buttons(true)
                }
                if (wide && !busy && androidx.compose.ui.platform.LocalDensity.current.fontScale < 1.5f) SyncRings()
            }
        }
    } else {
        LumenCard(Modifier.fillMaxWidth().testTag("syncHero")) {
            Column(Modifier.padding(20.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                    val problem = line == SyncText.Line.Attention
                    // Same Wi-Fi with no other device nearby is no warning: nothing is wrong, nothing can be sent yet.
                    val calm = line == SyncText.Line.NoDeviceNearby
                    LumenSyncStateTile(
                        syncIcon(status),
                        tint = when {
                            problem -> ink.danger
                            calm -> ink.onSurfaceMuted
                            else -> ink.warning
                        },
                        fill = when {
                            problem -> ink.dangerContainer
                            calm -> ink.surfaceSunken
                            else -> ink.warningContainer
                        },
                    )
                    Column(Modifier.weight(1f), content = words)
                }
                buttons(false)
            }
        }
    }
}

/** A state's icon on its tinted tile, in front of a card's words. */
@Composable
private fun LumenSyncStateTile(@DrawableRes icon: Int, tint: Color, fill: Color) {
    Box(contentAlignment = Alignment.Center, modifier = Modifier.size(54.dp).background(fill, RoundedCornerShape(16.dp)).testTag("lumenSyncStateTile")) {
        Icon(painterResource(icon), contentDescription = null, tint = tint, modifier = Modifier.size(26.dp))
    }
}

/** Sync off (board `offCard`): what that means here. The ways to sync and to join follow under it, as before. */
@Composable
fun LumenSyncOffCard() {
    val ink = LocalInkColors.current
    LumenCard(Modifier.fillMaxWidth().testTag("lumenSyncOff")) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
            modifier = Modifier.padding(20.dp).semantics(mergeDescendants = true) { heading() },
        ) {
            LumenSyncStateTile(R.drawable.ic_offline, tint = ink.onSurfaceMuted, fill = ink.surfaceSunken)
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.sync_off_title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
                Text(stringResource(R.string.sync_off_detail), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            }
        }
    }
}

/**
 * This device's sync keys are gone (ADR 0002, the state the app already knows): what happened, what stays, and the
 * classic page's own way back: Restore with a recovery code when [withCode] (a server), else Turn off sync, to set it
 * up again from another device. Nothing here reads, makes or replaces a key.
 */
@Composable
fun LumenSyncKeyMissingCard(withCode: Boolean, onAction: () -> Unit) {
    val ink = LocalInkColors.current
    LumenCard(Modifier.fillMaxWidth().testTag("syncKeysMissing")) {
        Column(Modifier.padding(20.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                LumenSyncStateTile(R.drawable.ic_lock, tint = ink.warning, fill = ink.warningContainer)
                Column(Modifier.weight(1f)) {
                    Text(
                        stringResource(R.string.lumen_sync_key_missing),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                        color = ink.warning,
                    )
                    Text(
                        stringResource(LumenSync.keysMissingTitle(deviceForm())),
                        style = MaterialTheme.typography.titleLarge,
                        color = ink.onSurface,
                        modifier = Modifier.semantics { heading() },
                    )
                    Text(
                        stringResource(if (withCode) R.string.sync_keys_missing_body else R.string.sync_keys_missing_no_server_body),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(top = Spacing.s1),
                    )
                }
            }
            InkButton(
                stringResource(if (withCode) R.string.sync_recover_title else R.string.sync_turn_off),
                onAction,
                modifier = Modifier.padding(top = Spacing.s4).testTag(if (withCode) "lumenSyncRecover" else "lumenSyncTurnOff"),
            )
        }
    }
}

/**
 * A device in the list: its platform's tile, the name (the middle goes when it is too long, since two devices often
 * differ only at the end) and what it is and when it was last seen. A tap opens its details, where Revoke is.
 */
@Composable
fun LumenSyncDeviceRow(device: DeviceInfo, now: Long, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val form = deviceForm()
    val seen = if (device.thisDevice) {
        stringResource(LumenSync.thisDevice(form))
    } else {
        stringResource(R.string.sync_last_seen, relativeTime(device.lastSeenMs, now))
    }
    LumenSyncRow(
        icon = LumenSync.deviceIcon(device, form),
        hue = LumenSync.deviceHue(device.platform),
        onClick = onClick,
        modifier = Modifier.testTag("device-${device.id}"),
    ) {
        Text(device.name, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.MiddleEllipsis)
        Text("${isolate(platformName(device.platform))} · $seen", style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}

/** A row of a Lumen sync card: the tile, the words, and a chevron when it opens something. */
@Composable
fun LumenSyncRow(
    @DrawableRes icon: Int,
    hue: LumenTileHue,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    chevron: Boolean = true,
    words: @Composable ColumnScope.() -> Unit,
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
        modifier = modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
    ) {
        LumenSettingsTile(painterResource(icon), hue, Modifier.size(40.dp).clip(CircleShape))
        Column(Modifier.weight(1f), content = words)
        if (chevron) {
            Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
private fun SyncLight(busy: Boolean, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    val plain = LumenSettingsTileLook.isPlain(ink, LocalEink.current)
    val modifier = Modifier.fillMaxWidth().testTag("syncHero")
    if (busy) {
        LumenGlow(live = true, modifier) { content() }
    } else LumenCard(modifier) {
        Box(Modifier.fillMaxWidth().drawWithCache {
            val light = if (plain || size.width == 0f) null else Brush.radialGradient(
                listOf(ink.glow, Color.Transparent),
                Offset(size.width * (if (layoutDirection == LayoutDirection.Rtl) 0.14f else 0.86f), size.height / 2),
                radius = size.width * 0.58f,
            )
            onDrawBehind { if (light != null) drawRect(light) }
        }.padding(20.dp)) { content() }
    }
}

@Composable
private fun SyncRings() {
    val ink = LocalInkColors.current
    val plain = LumenSettingsTileLook.isPlain(ink, LocalEink.current)
    Box(
        Modifier.padding(start = Spacing.s4).size(184.dp).testTag("lumenSyncOrb").drawBehind {
            val r = size.minDimension / 2 - 5.dp.toPx()
            if (!plain) {
                val line = ink.glow
                drawCircle(line, r, style = Stroke(1.dp.toPx()))
                drawCircle(line, r * 0.66f, style = Stroke(1.dp.toPx(),
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx()))))
                drawCircle(ink.accent, 4.dp.toPx(), center - Offset(0f, r))
                drawCircle(ink.accent, 3.dp.toPx(), center + Offset(-0.88f * r, 0.475f * r))
                drawCircle(ink.success, 4.dp.toPx(), center + Offset(0.96f * r, 0.28f * r))
                drawCircle(ink.successContainer, 39.dp.toPx())
            }
            drawCircle(ink.success, 32.dp.toPx())
        }, contentAlignment = Alignment.Center,
    ) {
        Icon(painterResource(R.drawable.ic_check), null, Modifier.size(36.dp), tint = ink.surfaceRaised)
    }
}
