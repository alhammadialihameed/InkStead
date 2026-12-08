// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkRadio
import org.inkstead.inkdesign.InkSwitchRow

/**
 * "Choose a speech model" (flow 5, the first model): opened from Transcribe and "Download a model" while no model is on
 * this device. The models that fit, the recommended one chosen; Download on Wi-Fi only on phones; More models (Settings);
 * Not now and "Download 466 MB". A sheet on phones, a dialog on tablets. The download goes on after it closes.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FirstModelSheet(lib: SpeechLibrary, onDismiss: () -> Unit) {
    val phone = LocalConfiguration.current.screenWidthDp < 600
    if (phone) {
        InkBottomSheet(onDismissRequest = onDismiss, modifier = Modifier.testTag("firstModel")) { FirstModelBody(lib, phone, onDismiss) }
    } else {
        InkDialog(onDismissRequest = onDismiss) {
            androidx.compose.material3.Surface(
                color = LocalInkColors.current.surfaceRaised,
                shape = MaterialTheme.shapes.large,
                modifier = Modifier.padding(Spacing.s6).heightIn(max = 640.dp).testTag("firstModel"),
            ) { Column(Modifier.padding(vertical = Spacing.s4)) { FirstModelBody(lib, phone, onDismiss) } }
        }
    }
}

@Composable
private fun FirstModelBody(lib: SpeechLibrary, phone: Boolean, onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val prefs = remember { SpeechPrefs(context) }
    var settings by remember { mutableStateOf(prefs.load()) }
    val ram = remember { deviceRamMb(context) }
    var models by remember { mutableStateOf<List<SpeechModel>?>(null) }
    var chosen by remember { mutableStateOf<String?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    val downloadRecords by SpeechDownloadManager.records.collectAsState()
    val activeRecord = chosen?.let { downloadRecords[it] } ?: downloadRecords.values.firstOrNull { it.kind == SpeechDownloadKind.Speech && (it.isActive || it.isPaused) }
    LaunchedEffect(lib) {
        val list = withContext(Dispatchers.IO) {
            runCatching { lib.refreshSpeechManifest(null) }
            runCatching { lib.speechModels(ram) }.getOrDefault(emptyList())
        }.filter { it.available && it.fits }
        models = list
        chosen = (list.firstOrNull { it.recommended } ?: list.firstOrNull())?.id
    }
    Column(
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.verticalScroll(rememberScrollState()).padding(horizontal = Spacing.s6, vertical = Spacing.s2),
    ) {
        Text(stringResource(R.string.speech_first_title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
        Text(
            stringResource(if (phone) R.string.speech_first_body_phone else R.string.speech_first_body),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
        )
        val list = models
        when {
            list == null -> Text(stringResource(R.string.speech_first_loading), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            list.isEmpty() -> Text(stringResource(R.string.speech_list_unreachable), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
            else -> list.forEach { m ->
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 56.dp)
                        .clickable(role = Role.RadioButton) { chosen = m.id }
                        .semantics(mergeDescendants = true) {}
                        .testTag("firstModel-${m.id}"),
                ) {
                    InkRadio(selected = chosen == m.id, onClick = null)
                    Column(Modifier.weight(1f)) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                            Text(tierLabel(m), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                            if (m.recommended) {
                                Text(
                                    stringResource(R.string.speech_recommended),
                                    style = MaterialTheme.typography.labelSmall,
                                    color = ink.onAccentContainer,
                                    modifier = Modifier
                                        .background(ink.accentContainer, androidx.compose.foundation.shape.RoundedCornerShape(50))
                                        .padding(horizontal = Spacing.s2, vertical = 2.dp),
                                )
                            }
                        }
                        // "466 MB · good for lectures" (the design's words for the three it shows).
                        val size = android.text.format.Formatter.formatShortFileSize(context, m.sizeMb * 1_000_000L)
                        val hint = when {
                            m.tier == SpeechModelTier.English && m.id.startsWith("base") -> stringResource(R.string.speech_hint_english_fast)
                            m.tier == SpeechModelTier.English -> stringResource(R.string.speech_hint_english)
                            m.tier == SpeechModelTier.Accurate -> stringResource(R.string.speech_hint_accurate)
                            else -> null
                        }
                        Text(listOfNotNull(size, hint).joinToString(" · "), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                }
            }
        }
        run {
            InkSwitchRow(
                title = stringResource(R.string.speech_first_wifi),
                checked = settings.wifiOnly,
                onCheckedChange = { on ->
                    settings = settings.copy(wifiOnly = on)
                    prefs.save(settings)
                },
            )
        }
        InkButton(stringResource(R.string.speech_more_models), {
                onDismiss()
                org.inkstead.app.ui.SettingsRequests.open()
            }, style = InkButtonStyle.Quiet)
        if (activeRecord != null && (activeRecord.isActive || activeRecord.isPaused)) {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1), modifier = Modifier.fillMaxWidth()) {
                LinearProgressIndicator(progress = { activeRecord.progress }, color = ink.accent, modifier = Modifier.fillMaxWidth())
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(
                        stringResource(if (activeRecord.isPaused) R.string.speech_download_paused else R.string.speech_downloading_model),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.weight(1f),
                    )
                    if (activeRecord.isActive) {
                        InkButton(
                            stringResource(R.string.speech_pause_download),
                            { SpeechDownloadManager.pause(activeRecord.id, lib) },
                            style = InkButtonStyle.Quiet,
                            modifier = Modifier.testTag("firstModelPause"),
                        )
                    } else if (activeRecord.isPaused) {
                        InkButton(
                            stringResource(R.string.speech_resume_download),
                            {
                                val m = models?.firstOrNull { it.id == activeRecord.id }
                                SpeechDownloadManager.startOrResume(
                                    id = activeRecord.id,
                                    kind = SpeechDownloadKind.Speech,
                                    totalBytes = m?.sizeMb?.times(1_000_000L) ?: activeRecord.total,
                                    lib = lib,
                                    ramMb = ram,
                                ) { ok ->
                                    if (ok) {
                                        val now = prefs.load()
                                        if (now.model.isEmpty()) prefs.save(now.copy(model = activeRecord.id))
                                        SpeechQueue.modelsChanged()
                                    }
                                }
                            },
                            style = InkButtonStyle.Quiet,
                            modifier = Modifier.testTag("firstModelResume"),
                        )
                    }
                }
            }
        }
        message?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.danger) }
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s6, vertical = Spacing.s3),
    ) {
        InkButton(stringResource(R.string.scan_not_now), onDismiss, style = InkButtonStyle.Quiet)
        Spacer(Modifier.weight(1f))
        val pick = models?.firstOrNull { it.id == chosen }
        InkButton(
            pick?.let { stringResource(R.string.speech_first_download, android.text.format.Formatter.formatShortFileSize(context, it.sizeMb * 1_000_000L)) }
                ?: stringResource(R.string.speech_first_download_plain),
            {
                val m = pick ?: return@InkButton
                if (settings.wifiOnly && onMeteredNetwork(context)) {
                    message = uiResources.getString(R.string.speech_wifi_needed)
                    return@InkButton
                }
                // Outlives the sheet: the model is chosen once it is here, and waiting transcripts start.
                SpeechDownloadManager.startOrResume(
                    id = m.id,
                    kind = SpeechDownloadKind.Speech,
                    totalBytes = m.sizeMb * 1_000_000L,
                    lib = lib,
                    ramMb = ram,
                ) { ok ->
                    if (ok) {
                        val now = prefs.load()
                        if (now.model.isEmpty()) prefs.save(now.copy(model = m.id))
                        SpeechQueue.modelsChanged()
                    }
                }
                onDismiss()
            },
            enabled = pick != null,
            modifier = Modifier.testTag("firstModelDownload"),
        )
    }
}
