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
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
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
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.ai.AiSettingsCard
import org.inkstead.app.lumen.ai.lumenAiOn
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkPasswordField
import org.inkstead.inkdesign.InkSwitchRow
import org.inkstead.inkdesign.InkTextField
import org.inkstead.inkdesign.lumenCard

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
    val saved = remember(service) { VerifiedSettings { service.readPrivacy() } }
    val current = saved.value
    if (current == null) {
        Group(stringResource(R.string.ai_privacy)) { PrivacyRetry(saved::retry) }
        return
    }
    var draft by remember(service) { mutableStateOf<EngineConfig?>(null) }
    val config = draft ?: current.config
    val values = current.values
    if (saved.failed) {
        InkAlertDialog(
            onDismissRequest = saved::dismiss,
            title = { Text(stringResource(R.string.privacy_failed)) },
            confirmButton = { InkButton(stringResource(R.string.library_retry), saved::retry) },
            dismissButton = { InkButton(stringResource(R.string.ai_cancel), saved::dismiss) },
        )
    }
    val adapters = remember { runCatching { service.adapters() }.getOrDefault(emptyList()) }
    var showsLog by remember { mutableStateOf(false) }
    var localStatus by remember { mutableStateOf(LocalStatus()) }
    val localAvailable = service.localAvailable || (localStatus.runtime && localStatus.chat != null)

    fun saveConfig(next: EngineConfig) {
        draft = next.takeIf { it.engine.isExternal }
        if (draft == null) saved.write { service.setEngineConfig(null, next) }
    }

    fun saveValues(next: AiValues) {
        saved.write { service.setSettings(next) }
    }

    // The AI features switch comes first (AUD-22; Ali 2026-11-27, S1–S6).
    AiFeaturesGroup(service, current.config.engine)
    Group(stringResource(R.string.ai_speech_and_ai)) {
        if (managedOff) {
            Column(Modifier.padding(Spacing.s3)) { AiBanner(BannerTone.Info, stringResource(R.string.ai_managed_off)) }
        }
        // "System model" only where the system has one (R14). Android has none (no Gemini Nano: the app carries no
        // Google code, PLT-03), so it shows only while another device's choice is synced in, so the list never shows
        // nothing chosen.
        val kinds = listOf(EngineKind.Off, EngineKind.Local, EngineKind.System, EngineKind.OwnKey, EngineKind.OwnServer)
            .filter { it != EngineKind.System || config.engine == it }
            .filter { !managedOff || !it.isExternal || config.engine == it }
        if (draft != null) Footer(stringResource(R.string.privacy_draft))
        Choices(R.string.ai_language_model, kinds.map { it.key to engineTitle(it) }, config.engine.key) { key ->
            val kind = EngineKind.of(key)
            saveConfig(current.config.copy(engine = kind))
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
        if (draft != null) {
            SaveDraft({
                draft = null
                saved.write { service.setEngineConfig(null, config) }
            }, { draft = null })
        }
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
        PrivacyFields(current.rules) { next -> saved.write { service.setExcludeRules(next) } }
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
            InkButton(stringResource(R.string.ai_open_log), { showsLog = true }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("aiOpenLog"))
        }
        Footer(stringResource(R.string.ai_log_footer))
    }

    if (showsLog) AiLogDialog(service, onDismiss = { showsLog = false })
}

internal class VerifiedSettings<T : Any>(private val read: () -> T) {
    var value by mutableStateOf(runCatching(read).getOrNull())
        private set
    private var pending by mutableStateOf<(() -> Unit)?>(null)
    val failed get() = pending != null

    fun write(save: () -> Unit) {
        pending = null
        if (runCatching(save).isFailure) {
            pending = save
            return
        }
        // Core normalizes exclusions and connection settings. Only show its stored values.
        value = runCatching(read).getOrNull()
    }

    fun retry() = write(pending ?: {})
    fun dismiss() { pending = null }
}

internal data class Privacy(val config: EngineConfig, val values: AiValues, val rules: ExcludeRules)

// A malformed synced object can make the infallible assistant getters return defaults.
// Compare only the stored privacy fields with the core's interpretation, without logging values.
internal fun verifyStoredPrivacy(rawValues: String?, rawRules: String?, values: AiValues, rules: ExcludeRules) {
    rawValues?.let {
        val stored = org.json.JSONObject(it)
        fun matches(key: String, actual: Any) {
            check(!stored.has(key) || stored.get(key) == actual)
        }
        matches("consent", values.consent.name.lowercase())
        matches("privateLocal", values.privateLocal)
        matches("saveChats", values.saveChats)
        matches("logContent", values.logContent)
        matches("logDays", values.logDays)
    }
    rawRules?.let {
        val stored = org.json.JSONObject(it)
        fun matches(key: String, actual: List<String>) {
            if (!stored.has(key)) return
            val list = stored.getJSONArray(key)
            check(list.length() == actual.size && actual.indices.all { i -> list.get(i) == actual[i] })
        }
        matches("tags", rules.tags)
        matches("folders", rules.folders)
    }
}

internal fun AiService.readPrivacy(): Privacy {
    aiState
    return Privacy(engineConfig(null), settings, excludeRules)
}

@Composable
internal fun PrivacyRetry(retry: () -> Unit) {
    AiBanner(BannerTone.Danger, stringResource(R.string.privacy_unavailable))
    InkButton(stringResource(R.string.library_retry), retry, modifier = Modifier.testTag("privacyRetry"))
}

@Composable
private fun SaveDraft(save: () -> Unit, cancel: () -> Unit) {
    Column(Modifier.padding(Spacing.s3)) {
        Footer(stringResource(R.string.privacy_draft))
        InkButton(stringResource(R.string.save), save)
        InkButton(stringResource(R.string.ai_cancel), cancel, style = InkButtonStyle.Quiet)
    }
}

@Composable
internal fun PrivacyFields(rules: ExcludeRules, save: (ExcludeRules) -> Unit) {
    val ink = LocalInkColors.current
    androidx.compose.runtime.key(rules) {
        val savedTags = rules.tags.joinToString(", ") { "#$it" }
        val savedFolders = rules.folders.joinToString(", ")
        var tags by remember { mutableStateOf(savedTags) }
        var folders by remember { mutableStateOf(savedFolders) }
        Column(Modifier.padding(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Text(stringResource(R.string.ai_never_send), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            InkTextField(tags, { tags = it }, stringResource(R.string.ai_tags_hint),
                modifier = Modifier.fillMaxWidth().testTag("aiExcludeTags"))
            InkTextField(folders, { folders = it }, stringResource(R.string.ai_folders),
                modifier = Modifier.fillMaxWidth().testTag("aiExcludeFolders"))
            if (tags != savedTags || folders != savedFolders) {
                val reset = { tags = savedTags; folders = savedFolders }
                SaveDraft({
                    val next = ExcludeRules(AiLogic.parseTags(tags), AiLogic.parseFolders(folders))
                    reset()
                    save(next)
                }, reset)
            }
        }
    }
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
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val keyId = remember(config.baseUrl, config.name) { runCatching { service.keyId(config) }.getOrDefault("") }
    var key by remember(keyId) { mutableStateOf("") }
    var hasKey by remember(keyId) { mutableStateOf(keyId.isNotEmpty() && keys.hasKey(keyId)) }
    var result by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
    var testing by remember { mutableStateOf(false) }

    Group(stringResource(R.string.ai_connection)) {
        Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            InkTextField(config.name, { save(config.copy(name = it)) }, stringResource(R.string.ai_connection_name), modifier = Modifier.fillMaxWidth().testTag("aiName"))
            InkTextField(config.baseUrl, { save(config.copy(baseUrl = it.trim())) }, stringResource(R.string.ai_base_url), modifier = Modifier.fillMaxWidth().testTag("aiBaseUrl"), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri))
            if (config.baseUrl.startsWith("http://")) {
                Text(stringResource(R.string.ai_http_footer), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            InkTextField(config.model, { save(config.copy(model = it.trim())) }, stringResource(R.string.ai_model_name), modifier = Modifier.fillMaxWidth().testTag("aiModel"))
        }
        if (adapters.isNotEmpty()) {
            Choices(R.string.ai_protocol, adapters.map { (if (it.name == "openai-compatible") "" else it.name) to it.label }, config.adapter) {
                save(config.copy(adapter = it))
            }
        }
        Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            InkPasswordField(
                key,
                { key = it },
                stringResource(if (hasKey) R.string.ai_key_saved else R.string.ai_api_key),
                stringResource(R.string.password_show), stringResource(R.string.password_hide),
                fieldModifier = Modifier.testTag("aiKey"),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkButton(stringResource(R.string.ai_save_key), {
                        keys.setKey(keyId, key.trim())
                        hasKey = key.isNotBlank()
                        key = ""
                    }, enabled = keyId.isNotEmpty() && key.isNotBlank())
                if (hasKey) {
                    InkButton(stringResource(R.string.ai_remove_key), {
                        keys.setKey(keyId, null)
                        hasKey = false
                    }, style = InkButtonStyle.Secondary)
                }
            }
            Text(stringResource(R.string.ai_key_footer_device), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        HorizontalDivider(color = ink.outline)
        Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            // While it runs it says so, as on HarmonyOS.
            InkButton(stringResource(if (testing) R.string.ai_test_checking else R.string.ai_test_connection), {
                    testing = true
                    result = null
                    scope.launch {
                        val k = key.trim().ifEmpty { keys.key(keyId) }
                        result = withContext(Dispatchers.IO) {
                            runCatching { service.testConnection(config, k) }
                        }.fold(
                            { true to uiResources.getString(R.string.ai_engine_answered, it) },
                            { false to aiFailureText(context, it) },
                        )
                        testing = false
                    }
                }, style = InkButtonStyle.Secondary, enabled = !testing && config.baseUrl.isNotBlank(), modifier = Modifier.testTag("aiTest"))
            result?.let { (ok, text) -> AiBanner(if (ok) BannerTone.Info else BannerTone.Danger, text) }
            Text(stringResource(R.string.ai_test_footer), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

internal data class LogState(
    val rows: List<LogEntry>? = null,
    val failure: Int? = null,
) {
    fun refresh(read: () -> List<LogEntry>, clear: (() -> Unit)? = null): LogState {
        if (clear != null && runCatching(clear).isFailure) return copy(failure = R.string.log_clear_failed)
        return runCatching { LogState(read().sortedByDescending { it.timeMs }) }
            .getOrElse { LogState(failure = R.string.log_read_failed) }
    }
}

@Composable
internal fun LogRows(state: LogState, busy: Boolean, retry: () -> Unit) {
    val ink = LocalInkColors.current
    Column {
        if (busy) {
            Text(stringResource(R.string.log_reading), modifier = Modifier.testTag("logReading"))
        } else if (state.failure != null) {
            AiBanner(BannerTone.Danger, stringResource(state.failure))
            InkButton(stringResource(R.string.library_retry), retry, modifier = Modifier.testTag("logRetry"))
        }
        if (state.rows?.isEmpty() == true && !busy && state.failure == null) {
            Text(stringResource(R.string.ai_log_empty), color = ink.onSurfaceMuted)
        } else if (!state.rows.isNullOrEmpty()) {
            LazyColumn(Modifier.heightIn(max = 480.dp).testTag("aiLog")) {
                items(state.rows) { e -> LogRow(e) }
            }
        }
    }
}

/** The AI log (AUD-20): every request to an external engine on this device, newest first. */
@Composable
fun AiLogDialog(service: AiService, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    var state by remember(service) { mutableStateOf(LogState()) }
    var busy by remember(service) { mutableStateOf(true) }
    var confirmClear by remember(service) { mutableStateOf(false) }
    suspend fun refresh(clear: Boolean = false) {
        busy = true
        val previous = state
        state = withContext(Dispatchers.IO) {
            previous.refresh(service::logEntries, if (clear) service::clearLog else null)
        }
        busy = false
    }
    LaunchedEffect(service) { refresh() }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.ai_log)) },
        text = {
            LogRows(state, busy) {
                if (state.failure == R.string.log_clear_failed) confirmClear = true
                else scope.launch { refresh() }
            }
        },
        confirmButton = { InkButton(stringResource(R.string.ai_close), onDismiss, style = InkButtonStyle.Quiet) },
        dismissButton = {
            InkButton(stringResource(R.string.ai_clear_log), { confirmClear = true }, style = InkButtonStyle.QuietDanger, enabled = !busy && !state.rows.isNullOrEmpty())
        },
    )
    if (confirmClear) {
        InkAlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text(stringResource(R.string.ai_clear_log_q)) },
            confirmButton = {
                InkButton(stringResource(R.string.ai_clear_log), {
                    confirmClear = false
                    scope.launch { refresh(clear = true) }
                }, style = InkButtonStyle.QuietDanger)
            },
            dismissButton = { InkButton(stringResource(R.string.ai_cancel), { confirmClear = false }, style = InkButtonStyle.Quiet) },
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
            .then(if (lumenAiOn()) Modifier.lumenCard().padding(horizontal = Spacing.s3) else Modifier)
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
    // Flow 8: where these settings live.
    org.inkstead.app.ui.SettingsSectionHeader(title, org.inkstead.app.ui.SettingScope.FollowsYou)
    AiSettingsCard(Modifier.fillMaxWidth()) {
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
    InkSwitchRow(
        title = stringResource(label),
        checked = value,
        onCheckedChange = onChange,
        modifier = Modifier.testTag("aiSetting-$label"),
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
