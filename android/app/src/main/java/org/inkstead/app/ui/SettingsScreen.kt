// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.activity.compose.BackHandler
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.key
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.text.font.FontWeight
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
 * Settings (UI-03, flow 8): the fourteen groups in a list with the search field, and the open
 * group beside it on a wide screen; on a narrow screen, or with very large text, the list comes
 * first and a group opens on top of it. Every setting says whether it follows you or stays on this
 * device. Changes apply at once; there is no Save button.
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
    val ink = LocalInkColors.current
    var group by rememberSaveable { mutableStateOf(SettingsGroup.General) }
    // On a narrow screen: the group open on top of the list, if any.
    var open by rememberSaveable { mutableStateOf<SettingsGroup?>(null) }
    var query by rememberSaveable { mutableStateOf("") }
    var jump by remember { mutableStateOf<SettingsTarget?>(null) }
    BoxWithConstraints(Modifier.fillMaxSize().background(ink.surface)) {
        val split = maxWidth >= 720.dp && LocalDensity.current.fontScale < 1.5f
        BackHandler(enabled = !split && open != null) { open = null }
        fun select(next: SettingsGroup) {
            if (split) group = next else open = next
        }
        fun pick(target: SettingsTarget) {
            query = ""
            select(target.group)
            jump = target
        }
        val links = SettingsLinks(onOpenSync, onOpenBackup, onOpenEncryption, onOpenAppLock, onOpenLocation, onShowWelcome, ::select)
        if (split) {
            Row(Modifier.fillMaxSize().systemBarsPadding()) {
                Column(
                    Modifier
                        .width(280.dp)
                        .fillMaxHeight()
                        .background(ink.surfaceSunken)
                        .verticalScroll(rememberScrollState())
                        .padding(start = 14.dp, end = 14.dp, top = Spacing.s6, bottom = 14.dp),
                ) {
                    Text(
                        stringResource(R.string.settings),
                        style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold),
                        color = ink.onSurface,
                        modifier = Modifier.padding(horizontal = 6.dp).semantics { heading() },
                    )
                    SettingsGroupList(group, query, { query = it }, ::select, ::pick)
                }
                VerticalDivider(color = ink.outline)
                Column(Modifier.weight(1f).fillMaxHeight()) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.fillMaxWidth().padding(start = Spacing.s6, end = Spacing.s4, top = Spacing.s4, bottom = Spacing.s2),
                    ) {
                        Text(
                            stringResource(group.title),
                            style = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.Bold),
                            color = ink.onSurface,
                            modifier = Modifier.weight(1f).semantics { heading() },
                        )
                        IconButton(
                            onClick = onBack,
                            modifier = Modifier.background(ink.surfaceSunken, CircleShape).testTag("settingsClose"),
                        ) {
                            Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.close), tint = ink.onSurface)
                        }
                    }
                    key(group) { GroupPage(group, settings, coreVersion, links, jump) { jump = null } }
                }
            }
        } else {
            val shown = open
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = { Text(stringResource(shown?.title ?: R.string.settings), style = MaterialTheme.typography.titleLarge) },
                        navigationIcon = {
                            IconButton(onClick = { if (shown != null) open = null else onBack() }) {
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
                Box(Modifier.padding(padding)) {
                    if (shown == null) {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()),
                        ) {
                            SettingsGroupList(
                                null, query, { query = it }, ::select, ::pick,
                                Modifier.widthIn(max = 640.dp).padding(horizontal = Spacing.s4).padding(bottom = Spacing.s6),
                            )
                        }
                    } else {
                        key(shown) { GroupPage(shown, settings, coreVersion, links, jump) { jump = null } }
                    }
                }
            }
        }
    }
}

/** What the rows of the groups open: other screens, the welcome, another group. */
private class SettingsLinks(
    val sync: () -> Unit,
    val backup: () -> Unit,
    val encryption: () -> Unit,
    val appLock: () -> Unit,
    val location: () -> Unit,
    val welcome: () -> Unit,
    val select: (SettingsGroup) -> Unit,
)

/**
 * The open group's settings. A search result scrolls to its section and marks it for a moment
 * (flow 8); [onJumped] clears the request.
 */
@Composable
private fun GroupPage(
    group: SettingsGroup,
    settings: AppSettings,
    coreVersion: CoreBridge.Version,
    links: SettingsLinks,
    jump: SettingsTarget?,
    onJumped: () -> Unit,
) {
    val scroll = rememberScrollState()
    val anchors = remember { mutableStateMapOf<SettingsTarget, Int>() }
    var highlight by remember { mutableStateOf<SettingsTarget?>(null) }
    LaunchedEffect(jump) {
        val target = jump ?: return@LaunchedEffect
        if (target.group != group) return@LaunchedEffect
        kotlinx.coroutines.delay(50)
        anchors[target]?.let { scroll.animateScrollTo(it) }
        onJumped()
        highlight = target
        kotlinx.coroutines.delay(2000)
        if (highlight == target) highlight = null
    }
    val shape = MaterialTheme.shapes.large
    fun mark(target: SettingsTarget) = Modifier
        .onGloballyPositioned { anchors[target] = it.positionInParent().y.toInt() }
        // Over the cards, so the white of a card does not hide it.
        .then(if (highlight == target) Modifier.clip(shape).drawWithContent { drawContent(); drawRect(SearchMark) } else Modifier)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.fillMaxSize().verticalScroll(scroll),
    ) {
        Column(
            modifier = Modifier
                .widthIn(max = 640.dp)
                .padding(horizontal = Spacing.s4)
                .padding(bottom = Spacing.s8)
                .testTag("settingsPage-${group.name}"),
        ) {
            GroupContent(group, settings, coreVersion, links, ::mark)
        }
    }
}

@Composable
private fun GroupContent(
    group: SettingsGroup,
    settings: AppSettings,
    coreVersion: CoreBridge.Version,
    links: SettingsLinks,
    mark: (SettingsTarget) -> Modifier,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    when (group) {
        SettingsGroup.General -> {
            SettingsSectionHeader(stringResource(R.string.settings_language_and_startup))
            Card(mark(SettingsTarget.Language)) {
                SettingTitle(
                    stringResource(R.string.settings_language),
                    Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s3),
                    detail = stringResource(R.string.settings_language_hint),
                    scope = SettingScope.FollowsYou,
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
            }
            // M8: libraries in cloud folders. Not offered by a core without them.
            if (org.inkstead.app.cloudfolder.CloudFolderSync.available) {
                SettingsSectionHeader(stringResource(R.string.settings_library))
                Card(mark(SettingsTarget.Location)) {
                    val location = org.inkstead.app.cloudfolder.CloudFolderSync.location
                    SettingsLinkRow(
                        stringResource(R.string.location_title),
                        links.location,
                        "settingsLocation",
                        scope = SettingScope.ThisDevice,
                        value = location?.name?.let { "⁨$it⁩" } ?: stringResource(R.string.location_on_device),
                    )
                }
            }
            SettingsSectionHeader(stringResource(R.string.settings_tips))
            Card(mark(SettingsTarget.Welcome)) {
                // UI-15: the first run again.
                SettingsLinkRow(stringResource(R.string.onb_show_again), links.welcome, "settingsWelcome")
            }
        }
        SettingsGroup.Appearance -> {
            val themeSwitch = LocalInkOpen.current
            val window = remember(context) { context.findActivity()?.window }
            SettingsSectionHeader(stringResource(R.string.settings_theme))
            Card(mark(SettingsTarget.Theme)) {
                SettingTitle(
                    stringResource(R.string.settings_theme),
                    Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s3),
                    scope = SettingScope.FollowsYou,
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
            }
            SettingsSectionHeader(stringResource(R.string.settings_dark_theme))
            Card(mark(SettingsTarget.DarkPages)) {
                SettingTitle(
                    stringResource(R.string.settings_dark_pages),
                    Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s3),
                    detail = stringResource(R.string.settings_ink_colors_hint),
                    scope = SettingScope.ThisDevice,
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
            // M9: eye comfort and e-ink mode.
            Column(mark(SettingsTarget.EyeComfort)) {
                org.inkstead.app.display.DisplaySettingsSection(settings.display, toolbar = false)
            }
        }
        SettingsGroup.Pen -> Column(mark(SettingsTarget.Pen)) { org.inkstead.app.canvas.CanvasSettingsSection() }
        SettingsGroup.Toolbar -> Column(mark(SettingsTarget.Toolbar)) {
            org.inkstead.app.display.DisplaySettingsSection(settings.display, eyeComfort = false, eink = false)
        }
        SettingsGroup.Gestures -> {
            SettingsSectionHeader(stringResource(R.string.settings_gestures))
            Card {
                SettingsLinkRow(
                    stringResource(R.string.settings_gestures_pen),
                    { links.select(SettingsGroup.Pen) },
                    "settingsGesturesPen",
                    detail = stringResource(R.string.settings_gestures_pen_detail),
                    scope = SettingScope.ThisDevice,
                )
            }
        }
        // M6: blocks, templates and daily notes, tasks, todo.txt and calendar.txt, slides, capture.
        SettingsGroup.Markdown -> Column(mark(SettingsTarget.Notes)) { org.inkstead.app.knowledge.KnowledgeSettingsSection() }
        SettingsGroup.Documents -> {
            SettingsSectionHeader(stringResource(R.string.settings_group_documents))
            Card(mark(SettingsTarget.Documents)) {
                SettingTitle(
                    stringResource(R.string.settings_documents_books),
                    Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
                    detail = stringResource(R.string.settings_documents_books_detail),
                    scope = SettingScope.ThisDevice,
                )
            }
        }
        SettingsGroup.Audio -> {
            Column(mark(SettingsTarget.Audio)) {
                // M5: recording and playback (AUD-01 to AUD-06).
                org.inkstead.app.audio.AudioSettingsSection(
                    remember {
                        org.inkstead.app.editor.InkRepository.sharedOrNull()?.let { repo ->
                            runCatching { org.inkstead.app.audio.AudioBridge.support?.library(repo.library) }.getOrNull()
                        }
                    },
                )
                // M5: voice notes, transcription and speech models (AUD-07 to AUD-09).
                org.inkstead.app.speech.SpeechSettingsSection(
                    remember {
                        org.inkstead.app.editor.InkRepository.sharedOrNull()?.let { repo ->
                            runCatching { org.inkstead.app.speech.SpeechBridge.support?.library(repo.library) }.getOrNull()
                        }
                    },
                )
            }
            // M5: the AI engine, summaries, questions, privacy and the AI log (AUD-15 to AUD-20).
            Column(mark(SettingsTarget.Ai)) {
                org.inkstead.app.ai.AiSettingsSection(remember { org.inkstead.app.ai.AiBridge.shared() })
            }
        }
        // M7: the study timer and focus mode (LRN-09, LRN-10).
        SettingsGroup.Study -> Column(mark(SettingsTarget.Study)) { org.inkstead.app.study.TimerSettingsSection() }
        SettingsGroup.Sync -> {
            SettingsSectionHeader(stringResource(R.string.settings_sync_and_devices))
            Card(mark(SettingsTarget.Sync)) {
                SettingsLinkRow(stringResource(R.string.settings_sync_and_devices), links.sync, "settingsSync")
            }
        }
        SettingsGroup.Backup -> {
            SettingsSectionHeader(stringResource(R.string.backup_title))
            Card(mark(SettingsTarget.Backup)) {
                // M8: backups to WebDAV or Nextcloud (SYN-19). Not offered by a core without them.
                if (org.inkstead.app.backup.BackupBridge.support != null) {
                    SettingsLinkRow(stringResource(R.string.backup_title), links.backup, "settingsBackup")
                } else {
                    Hint(stringResource(R.string.settings_not_available))
                }
            }
        }
        // M8 and M9: what keeps notes private, together (UI-03).
        SettingsGroup.Privacy -> {
            SettingsSectionHeader(stringResource(R.string.settings_privacy))
            Card {
                // M9: the app lock of this device (UI-26).
                val appLock = remember { org.inkstead.app.encryption.AppLockController.of(context) }
                Column(mark(SettingsTarget.AppLock)) {
                    SettingsLinkRow(
                        stringResource(R.string.applock_title),
                        links.appLock,
                        "settingsAppLock",
                        scope = SettingScope.ThisDevice,
                        value = stringResource(if (appLock.settings.on) R.string.enc_on else R.string.enc_value_off),
                    )
                }
                // M8: encrypted notes (SYN-23). Not offered by a core without them.
                val encryption = org.inkstead.app.encryption.LocalEncryption.current
                if (encryption != null && encryption.model.available) {
                    HorizontalDivider(color = ink.outline)
                    Column(mark(SettingsTarget.Encryption)) {
                        SettingsLinkRow(
                            stringResource(R.string.enc_settings_title),
                            links.encryption,
                            "settingsEncryption",
                            value = stringResource(org.inkstead.app.encryption.encryptionValue(encryption.model.status)),
                        )
                    }
                }
            }
            // M9: crash reports, only with consent (PLT-14).
            Column(mark(SettingsTarget.Crash)) { org.inkstead.app.crash.CrashSettingsSection() }
        }
        SettingsGroup.Accessibility -> {
            SettingsSectionHeader(stringResource(R.string.a11y_system))
            Card(mark(SettingsTarget.Accessibility)) {
                val openSystem = {
                    runCatching { context.startActivity(android.content.Intent(android.provider.Settings.ACTION_ACCESSIBILITY_SETTINGS)) }
                    Unit
                }
                SettingsLinkRow(stringResource(R.string.a11y_text_size), openSystem, "settingsTextSize", value = stringResource(R.string.a11y_follows_system))
                HorizontalDivider(color = ink.outline)
                SettingsLinkRow(stringResource(R.string.a11y_reduce_motion), openSystem, "settingsReduceMotion", value = stringResource(R.string.a11y_follows_system))
            }
            Hint(stringResource(R.string.a11y_footer))
        }
        SettingsGroup.About -> {
            SettingsSectionHeader(stringResource(R.string.settings_about))
            Card(mark(SettingsTarget.About)) {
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

/** A white card that holds the rows of a section. */
@Composable
private fun Card(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Surface(color = LocalInkColors.current.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun Hint(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.bodySmall,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
    )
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
