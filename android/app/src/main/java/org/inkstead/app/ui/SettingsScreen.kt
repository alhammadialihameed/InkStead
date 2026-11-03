// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.activity.compose.BackHandler
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.BuildConfig
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.LocalInkOpen
import org.inkstead.app.workspace.findActivity
import org.inkstead.app.document.DarkPages

/**
 * Settings (UI-03), in the spec's order: General (language, the welcome again), Appearance, this
 * device's display, pages for the pen, notes and tasks, and audio and AI, Study, Sync and devices
 * with the library's place and backup, Privacy (encrypted notes, app lock, crash reports), and
 * About with the core version. Changes apply at once; there is no Save button.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    settings: AppSettings,
    coreVersion: CoreBridge.Version,
    onBack: () -> Unit,
    onOpenSync: () -> Unit = {},
    onOpenBackup: () -> Unit = {},
    onOpenEncryption: () -> Unit = {},
    onOpenAppLock: () -> Unit = {},
    onOpenLocation: () -> Unit = {},
    onShowWelcome: () -> Unit = {},
) {
    val themeSwitch = LocalInkOpen.current
    val context = androidx.compose.ui.platform.LocalContext.current
    val window = androidx.compose.runtime.remember(context) { context.findActivity()?.window }
    val ink = LocalInkColors.current
    // Long groups open as a page of their own, as on the iPad, so the first page stays short.
    var page by rememberSaveable { mutableStateOf<SettingsPage?>(null) }
    BackHandler(enabled = page != null) { page = null }
    // UI-03 item 3: search, and where a result jumps on the first page.
    var query by rememberSaveable { mutableStateOf("") }
    val scroll = rememberScrollState()
    val anchors = remember { mutableStateMapOf<SettingsTarget, Int>() }
    var jump by remember { mutableStateOf<SettingsTarget?>(null) }
    // The group a result led to, on the search highlight for a moment (flow 8).
    var highlight by remember { mutableStateOf<SettingsTarget?>(null) }
    LaunchedEffect(jump) {
        val target = jump ?: return@LaunchedEffect
        anchors[target]?.let { scroll.scrollTo(it) }
        jump = null
        highlight = target
        kotlinx.coroutines.delay(2000)
        if (highlight == target) highlight = null
    }
    fun anchor(target: SettingsTarget) = Modifier.onGloballyPositioned { anchors[target] = it.positionInParent().y.toInt() }
    fun marked(target: SettingsTarget) = highlight == target
    fun pick(target: SettingsTarget) {
        query = ""
        when (target) {
            SettingsTarget.Pen -> page = SettingsPage.Pen
            SettingsTarget.Notes -> page = SettingsPage.Notes
            SettingsTarget.Audio -> page = SettingsPage.Audio
            SettingsTarget.Sync -> onOpenSync()
            SettingsTarget.Location -> onOpenLocation()
            SettingsTarget.Backup -> onOpenBackup()
            SettingsTarget.Encryption -> onOpenEncryption()
            SettingsTarget.AppLock -> onOpenAppLock()
            else -> jump = target
        }
    }
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(page?.title ?: R.string.settings), style = MaterialTheme.typography.titleLarge) },
                navigationIcon = {
                    IconButton(onClick = { if (page != null) page = null else onBack() }) {
                        Icon(painterResource(R.drawable.ic_back), contentDescription = stringResource(R.string.back))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = ink.surface,
                    titleContentColor = ink.onSurface,
                    navigationIconContentColor = ink.onSurface,
                ),
            )
        },
        containerColor = ink.surface,
    ) { padding ->
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier
                .padding(padding)
                .fillMaxWidth()
                .verticalScroll(scroll),
        ) {
            Column(
                modifier = Modifier
                    .widthIn(max = 640.dp)
                    .padding(horizontal = Spacing.s4),
            ) {
                when (page) {
                    SettingsPage.Pen -> org.inkstead.app.canvas.CanvasSettingsSection()
                    // M6: blocks, templates and daily notes, tasks, todo.txt and calendar.txt, slides, capture.
                    SettingsPage.Notes -> org.inkstead.app.knowledge.KnowledgeSettingsSection()
                    SettingsPage.Audio -> {
                        // M5: recording and playback (AUD-01 to AUD-06).
                        org.inkstead.app.audio.AudioSettingsSection(
                            androidx.compose.runtime.remember {
                                org.inkstead.app.editor.InkRepository.sharedOrNull()?.let { repo ->
                                    runCatching { org.inkstead.app.audio.AudioBridge.support?.library(repo.library) }.getOrNull()
                                }
                            },
                        )
                        // M5: voice notes, transcription and speech models (AUD-07 to AUD-09).
                        org.inkstead.app.speech.SpeechSettingsSection(
                            androidx.compose.runtime.remember {
                                org.inkstead.app.editor.InkRepository.sharedOrNull()?.let { repo ->
                                    runCatching { org.inkstead.app.speech.SpeechBridge.support?.library(repo.library) }.getOrNull()
                                }
                            },
                        )
                        // M5: the AI engine, summaries, questions, privacy and the AI log (AUD-15 to AUD-20).
                        org.inkstead.app.ai.AiSettingsSection(androidx.compose.runtime.remember { org.inkstead.app.ai.AiBridge.shared() })
                    }
                    null -> {
                        SettingsSearchField(query) { query = it }
                        if (query.isNotBlank()) {
                            SettingsSearchResults(query, ::pick)
                        } else {
                            Group(title = stringResource(R.string.settings_general), modifier = anchor(SettingsTarget.General), marked = marked(SettingsTarget.General)) {
                                Text(
                                    stringResource(R.string.settings_language),
                                    style = MaterialTheme.typography.titleSmall,
                                    color = ink.onSurface,
                                    modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s3),
                                )
                                Text(
                                    stringResource(R.string.settings_language_hint),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ink.onSurfaceMuted,
                                    modifier = Modifier.padding(horizontal = Spacing.s4),
                                )
                                val language = settings.language
                                LanguageChoice.entries.forEach { choice ->
                                    ChoiceRow(
                                        label = languageLabel(choice),
                                        selected = choice == language,
                                        onClick = { settings.updateLanguage(choice) },
                                        tag = "language-${choice.name}",
                                    )
                                }
                                // UI-15: the first run again.
                                HorizontalDivider(color = ink.outline)
                                SettingRow(
                                    R.string.onb_show_again,
                                    value = null,
                                    modifier = Modifier.clickable(role = Role.Button, onClick = onShowWelcome).testTag("settingsWelcome"),
                                    chevron = true,
                                )
                            }
                            Group(title = stringResource(R.string.settings_appearance), modifier = anchor(SettingsTarget.Appearance), marked = marked(SettingsTarget.Appearance)) {
                                Text(
                                    stringResource(R.string.settings_theme),
                                    style = MaterialTheme.typography.titleSmall,
                                    color = ink.onSurface,
                                    modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s3),
                                )
                                listOf(
                                    ThemeChoice.System to R.string.theme_system,
                                    ThemeChoice.Light to R.string.theme_light,
                                    ThemeChoice.Dark to R.string.theme_dark,
                                ).forEach { (choice, label) ->
                                    ChoiceRow(
                                        label = stringResource(label),
                                        selected = settings.theme == choice,
                                        // The app fades into the new theme (design/motion.md, "Theme switch").
                                        onClick = {
                                            if (settings.theme != choice) {
                                                val change = { settings.updateTheme(choice) }
                                                themeSwitch?.themeSwitch(window, change) ?: change()
                                            }
                                        },
                                        tag = "theme-${choice.name}",
                                    )
                                }
                                Text(
                                    stringResource(R.string.settings_dark_pages),
                                    style = MaterialTheme.typography.titleSmall,
                                    color = ink.onSurface,
                                    modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s3),
                                )
                                listOf(
                                    DarkPages.Paper to R.string.dark_pages_paper,
                                    DarkPages.Tinted to R.string.dark_pages_tinted,
                                ).forEach { (choice, label) ->
                                    ChoiceRow(
                                        label = stringResource(label),
                                        selected = settings.darkPages == choice,
                                        onClick = { settings.updateDarkPages(choice) },
                                        tag = "darkPages-${choice.name}",
                                    )
                                }
                            }
                            // M9: eye comfort, the toolbar and e-ink mode.
                            Column(anchor(SettingsTarget.Display).searchMark(marked(SettingsTarget.Display))) { org.inkstead.app.display.DisplaySettingsSection(settings.display) }
                            Group(title = null) {
                                SettingsPage.entries.forEachIndexed { i, entry ->
                                    if (i > 0) HorizontalDivider(color = ink.outline)
                                    SettingRow(
                                        entry.title,
                                        value = null,
                                        modifier = Modifier.clickable(role = Role.Button) { page = entry }.testTag("settings-${entry.name}"),
                                        chevron = true,
                                    )
                                }
                            }
                            // M7: the study timer and focus mode (LRN-09, LRN-10).
                            Column(anchor(SettingsTarget.Study).searchMark(marked(SettingsTarget.Study))) { org.inkstead.app.study.TimerSettingsSection() }
                            Group(title = null) {
                                SettingRow(
                                    R.string.settings_sync_and_devices,
                                    value = null,
                                    modifier = Modifier.clickable(role = Role.Button, onClick = onOpenSync).testTag("settingsSync"),
                                    chevron = true,
                                )
                                // M8: libraries in cloud folders. Not offered by a core without them.
                                if (org.inkstead.app.cloudfolder.CloudFolderSync.available) {
                                    HorizontalDivider(color = ink.outline)
                                    val location = org.inkstead.app.cloudfolder.CloudFolderSync.location
                                    SettingRow(
                                        R.string.location_title,
                                        value = location?.name?.let { "⁨$it⁩" } ?: stringResource(R.string.location_on_device),
                                        modifier = Modifier.clickable(role = Role.Button, onClick = onOpenLocation).testTag("settingsLocation"),
                                        chevron = true,
                                        icon = R.drawable.ic_folder,
                                    )
                                }
                                // M8: backups to WebDAV or Nextcloud (SYN-19). Not offered by a core without them.
                                if (org.inkstead.app.backup.BackupBridge.support != null) {
                                    HorizontalDivider(color = ink.outline)
                                    SettingRow(
                                        R.string.backup_title,
                                        value = null,
                                        modifier = Modifier.clickable(role = Role.Button, onClick = onOpenBackup).testTag("settingsBackup"),
                                        chevron = true,
                                    )
                                }
                            }
                            // M8 and M9: what keeps notes private, together (UI-03).
                            Group(title = stringResource(R.string.settings_privacy)) {
                                // M8: encrypted notes (SYN-23). Not offered by a core without them.
                                val encryption = org.inkstead.app.encryption.LocalEncryption.current
                                if (encryption != null && encryption.model.available) {
                                    SettingRow(
                                        R.string.enc_settings_title,
                                        value = stringResource(org.inkstead.app.encryption.encryptionValue(encryption.model.status)),
                                        modifier = Modifier.clickable(role = Role.Button, onClick = onOpenEncryption).testTag("settingsEncryption"),
                                        chevron = true,
                                        icon = R.drawable.ic_lock,
                                    )
                                }
                                // M9: the app lock of this device (UI-26).
                                if (encryption != null && encryption.model.available) HorizontalDivider(color = ink.outline)
                                val appContext = androidx.compose.ui.platform.LocalContext.current
                                val appLock = androidx.compose.runtime.remember { org.inkstead.app.encryption.AppLockController.of(appContext) }
                                SettingRow(
                                    R.string.applock_title,
                                    value = stringResource(if (appLock.settings.on) R.string.enc_on else R.string.enc_value_off),
                                    modifier = Modifier.clickable(role = Role.Button, onClick = onOpenAppLock).testTag("settingsAppLock"),
                                    chevron = true,
                                    icon = R.drawable.ic_lock,
                                )
                            }
                            // M9: crash reports, only with consent (PLT-14).
                            Column(anchor(SettingsTarget.Crash).searchMark(marked(SettingsTarget.Crash))) { org.inkstead.app.crash.CrashSettingsSection() }
                            Group(title = stringResource(R.string.settings_about), modifier = anchor(SettingsTarget.About), marked = marked(SettingsTarget.About)) {
                                SettingRow(R.string.about_app_version, BuildConfig.VERSION_NAME)
                                HorizontalDivider(color = ink.outline)
                                val core = if (coreVersion.isNative) {
                                    coreVersion.value
                                } else {
                                    stringResource(R.string.about_core_stub, coreVersion.value)
                                }
                                SettingRow(R.string.about_core_version, core, Modifier.testTag("coreVersion"))
                                HorizontalDivider(color = ink.outline)
                                SettingRow(R.string.about_license, stringResource(R.string.about_license_value))
                            }
                        }
                    }
                }
            }
        }
    }
}

/** The groups of Settings that open as a page of their own. */
private enum class SettingsPage(@StringRes val title: Int) {
    Pen(R.string.settings_page_pen),
    Notes(R.string.settings_page_notes),
    Audio(R.string.settings_page_audio),
}

/** Language names are shown in their own language, except "System". */
@Composable
private fun languageLabel(choice: LanguageChoice): String = when (choice) {
    LanguageChoice.System -> stringResource(R.string.language_system)
    LanguageChoice.English -> "English"
    LanguageChoice.Dutch -> "Nederlands"
    LanguageChoice.Arabic -> "العربية"
}

@Composable
private fun ChoiceRow(label: String, selected: Boolean, onClick: () -> Unit, tag: String) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s1)
            .testTag(tag),
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        RadioButton(
            selected = selected,
            onClick = null,
            colors = RadioButtonDefaults.colors(selectedColor = ink.accent, unselectedColor = ink.outlineStrong),
        )
    }
}

@Composable
private fun Group(title: String?, modifier: Modifier = Modifier, marked: Boolean = false, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    if (title != null) {
        Text(
            text = title,
            style = MaterialTheme.typography.labelMedium,
            color = ink.onSurfaceMuted,
            modifier = modifier.padding(start = Spacing.s4, top = Spacing.s6, bottom = Spacing.s2),
        )
    }
    Surface(
        color = if (marked) SearchMark.compositeOver(ink.surfaceRaised) else ink.surfaceRaised,
        shape = MaterialTheme.shapes.large,
        modifier = (if (title == null) modifier else Modifier)
            .fillMaxWidth()
            .padding(top = if (title == null) Spacing.s4 else 0.dp),
    ) {
        Column { content() }
    }
}

@Composable
private fun SettingRow(
    @StringRes label: Int,
    value: String?,
    modifier: Modifier = Modifier,
    chevron: Boolean = false,
    @androidx.annotation.DrawableRes icon: Int? = null,
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .semantics(mergeDescendants = true) {}
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3),
    ) {
        if (icon != null) {
            Icon(painterResource(icon), contentDescription = null, tint = ink.accent, modifier = Modifier.padding(end = Spacing.s3).size(22.dp))
        }
        Text(
            text = stringResource(label),
            style = MaterialTheme.typography.bodyLarge,
            color = ink.onSurface,
            modifier = Modifier.weight(1f),
        )
        if (value != null) {
            Text(text = value, style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
        }
        if (chevron) {
            Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
        }
    }
}

/** The search highlight on a group a settings search result opened (flow 8). */
private val SearchMark = org.inkstead.app.design.InkTokens.Ink.hlYellow.copy(alpha = 0.25f)

@Composable
private fun Modifier.searchMark(marked: Boolean): Modifier =
    if (marked) background(SearchMark, MaterialTheme.shapes.large) else this
