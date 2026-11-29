// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import android.content.Context
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.speech.ModelDownload
import org.inkstead.app.speech.ModelDownloadState
import org.inkstead.app.speech.SpeechPrefs
import org.inkstead.app.speech.deviceRamMb
import org.inkstead.app.speech.onMeteredNetwork
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/**
 * The local models (AUD-15): answer models and the embedding model for search by meaning, from the
 * signed model list. They are downloaded into the app's data, never part of the app, and loaded into
 * llama.cpp in the core. [chosen] is the answer model "Local model" uses (empty for the default);
 * [onUse] picks one, [onStatus] hears what is loaded after each change.
 */
@Composable
fun LocalModelsGroup(service: AiService, chosen: String, onUse: (String) -> Unit, onStatus: (LocalStatus) -> Unit) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val ram = remember(context) { deviceRamMb(context) * 1024 * 1024 }
    var models by remember { mutableStateOf<List<LocalModel>>(emptyList()) }
    var status by remember { mutableStateOf(LocalStatus()) }
    var downloads by remember { mutableStateOf<Map<String, ModelDownload>>(emptyMap()) }
    var message by remember { mutableStateOf<String?>(null) }

    suspend fun reload(refresh: Boolean) {
        withContext(Dispatchers.IO) {
            if (refresh) runCatching { service.refreshModelList() }
            models = runCatching { service.localModels(ram) }.getOrDefault(emptyList())
            status = runCatching { service.loadLocalModels(ram) }.getOrDefault(LocalStatus())
        }
        onStatus(status)
    }

    fun changed() {
        scope.launch {
            reload(refresh = false)
            if (status.embed != null) withContext(Dispatchers.IO) { runCatching { service.updateIndex() } }
        }
    }

    LaunchedEffect(service) { reload(refresh = true) }
    LaunchedEffect(downloads.isEmpty()) {
        while (downloads.isNotEmpty()) {
            delay(500)
            downloads = withContext(Dispatchers.IO) {
                downloads.mapValues { (id, d) -> runCatching { service.localModelDownload(id) }.getOrNull() ?: d }
            }
        }
    }

    fun download(m: LocalModel) {
        if (SpeechPrefs(context).load().wifiOnly && onMeteredNetwork(context)) {
            message = uiResources.getString(R.string.ai_local_wifi_needed)
            return
        }
        downloads = downloads + (m.id to ModelDownload(m.id, 0, m.size, ModelDownloadState.Downloading, ""))
        scope.launch {
            val result = withContext(Dispatchers.IO) { runCatching { service.downloadLocalModel(m.id, ram) } }
            downloads = downloads - m.id
            result.onFailure { message = it.message }
            changed()
        }
    }

    Text(
        text = stringResource(R.string.ai_local_models),
        style = MaterialTheme.typography.labelMedium,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s6, bottom = Spacing.s2),
    )
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column {
            if (models.isEmpty()) {
                Note(stringResource(R.string.ai_local_no_list))
                InkButton(stringResource(R.string.ai_local_refresh), { scope.launch { reload(refresh = true) } }, style = InkButtonStyle.Quiet, modifier = Modifier.padding(horizontal = Spacing.s2))
            }
            models.forEach { m ->
                val inUse = if (m.isEmbedding) status.embed == m.id else status.chat == m.id
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = Size.hitTarget)
                        .toggleable(
                            value = inUse,
                            role = Role.RadioButton,
                            enabled = !m.isEmbedding && m.installed && status.runtime && chosen != m.id,
                        ) {
                            onUse(m.id)
                            changed()
                        }
                        .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                        .testTag("localModel-${m.id}"),
                ) {
                    Column(Modifier.weight(1f)) {
                        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                m.id,
                                style = MaterialTheme.typography.bodyLarge.copy(fontWeight = if (inUse) FontWeight.SemiBold else FontWeight.Normal),
                                color = ink.onSurface,
                            )
                            if (m.recommended) Text(stringResource(R.string.speech_recommended), style = MaterialTheme.typography.labelSmall, color = ink.accent)
                            if (inUse) Text(stringResource(R.string.ai_local_in_use), style = MaterialTheme.typography.labelSmall, color = ink.accent)
                        }
                        Text(detail(context, m), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                        downloads[m.id]?.let { d ->
                            LinearProgressIndicator(
                                progress = { if (d.total > 0) (d.bytes.toFloat() / d.total).coerceIn(0f, 1f) else 0f },
                                color = ink.accent,
                                modifier = Modifier.fillMaxWidth().padding(top = Spacing.s1),
                            )
                        }
                    }
                    when {
                        downloads.containsKey(m.id) -> InkButton(stringResource(R.string.audio_stop), {
                            scope.launch(Dispatchers.IO) { runCatching { service.stopLocalModelDownload(m.id) } }
                        }, style = InkButtonStyle.Quiet)
                        m.installed -> InkButton(stringResource(R.string.voice_delete), {
                            scope.launch {
                                withContext(Dispatchers.IO) { runCatching { service.deleteLocalModel(m.id) } }
                                if (chosen == m.id) onUse("")
                                changed()
                            }
                        }, style = InkButtonStyle.QuietDanger)
                        m.downloadable -> InkButton(stringResource(R.string.speech_download), { download(m) }, style = InkButtonStyle.Quiet, enabled = m.fits, modifier = Modifier.testTag("localDownload"))
                    }
                }
                HorizontalDivider(color = ink.outline)
            }
            if (!status.runtime) Note(stringResource(R.string.ai_local_no_runtime))
            status.error?.let { Note(it) }
            message?.let { Note(it) }
            Note(stringResource(R.string.ai_local_footer, android.text.format.Formatter.formatShortFileSize(context, ram)))
        }
    }
}

@Composable
private fun Note(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.bodySmall,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
    )
}

private fun detail(context: Context, m: LocalModel): String = buildList {
    add(context.getString(if (m.isEmbedding) R.string.ai_local_vectors else R.string.ai_local_answers))
    if (m.size > 0) add(android.text.format.Formatter.formatShortFileSize(context, m.size))
    if (m.license.isNotEmpty()) add(m.license)
    when {
        m.installed && m.newerVersion != null -> add(context.getString(R.string.speech_update))
        !m.installed && !m.fits -> add(context.getString(R.string.speech_too_big))
    }
}.joinToString(" · ")
