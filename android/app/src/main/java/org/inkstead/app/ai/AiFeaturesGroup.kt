// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.foundation.layout.Row
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckbox
import org.inkstead.inkdesign.InkSwitchRow

/** "this tablet" or "this phone", by the window's width (flow 8 copy). */
@Composable
internal fun thisDevice(): String =
    stringResource(if (LocalConfiguration.current.screenWidthDp < 600) R.string.ai_this_phone else R.string.ai_this_tablet)

/**
 * Settings › Audio and AI › AI features (AUD-22, `f8_m12_audio_and_ai_ai_features_off`, `f8_m12_ai_features_on`; Ali
 * 2026-11-27, S1–S6, the switch first): the master switch, what stays on with it off, and, while on, one switch per
 * feature. Turning it off asks first and can also remove the downloaded models. Hidden under a managed setting.
 */
@Composable
internal fun AiFeaturesGroup(service: AiService, engine: EngineKind) {
    val ink = LocalInkColors.current
    var state by remember { mutableStateOf(runCatching { service.aiState }.getOrDefault(AiState())) }
    var askOff by remember { mutableStateOf(false) }
    if (state.managedOff) return
    val device = thisDevice()

    fun refresh() {
        state = runCatching { service.aiState }.getOrDefault(state)
        AiSwitchEvents.changed()
    }

    org.inkstead.app.ui.SettingsSectionHeader(stringResource(R.string.ai_features), org.inkstead.app.ui.SettingScope.FollowsYou)
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth().testTag("aiFeatures")) {
        Column {
            InkSwitchRow(
                title = stringResource(R.string.ai_features),
                checked = state.enabled,
                onCheckedChange = { on ->
                    if (on) {
                        runCatching { service.setAiEnabled(true) }
                        refresh()
                    } else {
                        askOff = true
                    }
                },
                hint = when {
                    !state.enabled -> stringResource(R.string.ai_features_off_hint)
                    engine == EngineKind.Local -> stringResource(R.string.ai_features_on_local, device)
                    engine.isExternal -> stringResource(R.string.ai_features_on_external)
                    else -> stringResource(R.string.ai_features_on_no_engine)
                },
                modifier = Modifier.testTag("aiFeaturesSwitch"),
            )
            if (state.enabled && state.waitingForModel) {
                Text(
                    stringResource(R.string.ai_features_waiting),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
                )
            }
        }
    }
    if (!state.enabled) {
        Text(
            stringResource(R.string.ai_features_off_footer, device),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        )
    } else {
        // "What it does": one switch per feature; off means gone from menus and panels.
        org.inkstead.app.ui.SettingsSectionHeader(stringResource(R.string.ai_features_what), org.inkstead.app.ui.SettingScope.FollowsYou)
        Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
            Column {
                val features = listOf(
                    Triple(AiSwitch.Summaries, R.string.ai_feature_summaries, R.string.ai_feature_summaries_hint),
                    Triple(AiSwitch.Ask, R.string.ai_feature_ask, R.string.ai_feature_ask_hint),
                    Triple(AiSwitch.NoteViews, R.string.ai_feature_views, R.string.ai_feature_views_hint),
                    Triple(AiSwitch.AskSelection, R.string.ai_feature_ask_selection, R.string.ai_feature_ask_selection_hint),
                    Triple(AiSwitch.AskRecording, R.string.ai_feature_ask_recording, R.string.ai_feature_ask_recording_hint),
                    Triple(AiSwitch.Listen, R.string.ai_feature_listen, R.string.ai_feature_listen_hint),
                    Triple(AiSwitch.GenerateCards, R.string.ai_feature_cards, R.string.ai_feature_cards_hint),
                )
                features.forEachIndexed { i, (feature, title, hint) ->
                    InkSwitchRow(
                        title = stringResource(title),
                        checked = state.features[feature] ?: true,
                        onCheckedChange = { on ->
                            runCatching { service.setFeatureSwitch(feature, on) }
                            refresh()
                        },
                        hint = stringResource(hint),
                        modifier = Modifier.testTag("aiFeature-${feature.key}"),
                    )
                    if (i < features.lastIndex) HorizontalDivider(color = ink.outline)
                }
            }
        }
        Text(
            stringResource(R.string.ai_features_what_footer),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        )
    }

    if (askOff) {
        val bytes = remember { runCatching { service.downloadedModelsBytes }.getOrDefault(0L) }
        var remove by remember { mutableStateOf(false) }
        InkAlertDialog(
            onDismissRequest = { askOff = false },
            modifier = Modifier.testTag("aiTurnOff"),
            title = { Text(stringResource(R.string.ai_turn_off_title)) },
            text = {
                Column {
                    Text(stringResource(R.string.ai_turn_off_text))
                    if (bytes > 0) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 48.dp)
                                .toggleable(value = remove, role = Role.Checkbox, onValueChange = { remove = it })
                                .padding(top = Spacing.s2)
                                .testTag("aiTurnOffRemove"),
                        ) {
                            InkCheckbox(checked = remove, onCheckedChange = null)
                            Column(Modifier.padding(start = Spacing.s2)) {
                                Text(stringResource(R.string.ai_turn_off_remove))
                                Text(
                                    stringResource(R.string.ai_turn_off_frees, android.text.format.Formatter.formatShortFileSize(androidx.compose.ui.platform.LocalContext.current, bytes)),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ink.onSurfaceMuted,
                                )
                            }
                        }
                    }
                }
            },
            confirmButton = {
                InkButton(
                    stringResource(R.string.ai_turn_off),
                    {
                        askOff = false
                        runCatching { service.setAiEnabled(false) }
                        if (remove) runCatching { service.removeDownloadedModels() }
                        refresh()
                    },
                    style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("aiTurnOffConfirm"),
                )
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { askOff = false }, style = InkButtonStyle.Quiet) },
        )
    }
}
