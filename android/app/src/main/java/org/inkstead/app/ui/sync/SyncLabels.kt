// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import android.icu.text.RelativeDateTimeFormatter
import android.icu.text.RelativeDateTimeFormatter.Direction
import android.icu.text.RelativeDateTimeFormatter.RelativeUnit
import android.text.format.DateUtils
import androidx.compose.ui.platform.LocalConfiguration
import java.text.DateFormat
import java.util.Date
import androidx.annotation.DrawableRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import kotlinx.coroutines.delay
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.SyncText
import org.inkstead.app.library.TransportText

/** The icon for a status line (SYN-12): cloud with tick, arrows, crossed out, or a warning. */
@DrawableRes
fun syncIcon(status: SyncStatus): Int = when (SyncText.line(status)) {
    SyncText.Line.Off -> R.drawable.ic_device
    SyncText.Line.UpToDate -> R.drawable.ic_synced
    SyncText.Line.Syncing, SyncText.Line.Connecting -> R.drawable.ic_syncing
    SyncText.Line.Offline, SyncText.Line.OfflineWaiting -> R.drawable.ic_offline
    SyncText.Line.NoDeviceNearby -> R.drawable.ic_wifi
    SyncText.Line.Attention -> R.drawable.ic_alert
}

@Composable
fun syncTint(status: SyncStatus): Color {
    val ink = LocalInkColors.current
    return when (SyncText.line(status)) {
        SyncText.Line.Attention -> ink.danger
        SyncText.Line.OfflineWaiting -> ink.warning
        SyncText.Line.UpToDate -> ink.success
        else -> ink.onSurfaceMuted
    }
}

/** The first line of the status card: "Up to date", "Offline". */
@Composable
fun syncTitle(status: SyncStatus): String = when (SyncText.line(status)) {
    SyncText.Line.Off -> stringResource(R.string.sync_line_off)
    SyncText.Line.UpToDate -> stringResource(R.string.sync_line_up_to_date)
    SyncText.Line.Syncing -> stringResource(R.string.sync_line_syncing)
    SyncText.Line.Connecting -> stringResource(R.string.sync_line_connecting)
    SyncText.Line.Offline, SyncText.Line.OfflineWaiting -> stringResource(R.string.sync_line_offline)
    SyncText.Line.NoDeviceNearby -> stringResource(R.string.lan_title)
    SyncText.Line.Attention -> stringResource(R.string.sync_line_attention)
}

/** The second line: "Everything sent and received, 2 min ago", "14 changes waiting". */
@Composable
fun syncDetail(status: SyncStatus, nowMs: Long): String = when (SyncText.line(status)) {
    SyncText.Line.Off -> stringResource(R.string.sync_line_off_detail)
    SyncText.Line.UpToDate -> stringResource(R.string.sync_line_up_to_date_detail, relativeTime(status.lastSyncedMs, nowMs))
    SyncText.Line.Syncing -> pluralStringResource(R.plurals.sync_changes_sending, status.pending, status.pending)
    SyncText.Line.Connecting -> stringResource(R.string.sync_line_connecting_detail, connectingTarget(status))
    SyncText.Line.Offline -> stringResource(if (status.secretsUnavailable) R.string.sync_keys_locked else R.string.sync_line_offline_detail)
    SyncText.Line.OfflineWaiting -> pluralStringResource(R.plurals.sync_changes_waiting, status.pending, status.pending)
    SyncText.Line.NoDeviceNearby -> stringResource(R.string.sync_line_no_device_nearby)
    SyncText.Line.Attention -> if (status.secretsMissing) {
        stringResource(R.string.sync_keys_missing_title)
    } else {
        status.message?.takeIf { it.isNotBlank() } ?: stringResource(R.string.sync_line_attention_detail)
    }
}

@Composable
fun syncStateName(state: SyncState): String = stringResource(
    when (state) {
        SyncState.Off -> R.string.sync_state_off
        SyncState.Connecting -> R.string.sync_state_connecting
        SyncState.Online -> R.string.sync_state_online
        SyncState.Offline -> R.string.sync_state_offline
        SyncState.Error -> R.string.sync_state_error
    },
)

/** "just now", "3 min ago", "yesterday"; "never" for 0. */
@Composable
fun relativeTime(ms: Long, nowMs: Long): String = when {
    ms <= 0 -> stringResource(R.string.sync_never)
    nowMs - ms < DateUtils.MINUTE_IN_MILLIS -> stringResource(R.string.sync_just_now)
    else -> {
        // DateUtils uses the process locale, which can differ from the activity's language.
        val locale = LocalConfiguration.current.locales[0]
        val formatter = remember(locale) { RelativeDateTimeFormatter.getInstance(locale) }
        val age = nowMs - ms
        when {
            age < DateUtils.HOUR_IN_MILLIS -> formatter.format((age / DateUtils.MINUTE_IN_MILLIS).toDouble(), Direction.LAST, RelativeUnit.MINUTES)
            age < DateUtils.DAY_IN_MILLIS -> formatter.format((age / DateUtils.HOUR_IN_MILLIS).toDouble(), Direction.LAST, RelativeUnit.HOURS)
            age < DateUtils.WEEK_IN_MILLIS -> formatter.format((age / DateUtils.DAY_IN_MILLIS).toDouble(), Direction.LAST, RelativeUnit.DAYS)
            else -> DateFormat.getDateInstance(DateFormat.MEDIUM, locale).format(Date(ms))
        }
    }
}

/** Platform names are product names and stay as they are in every language. */
fun platformName(platform: String): String = when (platform.lowercase()) {
    "ipados" -> "iPadOS"
    "ios" -> "iOS"
    "android" -> "Android"
    "harmonyos" -> "HarmonyOS"
    else -> platform
}

/** "sync.example.org" for "https://sync.example.org/". */
fun hostOf(server: String?): String =
    server.orEmpty().substringAfter("://").substringBefore('/').ifEmpty { server.orEmpty() }

/** The current time, updated every [periodMs], for "2 min ago" and countdowns. */
@Composable
fun rememberNow(periodMs: Long = 30_000): Long {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(periodMs) {
        while (true) {
            now = System.currentTimeMillis()
            delay(periodMs - now % periodMs)
        }
    }
    return now
}

/** What "Reaching ..." names: the server, else the active transports, else the local network. */
@Composable
private fun connectingTarget(status: SyncStatus): String {
    TransportText.serverOf(status)?.let { return hostOf(it) }
    val labels = TransportText.active(status).map { transportLabel(it, status) }
    return if (labels.isNotEmpty()) labels.joinToString(" · ") else stringResource(R.string.lan_title)
}
