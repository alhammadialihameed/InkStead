// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.SyncChoice
import org.inkstead.app.library.SyncMethod
import org.inkstead.app.library.SyncOffer
import org.inkstead.app.library.SyncPick
import org.inkstead.app.library.TransportText
import org.inkstead.app.ui.Heading
import org.inkstead.app.ui.PrimaryButtonText

/**
 * The first run's last step (flow 7, Choose A4): "Choose how to sync" with the four ways inline,
 * the clouds as chips inside Your own cloud, the promise, and one button that names the choice.
 * A way this build cannot offer is dimmed with the reason and cannot be picked. [onContinue]
 * goes on to what the pick needs (Settings › Sync and devices with it chosen).
 */
@Composable
fun ChooseSyncStep(onContinue: (SyncPick) -> Unit, offer: SyncOffer = remember { syncOffer() }) {
    val ink = LocalInkColors.current
    var method by rememberSaveable { mutableStateOf(SyncChoice.first(offer).method) }
    var provider by rememberSaveable { mutableStateOf(SyncChoice.first(offer).provider) }
    val pick = SyncPick(method, provider)
    fun choose(next: SyncPick) {
        method = next.method
        provider = next.provider ?: provider
    }

    Heading(R.string.sync_choose_title)
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.selectableGroup()) {
        SyncMethod.entries.forEach { way ->
            val dimmed = SyncChoice.dimmed(way, offer)
            WayCard(
                way = way,
                line = methodLine(way, dimmed),
                selected = way == method,
                enabled = dimmed == null,
                onClick = { choose(SyncChoice.pick(pick, way, offer)) },
            ) {
                if (way == SyncMethod.Cloud && method == SyncMethod.Cloud) {
                    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth().padding(top = Spacing.s3)) {
                        CloudProvider.entries.forEach { p ->
                            ProviderChip(
                                provider = p,
                                selected = p == provider,
                                enabled = p in offer.providers,
                                onClick = { choose(SyncChoice.pickProvider(pick, p, offer)) },
                                modifier = Modifier.weight(1f),
                            )
                        }
                    }
                    Text(
                        stringResource(R.string.cloud_folder_note),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(top = Spacing.s2),
                    )
                }
            }
        }
    }
    Row(verticalAlignment = Alignment.Top, modifier = Modifier.semantics(mergeDescendants = true) {}) {
        Icon(painterResource(R.drawable.ic_lock_shield), contentDescription = null, tint = ink.success, modifier = Modifier.size(16.dp))
        Text(
            stringResource(R.string.sync_choose_e2e),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(start = Spacing.s2),
        )
    }
    PrimaryButtonText(continueLabel(pick), "onboardingSync") { onContinue(pick) }
}

/** "Continue with Google Drive", "Connect a server", "Use same Wi-Fi only". */
@Composable
fun continueLabel(pick: SyncPick): String = when (SyncChoice.action(pick)) {
    SyncChoice.Action.StartTrial -> stringResource(R.string.sync_choose_trial)
    SyncChoice.Action.ContinueWithCloud ->
        stringResource(R.string.sync_choose_continue_with, TransportText.providerName(pick.provider ?: CloudProvider.GoogleDrive))
    SyncChoice.Action.ConnectServer -> stringResource(R.string.sync_choose_connect_server)
    SyncChoice.Action.UseWifi -> stringResource(R.string.sync_choose_use_wifi)
}

@Composable
private fun WayCard(
    way: SyncMethod,
    line: String,
    selected: Boolean,
    enabled: Boolean,
    onClick: () -> Unit,
    extra: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(Radius.l)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(if (selected) ink.accentContainer.copy(alpha = 0.35f) else ink.surfaceRaised)
            .border(if (selected) BorderStroke(1.5.dp, ink.accent) else BorderStroke(1.dp, ink.outline), shape)
            .padding(Spacing.s4)
            .testTag("syncWay-${way.name}"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Size.hitTarget - 8.dp)
                .selectable(selected = selected, enabled = enabled, role = Role.RadioButton, onClick = onClick)
                .then(if (enabled) Modifier else Modifier.semantics { disabled() })
                .alpha(if (enabled) 1f else 0.55f),
        ) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier.size(32.dp).clip(RoundedCornerShape(8.dp)).background(ink.surfaceSunken),
            ) {
                Icon(painterResource(methodIcon(way)), contentDescription = null, tint = ink.accent, modifier = Modifier.size(18.dp))
            }
            Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
                Text(methodTitle(way), style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                Text(line, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            RadioButton(selected = selected, onClick = null, enabled = enabled, colors = RadioButtonDefaults.colors(selectedColor = ink.accent))
        }
        extra()
    }
}

@Composable
private fun ProviderChip(provider: CloudProvider, selected: Boolean, enabled: Boolean, onClick: () -> Unit, modifier: Modifier) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(Radius.m),
        border = BorderStroke(if (selected) 1.5.dp else 1.dp, if (selected) ink.accent else ink.outline),
        modifier = modifier
            .heightIn(min = Size.hitTarget)
            .selectable(selected = selected, enabled = enabled, role = Role.RadioButton, onClick = onClick)
            .alpha(if (enabled) 1f else 0.55f)
            .testTag("syncProvider-${provider.name}"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center, modifier = Modifier.padding(horizontal = Spacing.s2, vertical = Spacing.s2)) {
            Icon(painterResource(R.drawable.ic_cloud), contentDescription = null, tint = ink.accent, modifier = Modifier.size(16.dp))
            Text(
                TransportText.providerName(provider),
                style = MaterialTheme.typography.labelLarge,
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(start = Spacing.s1),
            )
        }
    }
}
