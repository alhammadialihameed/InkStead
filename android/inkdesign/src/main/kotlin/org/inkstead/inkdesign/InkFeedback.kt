// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Snackbar
import androidx.compose.material3.SnackbarData
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/** How serious a banner is. */
enum class InkBannerKind { Danger, Warning, Success, Quiet }

/**
 * Banner (group 3, `design/elements/banner.json`): a message that stays at the top of a screen until it is acted on or
 * closed: a [title], a [message], one [actionLabel] and Close ([closeLabel]). Android ladder step: none, so our own
 * banner in Material's banner pattern, in the container of its [kind] with the edge. It is a live region, assertive
 * for danger.
 */
@Composable
fun InkBanner(
    title: String,
    kind: InkBannerKind,
    modifier: Modifier = Modifier,
    message: String? = null,
    actionLabel: String? = null,
    onAction: () -> Unit = {},
    closeLabel: String? = null,
    onClose: () -> Unit = {},
) {
    val ink = LocalInkColors.current
    val (fill, icon, glyph) = when (kind) {
        InkBannerKind.Danger -> Triple(BannerTokens.dangerContainer(ink), BannerTokens.dangerIcon(ink), InkIcon.Alert)
        InkBannerKind.Warning -> Triple(BannerTokens.warningContainer(ink), BannerTokens.warningIcon(ink), InkIcon.Alert)
        InkBannerKind.Success -> Triple(BannerTokens.successContainer(ink), BannerTokens.successIcon(ink), InkIcon.Check)
        InkBannerKind.Quiet -> Triple(BannerTokens.quietContainer(ink), BannerTokens.quietIcon(ink), InkIcon.Alert)
    }
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = fill,
        border = BorderStroke(1.dp, BannerTokens.edge(ink)),
        modifier = modifier.fillMaxWidth().semantics(mergeDescendants = false) {
            liveRegion = if (kind == InkBannerKind.Danger) LiveRegionMode.Assertive else LiveRegionMode.Polite
        },
    ) {
        Row(Modifier.padding(start = 16.dp, top = 12.dp, bottom = 8.dp, end = 4.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(painterResource(glyph.res), contentDescription = null, tint = icon, modifier = Modifier.padding(top = 2.dp).size(20.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Column(Modifier.semantics(mergeDescendants = true) {}) {
                    Text(title, style = MaterialTheme.typography.titleSmall, color = BannerTokens.title(ink))
                    if (message != null) Text(message, style = MaterialTheme.typography.bodyMedium, color = BannerTokens.message(ink))
                }
                if (actionLabel != null) {
                    TextButton(onClick = onAction, colors = ButtonDefaults.textButtonColors(contentColor = if (kind == InkBannerKind.Quiet) BannerTokens.quietAction(ink) else BannerTokens.action(ink))) {
                        Text(actionLabel)
                    }
                }
            }
            if (closeLabel != null) {
                IconButton(
                    onClick = onClose,
                    colors = IconButtonDefaults.iconButtonColors(contentColor = BannerTokens.close(ink)),
                    modifier = Modifier.size(48.dp).semantics { contentDescription = closeLabel },
                ) { Icon(painterResource(InkIcon.Close.res), contentDescription = null) }
            }
        }
    }
}

/**
 * Toast (group 3, `design/elements/toast.json`): a short message that comes and goes, with at most one action (Undo).
 * Android ladder step: native, the Material 3 Snackbar in the element's colors; show it through a SnackbarHost with
 * `snackbar = { InkToast(it) }`. TalkBack reads it politely; with TalkBack on it stays until dismissed.
 */
@Composable
fun InkToast(data: SnackbarData, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Snackbar(
        snackbarData = data,
        containerColor = ToastTokens.container(ink),
        contentColor = ToastTokens.text(ink),
        actionColor = ToastTokens.action(ink),
        actionContentColor = ToastTokens.action(ink),
        dismissActionContentColor = ToastTokens.text(ink),
        modifier = modifier,
    )
}

/** The state a sync status shows. */
enum class InkSyncState { Synced, Syncing, Offline, Attention }

/**
 * Sync status (group 3, `design/elements/sync-status.json`): the state of sync in a word with its icon ([label],
 * "Synced") and a [detail] ("Up to date"), at the foot of the sidebar; tap for Sync settings. [progress] (0 to 1)
 * shows indexing. Android ladder step: none, so our own clickable OutlinedCard with the LinearProgressIndicator. A
 * change of state is announced politely.
 */
@Composable
fun InkSyncStatus(
    state: InkSyncState,
    label: String,
    detail: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    progress: Float? = null,
    progressText: String? = null,
) {
    val ink = LocalInkColors.current
    val (glyph, tint) = when (state) {
        InkSyncState.Synced -> InkIcon.Synced to SyncStatusTokens.syncedIcon(ink)
        InkSyncState.Syncing -> InkIcon.Syncing to SyncStatusTokens.syncingIcon(ink)
        InkSyncState.Offline -> InkIcon.Offline to SyncStatusTokens.offlineIcon(ink)
        InkSyncState.Attention -> InkIcon.Alert to SyncStatusTokens.attentionIcon(ink)
    }
    OutlinedCard(
        onClick = onClick,
        colors = CardDefaults.outlinedCardColors(containerColor = SyncStatusTokens.container(ink)),
        border = BorderStroke(1.dp, SyncStatusTokens.edge(ink)),
        modifier = modifier.fillMaxWidth().semantics {
            liveRegion = LiveRegionMode.Polite
            if (progressText != null) stateDescription = progressText
        },
    ) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(painterResource(glyph.res), contentDescription = null, tint = tint, modifier = Modifier.size(20.dp))
                Column {
                    Text(label, style = MaterialTheme.typography.titleSmall, color = SyncStatusTokens.label(ink))
                    Text(detail, style = MaterialTheme.typography.bodySmall, color = SyncStatusTokens.detail(ink))
                }
            }
            if (progress != null) {
                LinearProgressIndicator(progress = { progress }, color = SyncStatusTokens.bar(ink), trackColor = SyncStatusTokens.track(ink), modifier = Modifier.fillMaxWidth())
            }
        }
    }
}

/**
 * Progress (group 3, `design/elements/progress.json`): how far a long task is, with its [label] ("Importing from
 * Goodnotes"), [detail] and the [percent] in words ("30 percent"), and an optional Cancel ([cancelLabel]). Android
 * ladder step: native, the Material 3 LinearProgressIndicator with the stop indicator, read as a progress bar with its
 * value. [progress] null shows the indeterminate bar.
 */
@Composable
fun InkProgress(
    label: String,
    progress: Float?,
    modifier: Modifier = Modifier,
    percent: String? = null,
    detail: String? = null,
    cancelLabel: String? = null,
    onCancel: () -> Unit = {},
) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {
            progressBarRangeInfo = ProgressBarRangeInfo(progress ?: 0f, 0f..1f)
            if (percent != null) stateDescription = percent
        }) {
            SideOrUnder(Modifier.fillMaxWidth()) {
                Text(label, style = MaterialTheme.typography.bodyLarge, color = ProgressTokens.label(ink))
                Text(percent ?: "", style = MaterialTheme.typography.bodyMedium, color = ProgressTokens.detail(ink))
            }
            if (progress != null) {
                LinearProgressIndicator(progress = { progress }, color = ProgressTokens.fill(ink), trackColor = ProgressTokens.track(ink), modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp))
            } else {
                LinearProgressIndicator(color = ProgressTokens.fill(ink), trackColor = ProgressTokens.track(ink), modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp))
            }
            if (detail != null) Text(detail, style = MaterialTheme.typography.bodySmall, color = ProgressTokens.detail(ink))
        }
        if (cancelLabel != null) {
            TextButton(onClick = onCancel, colors = ButtonDefaults.textButtonColors(contentColor = ProgressTokens.action(ink))) { Text(cancelLabel) }
        }
    }
}

/**
 * Empty state (group 3, `design/elements/empty-state.json`): what a screen shows when it has nothing yet: a heading
 * ([title], "No notebooks yet"), one [text] line, the primary action and a quiet one. Android ladder step: none, so
 * our own centred column with InkButtons. The drawing is the app's ([art]), in the element's dots and stroke.
 */
@Composable
fun InkEmptyState(
    title: String,
    modifier: Modifier = Modifier,
    text: String? = null,
    primaryLabel: String? = null,
    onPrimary: () -> Unit = {},
    quietLabel: String? = null,
    onQuiet: () -> Unit = {},
    art: (@Composable () -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth().padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        art?.invoke()
        Text(title, style = MaterialTheme.typography.titleLarge, color = EmptyStateTokens.title(ink), textAlign = TextAlign.Center, modifier = Modifier.semantics { heading() })
        if (text != null) Text(text, style = MaterialTheme.typography.bodyMedium, color = EmptyStateTokens.text(ink), textAlign = TextAlign.Center)
        if (primaryLabel != null) InkButton(primaryLabel, onPrimary)
        if (quietLabel != null) InkButton(quietLabel, onQuiet, style = InkButtonStyle.Quiet)
    }
}
