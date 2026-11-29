// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import android.app.ActivityManager
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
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
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.canvas.CvChip
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkSwitchRow
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

/** "Nederlands", "English" in the UI language; "Detect per passage" for `auto` (owner-kept rows, flow 5: the core finds the language of each passage). */
@Composable
fun languageName(code: String): String {
    val ui = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
    return if (code == "auto" || code.isEmpty()) stringResource(R.string.speech_language_per_passage)
    else java.util.Locale.forLanguageTag(code).getDisplayLanguage(ui).replaceFirstChar { it.titlecase(ui) }
}

/** This device's memory in MB, for the model list. */
fun deviceRamMb(context: Context): Long {
    val info = ActivityManager.MemoryInfo()
    context.getSystemService(ActivityManager::class.java)?.getMemoryInfo(info)
    return info.totalMem / (1024 * 1024)
}

internal fun onMeteredNetwork(context: Context): Boolean {
    val cm = context.getSystemService(ConnectivityManager::class.java) ?: return false
    val caps = cm.getNetworkCapabilities(cm.activeNetwork) ?: return false
    return !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
}

/**
 * Settings for voice notes and transcription (AUD-07 to AUD-09): record by, when to transcribe,
 * language, translate, vocabulary, transcript times and paragraphs, and the speech models with
 * download, progress, stop and delete. Without the native core's speech API only the device
 * settings show.
 */
@Composable
fun SpeechSettingsSection(lib: SpeechLibrary?) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val prefs = remember(context) { SpeechPrefs(context) }
    var s by remember { mutableStateOf(prefs.load()) }
    fun set(next: SpeechSettings) {
        s = next
        prefs.save(next)
    }

    Group(stringResource(R.string.speech_settings_voice)) {
        Choices(
            R.string.speech_set_record,
            listOf(RecordMode.Hold.key to stringResource(R.string.speech_record_hold), RecordMode.Tap.key to stringResource(R.string.speech_record_tap)),
            s.recordMode.key,
        ) { set(s.copy(recordMode = RecordMode.of(it))) }
        Toggle(R.string.speech_set_live, s.liveTranscript) { set(s.copy(liveTranscript = it)) }
        Note(stringResource(R.string.speech_voice_footer))
    }
    Group(stringResource(R.string.speech_settings_transcription)) {
        // R2: Ask (a snackbar offers Transcribe), Always or Never; "While charging" belongs to Always.
        Choices(
            R.string.speech_set_after_stop,
            listOf(
                AfterStop.Ask.key to stringResource(R.string.speech_after_ask),
                AfterStop.Always.key to stringResource(R.string.speech_after_always),
                AfterStop.Never.key to stringResource(R.string.speech_after_never),
            ),
            s.afterStop.key,
        ) { set(s.copy(afterStop = AfterStop.of(it) ?: AfterStop.Ask)) }
        if (s.afterStop == AfterStop.Always) {
            Toggle(R.string.speech_set_while_charging, s.whileCharging) { set(s.copy(whileCharging = it)) }
        }
        Choices(R.string.speech_set_language, SpeechSettings.languages.map { it to languageName(it) }, s.language) { set(s.copy(language = it)) }
        Toggle(R.string.speech_set_translate, s.translate) { set(s.copy(translate = it)) }
        Toggle(R.string.speech_set_vocabulary, s.vocabulary) { set(s.copy(vocabulary = it)) }
        Toggle(R.string.speech_set_times, s.showTimes) { set(s.copy(showTimes = it)) }
        Choices(R.string.speech_set_pause, SpeechSettings.pauses.map { it.toString() to stringResource(R.string.audio_seconds_short, it) }, s.pauseS.toString()) {
            set(s.copy(pauseS = it.toInt()))
        }
        Note(stringResource(R.string.speech_transcription_footer))
    }
    if (lib == null) return
    val ram = remember { deviceRamMb(context) }
    var models by remember { mutableStateOf<List<SpeechModel>>(emptyList()) }
    var downloads by remember { mutableStateOf<Map<String, ModelDownload>>(emptyMap()) }
    var message by remember { mutableStateOf<String?>(null) }
    suspend fun reload() {
        models = withContext(Dispatchers.IO) { runCatching { lib.speechModels(ram) }.getOrDefault(emptyList()) }
    }
    LaunchedEffect(lib) {
        withContext(Dispatchers.IO) { runCatching { lib.refreshSpeechManifest(null) } }
        reload()
    }
    LaunchedEffect(downloads.isEmpty()) {
        while (downloads.isNotEmpty()) {
            delay(500)
            downloads = withContext(Dispatchers.IO) { downloads.mapValues { (id, d) -> runCatching { lib.speechModelDownload(id) }.getOrNull() ?: d } }
        }
    }
    // Without the model list the core can only say it is missing, so the list is asked for
    // again to tell a list that is not online yet from a device that is offline.
    suspend fun downloadFailure(e: Throwable): String {
        if (!SpeechErrors.isMissingList(e.message)) return SpeechErrors.clean(e.message)
        val again = withContext(Dispatchers.IO) { runCatching { lib.refreshSpeechManifest(null) } }
        return when (SpeechErrors.modelList(again.exceptionOrNull()?.message)) {
            SpeechErrors.ModelList.NotOnline -> uiResources.getString(R.string.speech_list_not_online)
            SpeechErrors.ModelList.Unreachable -> uiResources.getString(R.string.speech_list_unreachable)
        }
    }
    fun download(m: SpeechModel) {
        if (s.wifiOnly && onMeteredNetwork(context)) {
            message = uiResources.getString(R.string.speech_wifi_needed)
            return
        }
        downloads = downloads + (m.id to ModelDownload(m.id, 0, m.sizeMb * 1_000_000L, ModelDownloadState.Downloading, ""))
        scope.launch {
            val result = withContext(Dispatchers.IO) { runCatching { lib.downloadSpeechModel(m.id, ram, null) } }
            downloads = downloads - m.id
            result.onFailure { message = downloadFailure(it) }
            reload()
            if (models.any { it.id == m.id && it.installed }) {
                if (s.model.isEmpty()) set(s.copy(model = m.id))
                SpeechQueue.modelsChanged()
            }
        }
    }
    Group(stringResource(R.string.speech_settings_models)) {
        val chosen = SpeechLogic.effectiveModel(s.model, models)
        models.forEach { m ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = Size.hitTarget)
                    .toggleable(value = chosen == m.id, role = Role.RadioButton, enabled = m.installed) { set(s.copy(model = m.id)) }
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                    .testTag("speechModel-${m.id}"),
            ) {
                Column(Modifier.weight(1f)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
                        Text(tierLabel(m), style = MaterialTheme.typography.bodyLarge.copy(fontWeight = if (chosen == m.id) FontWeight.SemiBold else FontWeight.Normal), color = ink.onSurface)
                        if (m.recommended) Text(stringResource(R.string.speech_recommended), style = MaterialTheme.typography.labelSmall, color = ink.accent)
                    }
                    Text(detail(context, m), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    downloads[m.id]?.let { d ->
                        LinearProgressIndicator(progress = { if (d.total > 0) (d.bytes.toFloat() / d.total).coerceIn(0f, 1f) else 0f }, color = ink.accent, modifier = Modifier.fillMaxWidth().padding(top = Spacing.s1))
                    }
                }
                when {
                    downloads.containsKey(m.id) -> InkButton(stringResource(R.string.audio_stop), { scope.launch(Dispatchers.IO) { runCatching { lib.stopSpeechModelDownload(m.id) } } }, style = InkButtonStyle.Quiet)
                    m.installed -> InkButton(stringResource(R.string.voice_delete), {
                        scope.launch {
                            withContext(Dispatchers.IO) { runCatching { lib.deleteSpeechModel(m.id) } }
                            if (s.model == m.id) set(s.copy(model = ""))
                            reload()
                        }
                    }, style = InkButtonStyle.QuietDanger)
                    else -> InkButton(stringResource(R.string.speech_download), { download(m) }, style = InkButtonStyle.Quiet, enabled = m.fits, modifier = Modifier.testTag("speechDownload"))
                }
            }
            HorizontalDivider(color = ink.outline)
        }
        Toggle(R.string.speech_set_wifi, s.wifiOnly) { set(s.copy(wifiOnly = it)) }
        message?.let { Note(it) }
        Note(stringResource(R.string.speech_models_footer))
    }
    var speakerModels by remember { mutableStateOf<List<SpeakerModel>>(emptyList()) }
    suspend fun reloadSpeakers() {
        speakerModels = withContext(Dispatchers.IO) { runCatching { lib.speakerModels() }.getOrDefault(emptyList()) }
    }
    LaunchedEffect(lib, models) { reloadSpeakers() }
    fun downloadSpeaker(m: SpeakerModel) {
        if (s.wifiOnly && onMeteredNetwork(context)) {
            message = uiResources.getString(R.string.speech_wifi_needed)
            return
        }
        downloads = downloads + (m.id to ModelDownload(m.id, 0, m.downloadBytes, ModelDownloadState.Downloading, ""))
        scope.launch {
            val result = withContext(Dispatchers.IO) { runCatching { lib.downloadSpeakerModel(m.id, null) } }
            downloads = downloads - m.id
            result.onFailure { message = downloadFailure(it) }
            reloadSpeakers()
        }
    }
    Group(stringResource(R.string.speech_settings_speakers)) {
        val installed = speakerModels.any { it.installed }
        Toggle(R.string.speech_set_speakers, s.speakers && installed, enabled = installed) { set(s.copy(speakers = it)) }
        speakerModels.forEach { m ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = Size.hitTarget)
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                    .testTag("speakerModel-${m.id}"),
            ) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.speech_speaker_model), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                    Text(speakerDetail(context, m), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    downloads[m.id]?.let { d ->
                        LinearProgressIndicator(progress = { if (d.total > 0) (d.bytes.toFloat() / d.total).coerceIn(0f, 1f) else 0f }, color = ink.accent, modifier = Modifier.fillMaxWidth().padding(top = Spacing.s1))
                    }
                }
                when {
                    downloads.containsKey(m.id) -> InkButton(stringResource(R.string.audio_stop), { scope.launch(Dispatchers.IO) { runCatching { lib.stopSpeechModelDownload(m.id) } } }, style = InkButtonStyle.Quiet)
                    m.installed -> InkButton(stringResource(R.string.voice_delete), {
                        scope.launch {
                            withContext(Dispatchers.IO) { runCatching { lib.deleteSpeakerModel(m.id) } }
                            reloadSpeakers()
                            if (speakerModels.none { it.installed }) set(s.copy(speakers = false))
                        }
                    }, style = InkButtonStyle.QuietDanger)
                    else -> InkButton(stringResource(R.string.speech_download), { downloadSpeaker(m) }, style = InkButtonStyle.Quiet, enabled = m.available, modifier = Modifier.testTag("speakerDownload"))
                }
            }
            HorizontalDivider(color = ink.outline)
        }
        if (speakerModels.isEmpty()) Note(stringResource(R.string.speech_speakers_none))
        Note(stringResource(R.string.speech_speakers_footer))
    }
    // AUD-18: the math model that reads handwritten formulas on this device (F-Droid build too).
    var mathModels by remember { mutableStateOf<List<SpeakerModel>>(emptyList()) }
    suspend fun reloadMath() {
        mathModels = withContext(Dispatchers.IO) { runCatching { lib.mathModels() }.getOrDefault(emptyList()) }
    }
    LaunchedEffect(lib, models) { reloadMath() }
    fun downloadMath(m: SpeakerModel) {
        if (s.wifiOnly && onMeteredNetwork(context)) {
            message = uiResources.getString(R.string.speech_wifi_needed)
            return
        }
        downloads = downloads + (m.id to ModelDownload(m.id, 0, m.downloadBytes, ModelDownloadState.Downloading, ""))
        scope.launch {
            val result = withContext(Dispatchers.IO) { runCatching { lib.downloadMathModel(m.id, null) } }
            downloads = downloads - m.id
            result.onFailure { message = downloadFailure(it) }
            reloadMath()
        }
    }
    Group(stringResource(R.string.speech_settings_math)) {
        mathModels.forEach { m ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = Size.hitTarget)
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                    .testTag("mathModel-${m.id}"),
            ) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.speech_math_model), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                    Text(speakerDetail(context, m), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    downloads[m.id]?.let { d ->
                        LinearProgressIndicator(progress = { if (d.total > 0) (d.bytes.toFloat() / d.total).coerceIn(0f, 1f) else 0f }, color = ink.accent, modifier = Modifier.fillMaxWidth().padding(top = Spacing.s1))
                    }
                }
                when {
                    downloads.containsKey(m.id) -> InkButton(stringResource(R.string.audio_stop), { scope.launch(Dispatchers.IO) { runCatching { lib.stopSpeechModelDownload(m.id) } } }, style = InkButtonStyle.Quiet)
                    m.installed -> InkButton(stringResource(R.string.voice_delete), {
                        scope.launch {
                            withContext(Dispatchers.IO) { runCatching { lib.deleteMathModel(m.id) } }
                            reloadMath()
                        }
                    }, style = InkButtonStyle.QuietDanger)
                    else -> InkButton(stringResource(R.string.speech_download), { downloadMath(m) }, style = InkButtonStyle.Quiet, enabled = m.available, modifier = Modifier.testTag("mathDownload"))
                }
            }
            HorizontalDivider(color = ink.outline)
        }
        if (mathModels.isEmpty()) Note(stringResource(R.string.speech_math_none))
        Note(stringResource(R.string.speech_math_footer))
    }
}

private fun speakerDetail(context: Context, m: SpeakerModel): String = buildList {
    add(m.id)
    if (m.downloadBytes > 0) add(android.text.format.Formatter.formatShortFileSize(context, m.downloadBytes))
    if (m.installed) {
        add(context.getString(R.string.speech_downloaded))
        if (m.newerVersion != null) add(context.getString(R.string.speech_update))
    }
    if (m.license.isNotEmpty()) add(m.license)
}.joinToString(" · ")

@Composable
internal fun tierLabel(m: SpeechModel): String = stringResource(
    when (m.tier) {
        SpeechModelTier.VeryFast -> R.string.speech_tier_very_fast
        SpeechModelTier.Fast -> R.string.speech_tier_fast
        SpeechModelTier.Standard -> R.string.speech_tier_standard
        SpeechModelTier.Accurate -> R.string.speech_tier_accurate
        SpeechModelTier.VeryAccurate -> R.string.speech_tier_very_accurate
        SpeechModelTier.English -> if (m.id.startsWith("base")) R.string.speech_tier_english_fast else R.string.speech_tier_english
    },
)

private fun detail(context: Context, m: SpeechModel): String = buildList {
    add(m.id)
    add(android.text.format.Formatter.formatShortFileSize(context, m.sizeMb * 1_000_000L))
    when {
        m.installed -> {
            add(context.getString(R.string.speech_downloaded))
            if (m.newerVersion != null) add(context.getString(R.string.speech_update))
            if (m.unused) add(context.getString(R.string.speech_unused))
        }
        !m.fits -> add(context.getString(R.string.speech_too_big))
    }
}.joinToString(" · ")

@Composable
private fun Group(title: String, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    // Flow 8: where these settings live.
    org.inkstead.app.ui.SettingsSectionHeader(title, org.inkstead.app.ui.SettingScope.ThisDevice)
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun Note(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.bodySmall,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
    )
}

@Composable
private fun Toggle(label: Int, value: Boolean, enabled: Boolean = true, onChange: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    InkSwitchRow(
        title = stringResource(label),
        checked = value,
        onCheckedChange = onChange,
        enabled = enabled,
        modifier = Modifier.testTag("speechSetting-$label"),
    )
    HorizontalDivider(color = ink.outline)
}

@Composable
private fun Choices(label: Int, options: List<Pair<String, String>>, selected: String, onPick: (String) -> Unit) {
    val ink = LocalInkColors.current
    Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2)) {
        Text(stringResource(label), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(top = Spacing.s2).horizontalScroll(rememberScrollState()),
        ) {
            options.forEach { (value, text) -> CvChip(text, value == selected, { onPick(value) }) }
        }
    }
    HorizontalDivider(color = ink.outline, modifier = Modifier.padding(top = 2.dp))
}
