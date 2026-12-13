// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.annotation.DrawableRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.library.SyncMethod
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.SyncText
import org.inkstead.app.library.SyncTiming
import org.inkstead.app.library.SyncWays
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.InkSwitch

/*
 * Flow 7, Sync and devices with sync on (design/sync.md, the status board): the status card with
 * the devices diagram, the devices with when each was last seen, and the options this build has.
 */

/** The status card: state chip and last sync, "Your 4 devices are in step", the way, and the diagram. */
@Composable
internal fun SyncStatusHero(status: SyncStatus, devices: List<DeviceInfo>, now: Long, wide: Boolean) {
    val ink = LocalInkColors.current
    val line = SyncText.line(status)
    val count = maxOf(status.deviceCount, devices.size)
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth().testTag("syncHero")) {
        Row(Modifier.padding(Spacing.s4), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.semantics(mergeDescendants = true) {}) {
                    Surface(
                        color = if (line == SyncText.Line.UpToDate) ink.successContainer else ink.surfaceSunken,
                        shape = RoundedCornerShape(50),
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = Spacing.s2, vertical = 3.dp)) {
                            Icon(painterResource(syncIcon(status)), contentDescription = null, tint = syncTint(status), modifier = Modifier.size(14.dp))
                            Text(
                                syncTitle(status),
                                style = MaterialTheme.typography.labelMedium,
                                color = if (line == SyncText.Line.UpToDate) ink.success else ink.onSurface,
                                modifier = Modifier.padding(start = Spacing.s1),
                            )
                        }
                    }
                    // Status A2: "Last change from Galaxy Tab, 2 min ago" once another device's
                    // change arrived, else when this device last synced.
                    val from = SyncWays.lastChangeFrom(status, devices)
                    Text(
                        if (from != null) {
                            stringResource(R.string.sync_last_change_from, from.name.trim(), relativeTime(status.lastChangeMs, now))
                        } else {
                            stringResource(R.string.sync_last_change, relativeTime(status.lastSyncedMs, now))
                        },
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(start = Spacing.s2).then(if (from != null) Modifier.testTag("syncLastChangeFrom") else Modifier),
                    )
                }
                Spacer(Modifier.height(Spacing.s2))
                Text(
                    if (line == SyncText.Line.UpToDate) {
                        pluralStringResource(R.plurals.sync_in_step, count, count)
                    } else {
                        syncDetail(status, now)
                    },
                    style = MaterialTheme.typography.titleLarge,
                    color = ink.onSurface,
                    modifier = Modifier.testTag("syncHeroTitle"),
                )
                val ways = transportsSummary(status)
                Text(
                    (if (ways.isNotEmpty()) "$ways · " else "") + stringResource(R.string.sync_e2e_lower),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                )
            }
            if (wide) {
                val platforms = SyncWays.platforms(devices)
                if (platforms.isNotEmpty()) DevicesDiagram(platforms, SyncWays.methodOf(status), Modifier.padding(start = Spacing.s4))
            }
        }
    }
}

/** The devices diagram: a tile per platform, joined by dashes through the way in use. */
@Composable
private fun DevicesDiagram(platforms: List<String>, method: SyncMethod?, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val names = platforms.joinToString(", ") { platformName(it) }
    Row(
        verticalAlignment = Alignment.Top,
        modifier = modifier.semantics(mergeDescendants = true) { contentDescription = names }.testTag("syncDiagram"),
    ) {
        platforms.forEachIndexed { i, platform ->
            if (i > 0) Dashes()
            Tile(R.drawable.ic_device, platformName(platform), accent = i == 0)
            if (i == 0 && method != null) {
                Dashes()
                Tile(methodIcon(method), null, accent = true)
            }
        }
    }
}

@Composable
private fun Tile(@DrawableRes icon: Int, label: String?, accent: Boolean) {
    val ink = LocalInkColors.current
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.width(64.dp)) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(if (label == null) 44.dp else 36.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(if (accent) ink.accentContainer else ink.surfaceSunken),
        ) {
            Icon(painterResource(icon), contentDescription = null, tint = if (accent) ink.onAccentContainer else ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
        }
        if (label != null) {
            Text(label, style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, modifier = Modifier.padding(top = Spacing.s1))
        }
    }
}

@Composable
private fun Dashes() {
    val color = LocalInkColors.current.outlineStrong
    Canvas(Modifier.padding(top = 18.dp).width(20.dp).height(2.dp)) {
        drawLine(color, Offset(0f, size.height / 2), Offset(size.width, size.height / 2), strokeWidth = size.height, pathEffect = PathEffect.dashPathEffect(floatArrayOf(6f, 5f)))
    }
}

/**
 * One device in the list: a tile, the name, the platform, and on the trailing side "This device"
 * or a dot and when it was last seen. [trailing] holds Revoke.
 */
@Composable
internal fun DeviceListRow(
    device: DeviceInfo,
    now: Long,
    onClick: (() -> Unit)? = null,
    trailing: @Composable (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .then(if (onClick != null) Modifier.clickable(role = Role.Button, onClick = onClick) else Modifier)
            .heightIn(min = Size.hitTarget)
            .padding(start = Spacing.s4, end = Spacing.s2, top = Spacing.s2, bottom = Spacing.s2)
            .testTag("device-${device.id}"),
    ) {
        Row(Modifier.weight(1f).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(32.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(if (device.thisDevice) ink.accentContainer else ink.surfaceSunken),
            ) {
                Icon(painterResource(R.drawable.ic_device), contentDescription = null, tint = if (device.thisDevice) ink.onAccentContainer else ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
            }
            Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
                Text(device.name, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(platformName(device.platform), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            if (device.thisDevice) {
                Text(stringResource(R.string.sync_this_device), style = MaterialTheme.typography.labelMedium, color = ink.accent, modifier = Modifier.padding(horizontal = Spacing.s2))
            } else {
                val recent = now - device.lastSeenMs < RECENT_MS
                Box(Modifier.size(6.dp).clip(CircleShape).background(if (recent) ink.success else ink.outlineStrong))
                Text(
                    relativeTime(device.lastSeenMs, now),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(start = Spacing.s1, end = Spacing.s2),
                )
            }
        }
        trailing?.invoke()
    }
}

/** A switch row in Options: title, detail, and the switch; the whole row toggles. */
@Composable
internal fun OptionSwitchRow(title: String, detail: String, checked: Boolean, tag: String, onChange: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Switch) { onChange(!checked) }
            .semantics(mergeDescendants = true) { toggleableState = ToggleableState(checked) }
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
            .testTag(tag),
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        InkSwitch(checked = checked, onCheckedChange = null)
    }
}

/** Seen within the last ten minutes: the dot is green. */
private const val RECENT_MS = 10 * 60 * 1000L

/**
 * "Tell me when sync stops": while the app runs, a notification once per stop when changes have
 * waited for a day without a sync (SyncTiming.stalled). Off in Options.
 */
@Composable
fun SyncStopWatcher(repository: InkRepository) {
    val settings = LocalAppSettings.current ?: return
    val context = LocalContext.current
    val status = repository.syncStatus
    val now = rememberNow(15 * 60_000L)
    LaunchedEffect(status, now, settings.syncStopAlert) {
        if (!settings.syncStopAlert || !SyncTiming.stalled(status, now)) return@LaunchedEffect
        if (settings.syncStopNotifiedFor == status.lastSyncedMs) return@LaunchedEffect
        if (SyncStopNotice.post(context, status.pending)) settings.syncStopNotifiedFor = status.lastSyncedMs
    }
}

/** The notification itself. Returns false when notifications are not allowed. */
object SyncStopNotice {
    const val CHANNEL = "inkstead.sync"
    private const val ID = 7007

    fun post(context: Context, pending: Int): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        val manager = context.getSystemService(NotificationManager::class.java) ?: return false
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, context.getString(R.string.sync_stop_channel), NotificationManager.IMPORTANCE_DEFAULT),
        )
        // A notification can outlive the launcher alias that was enabled when it was posted. The flags bring the open
        // app forward instead of starting a second copy over it.
        val intent = Intent(context, org.inkstead.app.MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val open = PendingIntent.getActivity(context, ID, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_offline)
            .setContentTitle(context.getString(R.string.sync_stop_title))
            .setContentText(context.resources.getQuantityString(R.plurals.sync_stop_text, pending, pending))
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        return runCatching { NotificationManagerCompat.from(context).notify(ID, notification) }.isSuccess
    }
}
