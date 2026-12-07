// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KbChip
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkSegmented

/*
 * Flow 6 deck preset settings (`6:deck-settings`, `6:deck-revert`): per-preset card order
 * (Reviews first, New first, Mixed), rating buttons (Two, Four), and Revert to defaults,
 * backed directly by the Rust core's StudyPreset CRDT records.
 */

object DeckPresetSettings {
    val orders = listOf(
        StudyPresetInfo.ORDER_REVIEWS_FIRST,
        StudyPresetInfo.ORDER_NEW_FIRST,
        StudyPresetInfo.ORDER_MIXED,
    )

    val buttonCounts = listOf(2, 4)

    fun presetFor(presets: List<StudyPresetInfo>, name: String): StudyPresetInfo =
        presets.firstOrNull { it.name == name }
            ?: presets.firstOrNull { it.name == StudyPresetInfo.DEFAULT_PRESET }
            ?: StudyPresetInfo(name = name.ifBlank { StudyPresetInfo.DEFAULT_PRESET })

    fun withOrder(preset: StudyPresetInfo, order: String): StudyPresetInfo =
        preset.copy(
            order = if (order in orders) order else StudyPresetInfo.ORDER_REVIEWS_FIRST,
        )

    fun withButtons(preset: StudyPresetInfo, buttons: Int): StudyPresetInfo =
        preset.copy(buttons = if (buttons == 2) 2 else 4)

    fun revertToDefaults(preset: StudyPresetInfo): StudyPresetInfo = preset.withDefaults()
}

@Composable
fun DeckSettingsDialog(
    repository: InkRepository,
    initialPresetName: String = StudyPresetInfo.DEFAULT_PRESET,
    deckLabel: String? = null,
    onDismiss: () -> Unit,
    onSaved: () -> Unit,
) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var presets by remember { mutableStateOf<List<StudyPresetInfo>>(emptyList()) }
    var current by remember { mutableStateOf<StudyPresetInfo?>(null) }
    var saving by remember { mutableStateOf(false) }
    var presetMenu by remember { mutableStateOf(false) }
    var confirmingRevert by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(initialPresetName) {
        val loaded = runCatching { repository.studying { presets() } }.getOrDefault(listOf(StudyPresetInfo()))
        presets = loaded.ifEmpty { listOf(StudyPresetInfo()) }
        current = DeckPresetSettings.presetFor(presets, initialPresetName)
    }

    fun persist(updated: StudyPresetInfo, closeAfter: Boolean) {
        saving = true
        error = null
        scope.launch {
            runCatching { repository.studying { setPreset(updated) } }.fold(
                onSuccess = {
                    saving = false
                    presets = presets.map { if (it.name == updated.name) updated else it }
                    current = updated
                    repository.changed()
                    onSaved()
                    if (closeAfter) onDismiss()
                },
                onFailure = {
                    saving = false
                    error = it.message ?: it.javaClass.simpleName
                },
            )
        }
    }

    val preset = current
    InkAlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        title = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                Text(stringResource(R.string.study_deck_settings))
                if (!deckLabel.isNullOrBlank()) {
                    Text(deckLabel, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
            }
        },
        text = {
            if (preset != null) {
                Column(
                    verticalArrangement = Arrangement.spacedBy(Spacing.s4),
                    modifier = Modifier
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState())
                        .testTag("deckSettingsDialog"),
                ) {
                    if (presets.size > 1) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text(
                                stringResource(R.string.study_preset),
                                style = MaterialTheme.typography.labelLarge,
                                color = ink.onSurfaceMuted,
                                modifier = Modifier.weight(1f),
                            )
                            Box {
                                KbChip(preset.name, tag = "deckPresetPicker") { presetMenu = true }
                                InkDropdownMenu(expanded = presetMenu, onDismissRequest = { presetMenu = false }) {
                                    presets.forEach { p ->
                                        DropdownMenuItem(
                                            text = { Text(p.name) },
                                            onClick = {
                                                presetMenu = false
                                                current = p
                                            },
                                        )
                                    }
                                }
                            }
                        }
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        Text(
                            stringResource(R.string.study_order),
                            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                            color = ink.onSurfaceMuted,
                        )
                        val orderIndex = DeckPresetSettings.orders.indexOf(preset.order).coerceAtLeast(0)
                        InkSegmented(
                            options = listOf(
                                stringResource(R.string.study_order_reviews_first),
                                stringResource(R.string.study_order_new_first),
                                stringResource(R.string.study_order_mixed),
                            ),
                            selected = orderIndex,
                            onSelect = { i ->
                                current = DeckPresetSettings.withOrder(preset, DeckPresetSettings.orders[i])
                            },
                            tags = DeckPresetSettings.orders.map { "deckOrder-$it" },
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        Text(
                            stringResource(R.string.study_rating_buttons),
                            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                            color = ink.onSurfaceMuted,
                        )
                        val buttonsIndex = if (preset.buttons == 2) 0 else 1
                        InkSegmented(
                            options = listOf(
                                stringResource(R.string.study_rating_buttons_two),
                                stringResource(R.string.study_rating_buttons_four),
                            ),
                            selected = buttonsIndex,
                            onSelect = { i ->
                                current = DeckPresetSettings.withButtons(preset, DeckPresetSettings.buttonCounts[i])
                            },
                            tags = listOf("deckButtons-2", "deckButtons-4"),
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                    HorizontalDivider(color = ink.outline)
                    InkButton(
                        stringResource(R.string.study_revert_defaults),
                        onClick = { confirmingRevert = true },
                        enabled = !saving && !preset.isDefaultConfig,
                        style = InkButtonStyle.QuietDanger,
                        modifier = Modifier.testTag("deckRevertDefaults"),
                    )
                    error?.let { msg ->
                        Text(msg, style = MaterialTheme.typography.bodySmall, color = ink.danger, modifier = Modifier.padding(top = Spacing.s1))
                    }
                }
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.done),
                onClick = { preset?.let { persist(it, closeAfter = true) } },
                enabled = preset != null && !saving,
                style = InkButtonStyle.Primary,
                modifier = Modifier.testTag("deckSettingsSave"),
            )
        },
        dismissButton = {
            InkButton(
                stringResource(R.string.cancel),
                onClick = onDismiss,
                enabled = !saving,
                style = InkButtonStyle.Quiet,
            )
        },
    )

    if (confirmingRevert && preset != null) {
        InkAlertDialog(
            onDismissRequest = { confirmingRevert = false },
            title = { Text(stringResource(R.string.study_revert_defaults_title)) },
            text = { Text(stringResource(R.string.study_revert_defaults_body, preset.name)) },
            confirmButton = {
                InkButton(
                    stringResource(R.string.study_revert_defaults),
                    onClick = {
                        confirmingRevert = false
                        persist(DeckPresetSettings.revertToDefaults(preset), closeAfter = false)
                    },
                    style = InkButtonStyle.QuietDanger,
                    modifier = Modifier.testTag("deckRevertConfirm"),
                )
            },
            dismissButton = {
                InkButton(
                    stringResource(R.string.cancel),
                    onClick = { confirmingRevert = false },
                    style = InkButtonStyle.Quiet,
                )
            },
        )
    }
}
