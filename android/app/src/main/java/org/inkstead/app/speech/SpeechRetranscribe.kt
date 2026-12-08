// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.canvas.CvChip
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ui.SettingsRequests
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkRadio

/**
 * Shared dialog for "Re-transcribe with another model or language" (flow 5 `5:voice-retranscribe`,
 * `5:transcript`): used by both notebook recording transcripts and voice notes.
 */
@Composable
fun RetranscribeDialog(
    lib: SpeechLibrary,
    initialModel: String,
    initialLanguage: String,
    onDismiss: () -> Unit,
    onConfirm: (model: String, language: String) -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val ram = remember { deviceRamMb(context) }
    var models by remember { mutableStateOf<List<SpeechModel>>(emptyList()) }
    var chosenModel by remember(initialModel) { mutableStateOf(initialModel) }
    var chosenLang by remember(initialLanguage) { mutableStateOf(initialLanguage.ifEmpty { "auto" }) }

    LaunchedEffect(lib) {
        val list = withContext(Dispatchers.IO) {
            runCatching { lib.speechModels(ram) }.getOrDefault(emptyList())
        }
        models = list
        if (chosenModel.isEmpty()) {
            chosenModel = SpeechLogic.effectiveModel("", list)
        }
    }

    val installed = models.filter { it.installed }

    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.speech_retranscribe_title)) },
        text = {
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier.verticalScroll(rememberScrollState()),
            ) {
                Text(
                    stringResource(R.string.speech_retranscribe_model_label),
                    style = MaterialTheme.typography.titleSmall,
                    color = ink.onSurfaceMuted,
                )
                if (installed.isEmpty()) {
                    Text(
                        stringResource(R.string.speech_retranscribe_no_models),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                    )
                    InkButton(
                        stringResource(R.string.speech_open_settings),
                        {
                            onDismiss()
                            SettingsRequests.open()
                        },
                        style = InkButtonStyle.Quiet,
                    )
                } else {
                    installed.forEach { m ->
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 48.dp)
                                .clickable(role = Role.RadioButton) { chosenModel = m.id }
                                .padding(horizontal = Spacing.s1)
                                .testTag("retranscribeModel-${m.id}"),
                        ) {
                            InkRadio(selected = chosenModel == m.id, onClick = null)
                            Column(Modifier.weight(1f)) {
                                Text(tierLabel(m), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                                Text(m.id, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                            }
                        }
                    }
                }
                HorizontalDivider(color = ink.outline)
                Text(
                    stringResource(R.string.speech_retranscribe_language_label),
                    style = MaterialTheme.typography.titleSmall,
                    color = ink.onSurfaceMuted,
                )
                Row(
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                ) {
                    SpeechSettings.languages.forEach { code ->
                        CvChip(
                            label = languageName(code),
                            selected = chosenLang == code,
                            onClick = { chosenLang = code },
                            modifier = Modifier.testTag("retranscribeLang-$code"),
                        )
                    }
                }
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.speech_retranscribe_action),
                { onConfirm(chosenModel, chosenLang) },
                enabled = installed.isNotEmpty() || chosenModel.isNotEmpty(),
                modifier = Modifier.testTag("retranscribeConfirm"),
            )
        },
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
        },
    )
}
