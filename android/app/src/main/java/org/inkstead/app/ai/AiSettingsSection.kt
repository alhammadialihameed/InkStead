// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.canvas.CvChip
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

/**
 * Settings › Speech and AI (AUD-15, AUD-16, AUD-17, AUD-20): the engine, the connection with its
 * key in the Keystore, consent, summaries, questions, the notes that never leave the device and
 * the AI log. The values sync through the library; the key stays on this device.
 */
@Composable
fun AiSettingsSection(service: AiService?) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    if (service == null) {
        if (org.inkstead.app.editor.InkRepository.sharedOrNull() == null && AiBridge.support != null) {
            Group(stringResource(R.string.ai_speech_and_ai)) {
                Footer(stringResource(R.string.ai_open_library))
            }
        }
        return
    }
    val keys = remember(context) { AiKeyStore(context) }
    val managedOff = remember(context) { AiManaged.externalDisabled(context) }
    LaunchedEffect(service, managedOff) { service.setExternalAllowed(!managedOff) }
    var config by remember { mutableStateOf(runCatching { service.engineConfig(null) }.getOrDefault(EngineConfig())) }
    var values by remember { mutableStateOf(runCatching { service.settings }.getOrDefault(AiValues())) }
    var rules by remember { mutableStateOf(runCatching { service.excludeRules }.getOrDefault(ExcludeRules())) }
    val adapters = remember { runCatching { service.adapters() }.getOrDefault(emptyList()) }
    var showsLog by remember { mutableStateOf(false) }
    var localStatus by remember { mutableStateOf(LocalStatus()) }
    val localAvailable = service.localAvailable || (localStatus.runtime && localStatus.chat != null)

    fun saveConfig(next: EngineConfig) {
        config = next
        runCatching { service.setEngineConfig(null, next) }
    }

    fun saveValues(next: AiValues) {
        values = next
        runCatching { service.setSettings(next) }
    }

    Group(stringResource(R.string.ai_speech_and_ai)) {
        if (managedOff) {
            Column(Modifier.padding(Spacing.s3)) { AiBanner(BannerTone.Info, stringResource(R.string.ai_managed_off)) }
        }
        val kinds = listOf(EngineKind.Off, EngineKind.Local, EngineKind.OwnKey, EngineKind.OwnServer)
            .filter { !managedOff || !it.isExternal || config.engine == it }
        Choices(R.string.ai_language_model, kinds.map { it.key to engineTitle(it) }, config.engine.key) { key ->
            val kind = EngineKind.of(key)
            saveConfig(
                if (kind.isExternal && !config.engine.isExternal) {
                    runCatching { service.engineConfig(null) }.getOrDefault(config).copy(engine = kind)
                } else {
                    config.copy(engine = kind)
                },
            )
        }
        Footer(
            stringResource(
                when (config.engine) {
                    EngineKind.Off -> R.string.ai_off_hint
                    EngineKind.Local -> if (localAvailable) R.string.ai_local_hint else R.string.ai_local_unavailable
                    EngineKind.System -> R.string.ai_system_hint
                    EngineKind.OwnKey -> R.string.ai_own_key_hint
                    EngineKind.OwnServer -> R.string.ai_own_server_hint
                },
            ),
        )
        Footer(stringResource(R.string.ai_engine_footer))
    }
    LocalModelsGroup(
        service,
        chosen = if (config.engine == EngineKind.Local) config.model else "",
        onUse = { id -> saveConfig(config.copy(engine = EngineKind.Local, model = id)) },
        onStatus = { localStatus = it },
    )

    if (config.engine.isExternal) {
        ConnectionGroup(service, keys, config, adapters, ::saveConfig)
        Group(stringResource(R.string.ai_consent_external)) {
            Choices(
                R.string.ai_consent_external,
                listOf(
                    ConsentMode.Request.name to stringResource(R.string.ai_consent_request),
                    ConsentMode.Session.name to stringResource(R.string.ai_consent_session),
                    ConsentMode.Note.name to stringResource(R.string.ai_consent_note),
                ),
                values.consent.name,
            ) { saveValues(values.copy(consent = ConsentMode.valueOf(it))) }
            Footer(stringResource(R.string.ai_session_footer))
        }
    }

    if (config.engine == EngineKind.Off) return

    Group(stringResource(R.string.ai_summaries)) {
        Choices(R.string.ai_default_format, SummaryFormat.entries.map { it.name to formatTitle(it) }, values.summaryFormat.name) {
            saveValues(values.copy(summaryFormat = SummaryFormat.valueOf(it)))
        }
        Choices(
            R.string.ai_summary_language,
            listOf(
                "source" to stringResource(R.string.ai_same_as_source),
                "en" to stringResource(R.string.ai_english),
                "nl" to stringResource(R.string.ai_dutch),
                "ar" to stringResource(R.string.ai_arabic),
            ),
            values.summaryLanguage,
        ) { saveValues(values.copy(summaryLanguage = it)) }
        Toggle(R.string.ai_show_refs, values.showSourceRefs) { saveValues(values.copy(showSourceRefs = it)) }
    }

    Group(stringResource(R.string.ai_questions)) {
        Choices(R.string.ai_default_scope, AskScope.entries.map { it.name to scopeTitle(it) }, values.askScope.name) {
            saveValues(values.copy(askScope = AskScope.valueOf(it)))
        }
        Choices(R.string.ai_passages_per_question, listOf(4, 8, 12, 16).map { it.toString() to it.toString() }, values.askChunks.toString()) {
            saveValues(values.copy(askChunks = it.toInt()))
        }
        Toggle(R.string.ai_save_chats, values.saveChats) { saveValues(values.copy(saveChats = it)) }
        Footer(stringResource(R.string.ai_saved_chats_footer))
    }

    Group(stringResource(R.string.ai_privacy)) {
        var tags by remember { mutableStateOf(rules.tags.joinToString(", ") { "#$it" }) }
        var folders by remember { mutableStateOf(rules.folders.joinToString(", ")) }
        Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Text(stringResource(R.string.ai_never_send), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            OutlinedTextField(
                value = tags,
                onValueChange = {
                    tags = it
                    rules = rules.copy(tags = AiLogic.parseTags(it))
                    runCatching { service.setExcludeRules(rules) }
                },
                label = { Text(stringResource(R.string.ai_tags_hint)) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth().testTag("aiExcludeTags"),
            )
            OutlinedTextField(
                value = folders,
                onValueChange = {
                    folders = it
                    rules = rules.copy(folders = AiLogic.parseFolders(it))
                    runCatching { service.setExcludeRules(rules) }
                },
                label = { Text(stringResource(R.string.ai_folders)) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth().testTag("aiExcludeFolders"),
            )
        }
        Toggle(R.string.ai_private_local, values.privateLocal) { saveValues(values.copy(privateLocal = it)) }
        Footer(stringResource(R.string.ai_never_send_footer))
    }

    Group(stringResource(R.string.ai_log)) {
        Toggle(R.string.ai_store_content, values.logContent) { saveValues(values.copy(logContent = it)) }
        Choices(
            R.string.ai_keep_log,
            listOf(
                "30" to stringResource(R.string.ai_30_days),
                "90" to stringResource(R.string.ai_90_days),
                "365" to stringResource(R.string.ai_one_year),
            ),
            values.logDays.toString(),
        ) { saveValues(values.copy(logDays = it.toInt())) }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Size.hitTarget)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        ) {
            Text(stringResource(R.string.ai_log), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
            OutlinedButton(onClick = { showsLog = true }, modifier = Modifier.testTag("aiOpenLog")) { Text(stringResource(R.string.ai_open_log)) }
        }
        Footer(stringResource(R.string.ai_log_footer))
    }

    if (showsLog) AiLogDialog(service, onDismiss = { showsLog = false })
}

@Composable
private fun ConnectionGroup(
    service: AiService,
    keys: AiKeyStore,
    config: EngineConfig,
    adapters: List<AdapterInfo>,
    save: (EngineConfig) -> Unit,
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val keyId = remember(config.baseUrl, config.name) { runCatching { service.keyId(config) }.getOrDefault("") }
    var key by remember(keyId) { mutableStateOf("") }
    var hasKey by remember(keyId) { mutableStateOf(keyId.isNotEmpty() && keys.hasKey(keyId)) }
    var result by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
    var testing by remember { mutableStateOf(false) }

    Group(stringResource(R.string.ai_connection)) {
        Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            OutlinedTextField(
                value = config.name,
                onValueChange = { save(config.copy(name = it)) },
                label = { Text(stringResource(R.string.ai_connection_name)) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth().testTag("aiName"),
            )
            OutlinedTextField(
                value = config.baseUrl,
                onValueChange = { save(config.copy(baseUrl = it.trim())) },
                label = { Text(stringResource(R.string.ai_base_url)) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                modifier = Modifier.fillMaxWidth().testTag("aiBaseUrl"),
            )
            if (config.baseUrl.startsWith("http://")) {
                Text(stringResource(R.string.ai_http_footer), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            OutlinedTextField(
                value = config.model,
                onValueChange = { save(config.copy(model = it.trim())) },
                label = { Text(stringResource(R.string.ai_model_name)) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth().testTag("aiModel"),
            )
        }
        if (adapters.isNotEmpty()) {
            Choices(R.string.ai_protocol, adapters.map { (if (it.name == "openai-compatible") "" else it.name) to it.label }, config.adapter) {
                save(config.copy(adapter = it))
            }
        }
        Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            OutlinedTextField(
                value = key,
                onValueChange = { key = it },
                label = { Text(stringResource(if (hasKey) R.string.ai_key_saved else R.string.ai_api_key)) },
                singleLine = true,
                visualTransformation = PasswordVisualTransformation(),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                modifier = Modifier.fillMaxWidth().testTag("aiKey"),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Button(
                    onClick = {
                        keys.setKey(keyId, key.trim())
                        hasKey = key.isNotBlank()
                        key = ""
                    },
                    enabled = keyId.isNotEmpty() && key.isNotBlank(),
                    colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                ) { Text(stringResource(R.string.ai_save_key)) }
                if (hasKey) {
                    OutlinedButton(onClick = {
                        keys.setKey(keyId, null)
                        hasKey = false
                    }) { Text(stringResource(R.string.ai_remove_key)) }
                }
            }
            Text(stringResource(R.string.ai_key_footer_device), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        HorizontalDivider(color = ink.outline)
        Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            OutlinedButton(
                onClick = {
                    testing = true
                    result = null
                    scope.launch {
                        val k = key.trim().ifEmpty { keys.key(keyId) }
                        result = withContext(Dispatchers.IO) {
                            runCatching { service.testConnection(config, k) }
                        }.fold(
                            { true to context.getString(R.string.ai_engine_answered, it) },
                            { false to aiFailureText(context, it) },
                        )
                        testing = false
                    }
                },
                enabled = !testing && config.baseUrl.isNotBlank(),
                modifier = Modifier.testTag("aiTest"),
            ) { Text(stringResource(R.string.ai_test_connection)) }
            result?.let { (ok, text) -> AiBanner(if (ok) BannerTone.Info else BannerTone.Danger, text) }
            Text(stringResource(R.string.ai_test_footer), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

/** The AI log (AUD-20): every request to an external engine on this device, newest first. */
@Composable
fun AiLogDialog(service: AiService, onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var entries by remember { mutableStateOf<List<LogEntry>?>(null) }
    var confirmClear by remember { mutableStateOf(false) }
    LaunchedEffect(service) {
        entries = withContext(Dispatchers.IO) { runCatching { service.logEntries().sortedByDescending { it.timeMs } }.getOrDefault(emptyList()) }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = ink.surfaceRaised,
        title = { Text(stringResource(R.string.ai_log)) },
        text = {
            val list = entries.orEmpty()
            if (list.isEmpty()) {
                Text(stringResource(R.string.ai_log_empty), color = ink.onSurfaceMuted)
            } else {
                LazyColumn(Modifier.heightIn(max = 480.dp).testTag("aiLog")) {
                    items(list) { e -> LogRow(e) }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.ai_close)) } },
        dismissButton = {
            TextButton(onClick = { confirmClear = true }, enabled = !entries.isNullOrEmpty()) {
                Text(stringResource(R.string.ai_clear_log), color = ink.danger)
            }
        },
    )
    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            containerColor = ink.surfaceRaised,
            title = { Text(stringResource(R.string.ai_clear_log_q)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmClear = false
                    scope.launch {
                        withContext(Dispatchers.IO) { runCatching { service.clearLog() } }
                        entries = emptyList()
                    }
                }) { Text(stringResource(R.string.ai_clear_log), color = ink.danger) }
            },
            dismissButton = { TextButton(onClick = { confirmClear = false }) { Text(stringResource(R.string.ai_cancel)) } },
        )
    }
}

@Composable
private fun LogRow(e: LogEntry) {
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    Column(
        Modifier
            .fillMaxWidth()
            .toggleable(value = open, role = Role.Button, onValueChange = { open = it })
            .padding(vertical = Spacing.s2),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(e.connection, style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
            Text(
                when {
                    e.isComplete -> e.status
                    e.status == "stopped" -> stringResource(R.string.ai_stopped)
                    e.status == "incomplete" -> stringResource(R.string.ai_incomplete)
                    else -> stringResource(R.string.ai_error_status, e.status)
                },
                style = MaterialTheme.typography.labelMedium,
                color = if (e.isComplete) ink.onSurfaceMuted else ink.danger,
            )
        }
        val details = buildList {
            add(java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.MEDIUM, java.text.DateFormat.SHORT).format(java.util.Date(e.timeMs)))
            add(e.feature)
            e.tokensIn?.let { add(stringResource(R.string.ai_tokens_sent, it)) }
            e.tokensOut?.let { add(stringResource(R.string.ai_received, it)) }
            e.audioSeconds?.let { add(stringResource(R.string.ai_audio_seconds, it)) }
        }
        Text(details.joinToString(" · "), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        if (open) {
            Text(e.url, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            e.sources.forEach { Text(AiLogic.stem(it), style = MaterialTheme.typography.bodySmall, color = ink.onSurface) }
            e.content?.let {
                Text(stringResource(R.string.ai_sent_text), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(top = Spacing.s2))
                Text(it, style = MaterialTheme.typography.bodySmall, color = ink.onSurface)
            }
        }
        HorizontalDivider(color = ink.outline, modifier = Modifier.padding(top = Spacing.s2))
    }
}

@Composable
private fun Group(title: String, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Text(
        text = title,
        style = MaterialTheme.typography.labelMedium,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s6, bottom = Spacing.s2),
    )
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun Footer(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.bodySmall,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
    )
}

@Composable
private fun Toggle(label: Int, value: Boolean, onChange: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .toggleable(value = value, role = Role.Switch, onValueChange = onChange)
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
            .testTag("aiSetting-$label"),
    ) {
        Text(stringResource(label), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        Switch(checked = value, onCheckedChange = null, colors = SwitchDefaults.colors(checkedTrackColor = ink.accent, checkedThumbColor = ink.onAccent))
    }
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
