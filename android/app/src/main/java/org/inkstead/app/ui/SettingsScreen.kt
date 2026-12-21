// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.inkstead.app.lumen.extras.LumenPage
import androidx.activity.compose.BackHandler
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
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
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.launch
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
import org.inkstead.app.ink.PenPressure
import org.inkstead.app.ink.PressureCurveChoice
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.LocalInkOpen
import org.inkstead.app.workspace.findActivity
import org.inkstead.app.document.DarkPages
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkRadio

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
    onAddDevice: () -> Unit = onOpenSync,
) {
    val ink = LocalInkColors.current
    var group by rememberSaveable { mutableStateOf(SettingsGroup.General) }
    // On a narrow screen: the group open on top of the list, if any.
    var open by rememberSaveable { mutableStateOf<SettingsGroup?>(null) }
    var query by rememberSaveable { mutableStateOf("") }
    var jump by remember { mutableStateOf<SettingsTarget?>(null) }
    // Lumen (LumenArea.Settings): the same groups and settings, in the Lumen look; Settings › Developer in a debug build.
    val lumen = settings.lumen.settings
    val showsDeveloper = lumen && org.inkstead.app.lumen.settings.LumenSettingsRoot.showsDeveloper(BuildConfig.DEBUG)
    var developer by rememberSaveable { mutableStateOf(false) }
    val developerOpen = showsDeveloper && developer
    val canvas = if (lumen) ink.surfaceGrouped else ink.surface
    androidx.compose.runtime.CompositionLocalProvider(org.inkstead.app.lumen.settings.LocalLumenSettings provides lumen) {
    BoxWithConstraints(Modifier.fillMaxSize().background(canvas)) {
        val split = maxWidth >= 720.dp && LocalDensity.current.fontScale < 1.5f
        BackHandler(enabled = !split && (open != null || developerOpen)) {
            open = null
            developer = false
        }
        fun select(next: SettingsGroup) {
            developer = false
            when {
                split -> group = next
                // Flow 8 on phones: Sync and Backup go straight to their own screens.
                next == SettingsGroup.Sync -> onOpenSync()
                next == SettingsGroup.Backup -> onOpenBackup()
                else -> open = next
            }
        }
        fun pick(target: SettingsTarget) {
            query = ""
            select(target.group)
            jump = target
        }
        val links = SettingsLinks(onOpenSync, onOpenBackup, onOpenEncryption, onOpenAppLock, onOpenLocation, onShowWelcome, ::select, onAddDevice)
        if (split) {
            Row(Modifier.fillMaxSize().then(if (lumen) Modifier else Modifier.systemBarsPadding())) {
                if (lumen) {
                    LumenPage(
                        stringResource(R.string.settings), onBack, "settingsClose", Modifier.width(320.dp),
                    ) {
                        org.inkstead.app.lumen.settings.LumenSettingsGroupList(
                            split = true,
                            selected = group.takeUnless { developerOpen },
                            developerOpen = developerOpen,
                            query = query,
                            onQuery = { query = it },
                            onSelect = ::select,
                            onPick = ::pick,
                            onDeveloper = if (showsDeveloper) ({ developer = true }) else null,
                            modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState())
                                .padding(horizontal = 14.dp).padding(bottom = Spacing.s6),
                        )
                    }
                } else Column(
                    Modifier
                        .width(280.dp)
                        .fillMaxHeight()
                        .background(ink.surfaceSunken)
                        .verticalScroll(rememberScrollState())
                        .padding(start = 14.dp, end = 14.dp, top = Spacing.s3, bottom = 14.dp),
                ) {
                    // Z1 (Ali 2026-11-27): full-screen list-detail; Close at the start of the list pane's bar (M3 full-screen dialog).
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                        InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onBack, modifier = Modifier.testTag("settingsClose"), tint = ink.onSurface)
                        Text(
                            stringResource(R.string.settings),
                            style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold),
                            color = ink.onSurface,
                            modifier = Modifier.semantics { heading() },
                        )
                    }
                    SettingsGroupList(group, query, { query = it }, ::select, ::pick)
                }
                VerticalDivider(color = ink.outline)
                Column(Modifier.weight(1f).fillMaxHeight().then(if (lumen) Modifier.systemBarsPadding() else Modifier)) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.fillMaxWidth().padding(start = Spacing.s6, end = Spacing.s4, top = Spacing.s4, bottom = Spacing.s2),
                    ) {
                        Text(
                            if (developerOpen) org.inkstead.app.lumen.settings.lumenDeveloperTitle() else stringResource(group.title),
                            style = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.Bold),
                            color = ink.onSurface,
                            modifier = Modifier.weight(1f).semantics { heading() },
                        )
                    }
                    if (developerOpen) {
                        DeveloperPage(settings)
                    } else {
                        key(group) { GroupPage(group, settings, coreVersion, links, jump) { jump = null } }
                    }
                }
            }
        } else {
            val shown = open
            val title = if (shown == null && developerOpen) org.inkstead.app.lumen.settings.lumenDeveloperTitle()
                else stringResource(shown?.title ?: R.string.settings)
            fun back() {
                when {
                    shown != null -> open = null
                    developerOpen -> developer = false
                    else -> onBack()
                }
            }
            val body: @Composable () -> Unit = {
                if (shown == null && developerOpen) {
                    DeveloperPage(settings)
                } else if (shown == null && lumen) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()),
                    ) {
                        org.inkstead.app.lumen.settings.LumenSettingsGroupList(
                            split = false,
                            selected = null,
                            developerOpen = false,
                            query = query,
                            onQuery = { query = it },
                            onSelect = ::select,
                            onPick = ::pick,
                            onDeveloper = if (showsDeveloper) ({ developer = true }) else null,
                            modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4).padding(bottom = Spacing.s6),
                        )
                    }
                } else if (shown == null) {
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
            if (lumen) {
                key(shown, developerOpen) {
                    LumenPage(title, ::back, "settingsBack", content = body)
                }
            } else Scaffold(
                topBar = {
                    TopAppBar(
                        title = { Text(title, style = MaterialTheme.typography.titleLarge) },
                        navigationIcon = { InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), ::back) },
                        colors = TopAppBarDefaults.topAppBarColors(
                            containerColor = canvas, titleContentColor = ink.onSurface, navigationIconContentColor = ink.onSurface,
                        ),
                    )
                },
                containerColor = canvas,
            ) { padding -> Box(Modifier.padding(padding)) { body() } }
        }
    }
    }
}

/** Settings › Developer (Lumen, debug builds only): the Lumen flags of this device, as a page of its own. */
@Composable
private fun DeveloperPage(settings: AppSettings) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()),
    ) {
        org.inkstead.app.lumen.settings.LumenDeveloperPage(
            settings.lumen,
            Modifier.widthIn(max = 640.dp).padding(horizontal = Spacing.s4),
        )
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
    val addDevice: () -> Unit,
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
    // Flow 8 top fix 1: pages pushed inside the group (Keyboard shortcuts, Licenses, What leaves, Crash reports).
    var page by remember(group) { mutableStateOf<SettingsPage?>(null) }
    page?.let { shown ->
        SettingsPageView(shown) { page = null }
        return
    }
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
        .then(if (highlight == target) Modifier.clip(shape).drawWithContent { drawContent(); drawRect(SearchMark, alpha = 0.25f) } else Modifier)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.fillMaxSize().verticalScroll(scroll),
    ) {
        Column(
            modifier = Modifier
                .then(if (org.inkstead.app.lumen.settings.LocalLumenSettings.current) Modifier.fillMaxWidth() else Modifier.widthIn(max = 640.dp))
                .padding(horizontal = Spacing.s4)
                .padding(bottom = Spacing.s8)
                .testTag("settingsPage-${group.name}"),
        ) {
            // "Restore <group> defaults" builds the group again, so sections that keep their own
            // copy of the settings (the canvas settings) read them anew.
            var restored by remember { mutableStateOf(0) }
            val context = LocalContext.current
            val uiResources = androidx.compose.ui.platform.LocalResources.current
            key(restored) {
                androidx.compose.runtime.CompositionLocalProvider(LocalSettingsPages provides { p: SettingsPage -> page = p }) {
                GroupContent(group, settings, coreVersion, links, ::mark) {
                    if (SettingsRestore.restore(context, settings, group)) {
                        restored++
                        android.widget.Toast.makeText(
                            context,
                            uiResources.getString(R.string.settings_restored, uiResources.getString(group.title)),
                            android.widget.Toast.LENGTH_SHORT,
                        ).show()
                    }
                }
                }
            }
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
    onRestore: () -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val pages = LocalSettingsPages.current
    when (group) {
        SettingsGroup.General -> {
            SettingsSectionHeader(stringResource(R.string.settings_language_and_startup))
            Card {
                Column(mark(SettingsTarget.Language)) {
                    val language = settings.language
                    val systemLanguagePicker = android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU
                    val singleLanguageRow = lumenSingleLanguageRow(settings.lumen.settings, systemLanguagePicker)
                    if (!singleLanguageRow) {
                        SettingTitle(
                            stringResource(R.string.settings_language),
                            Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s3),
                            detail = stringResource(R.string.settings_language_hint),
                            scope = SettingScope.FollowsYou,
                        )
                    }
                    if (systemLanguagePicker) {
                        // Flow 8 (Android): the system's App language page, as the design shows it.
                        val current = androidx.appcompat.app.AppCompatDelegate.getApplicationLocales().get(0)?.language
                        val shown = LanguageChoice.entries.firstOrNull { it.tag != null && it.tag == current } ?: LanguageChoice.System
                        org.inkstead.inkdesign.InkSettingsValueRow(
                            title = stringResource(R.string.settings_language),
                            value = languageLabel(shown),
                            onClick = {
                                val intent = android.content.Intent(android.provider.Settings.ACTION_APP_LOCALE_SETTINGS, android.net.Uri.fromParts("package", context.packageName, null))
                                runCatching { context.startActivity(intent) }.onFailure { settings.updateLanguage(language) }
                            },
                            modifier = Modifier.testTag("languageSystem"),
                        )
                        if (singleLanguageRow) {
                            Column(Modifier.padding(horizontal = Spacing.s4)) {
                                Text(stringResource(R.string.settings_language_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                                ScopeLabel(SettingScope.FollowsYou, Modifier.padding(top = 2.dp))
                            }
                        }
                    } else {
                        LanguageChoice.entries.forEach { choice ->
                            ChoiceRow(
                                label = languageLabel(choice),
                                selected = choice == language,
                                onClick = { settings.updateLanguage(choice) },
                                tag = "language-${choice.name}",
                            )
                        }
                    }
                    Text(
                        stringResource(R.string.settings_language_footer),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = if (singleLanguageRow) Spacing.s1 else 0.dp, bottom = Spacing.s3),
                    )
                }
                HorizontalDivider(color = ink.outline)
                // Flow 8: what opens when Inkstead starts, and whether tabs open on their page.
                Column(mark(SettingsTarget.Startup)) {
                    val choices = StartupChoice.entries
                    SettingMenuRow(
                        stringResource(R.string.settings_open_at_startup),
                        listOf(R.string.startup_last_notebook, R.string.startup_library, R.string.startup_new_note).map { stringResource(it) },
                        choices.indexOf(settings.startup),
                        { settings.updateStartup(choices[it]) },
                        "settingsStartup",
                        scope = SettingScope.FollowsYou,
                    )
                }
                HorizontalDivider(color = ink.outline)
                Column(mark(SettingsTarget.Resume)) {
                    SettingSwitchRow(
                        stringResource(R.string.settings_resume),
                        settings.resume,
                        settings::updateResume,
                        "settingsResume",
                        detail = stringResource(R.string.settings_resume_detail),
                        scope = SettingScope.FollowsYou,
                    )
                }
            }
            // M8: libraries in cloud folders. Not offered by a core without them.
            if (org.inkstead.app.cloudfolder.CloudFolderSync.available) {
                SettingsSectionHeader(stringResource(R.string.settings_library))
                Card(mark(SettingsTarget.Location)) {
                    val location = org.inkstead.app.cloudfolder.CloudFolderSync.location
                    // Flow 8: a navigation row, "Library location" with where it is (rows, not buttons).
                    SettingsLinkRow(
                        stringResource(R.string.location_title),
                        links.location,
                        "settingsLocation",
                        detail = location?.name?.let { "\u2068$it\u2069" } ?: org.inkstead.app.library.onThisDevice(),
                        scope = SettingScope.ThisDevice,
                    )
                }
            }
            SettingsSectionHeader(stringResource(R.string.storage_section_title))
            Card {
                SettingsLinkRow(
                    stringResource(R.string.storage_free_up_space),
                    { StorageRequests.show() },
                    "settingsFreeUpSpace",
                    detail = stringResource(R.string.storage_section_detail),
                    scope = SettingScope.ThisDevice,
                )
            }
            SettingsSectionHeader(stringResource(R.string.settings_tips))
            Card {
                // Flow 11: the contextual tips, on by default; Reset brings the seen ones back.
                Column(mark(SettingsTarget.Tips)) {
                    val tips = settings.tips
                    SettingSwitchRow(
                        stringResource(R.string.settings_show_tips),
                        tips.on,
                        { on ->
                            tips.updateOn(on)
                            toast(context, if (on) R.string.toast_tips_on else R.string.toast_tips_off)
                        },
                        "settingsTips",
                        detail = stringResource(R.string.settings_show_tips_detail),
                        scope = SettingScope.ThisDevice,
                    )
                    HorizontalDivider(color = ink.outline)
                    // Flow 11, Tips A4: "Show tips again" says how many were seen.
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s3),
                    ) {
                        SettingTitle(
                            stringResource(R.string.settings_show_tips_again),
                            Modifier.weight(1f).padding(end = Spacing.s3),
                            detail = tipsSeenLine(tips),
                        )
                        RowButton(stringResource(R.string.settings_reset_tips_button), {
                            tips.reset()
                            toast(context, R.string.toast_tips_reset)
                        }, "settingsResetTips")
                    }
                }
                HorizontalDivider(color = ink.outline)
                Column(mark(SettingsTarget.Welcome)) {
                    // UI-15: the first run again.
                    SettingsLinkRow(stringResource(R.string.settings_welcome_tour), links.welcome, "settingsWelcome")
                }
                HorizontalDivider(color = ink.outline)
                Column(mark(SettingsTarget.WelcomeNotebook)) {
                    WelcomeNotebookRow()
                }
            }
            TipsSeenCard(settings.tips)
            RestoreDefaultsLink(group, onRestore)
        }
        SettingsGroup.Appearance -> {
            val themeSwitch = LocalInkOpen.current
            val window = remember(context) { context.findActivity()?.window }
            val lumen = org.inkstead.app.lumen.settings.LocalLumenSettings.current
            if (lumen) {
                Row(Modifier.fillMaxWidth().padding(top = Spacing.s4, bottom = Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.settings_theme), Modifier.weight(1f).semantics { heading() },
                        style = MaterialTheme.typography.titleMedium, color = ink.accent)
                    ScopeLabel(SettingScope.FollowsYou)
                }
            } else SettingsSectionHeader(stringResource(R.string.settings_theme), SettingScope.FollowsYou)
            Card(mark(SettingsTarget.Theme)) {
                val pick: (ThemeChoice) -> Unit = { choice ->
                    if (settings.theme != choice) {
                        // The app fades into the new theme (design/motion.md, "Theme switch").
                        val change = { settings.updateTheme(choice) }
                        themeSwitch?.themeSwitch(window, change) ?: change()
                    }
                }
                if (org.inkstead.app.lumen.settings.LocalLumenSettings.current) {
                    // Lumen: Light, Dark and Automatic, with Paper as Light's warm look; the same call.
                    org.inkstead.app.lumen.settings.LumenThemeCard(settings.theme, pick)
                } else {
                    // Flow 8: a card per theme with a small page. Paper comes with the paper theme.
                    ThemeCards(settings.theme, pick)
                }
            }
            if (lumen) org.inkstead.app.lumen.settings.LumenAppIconPicker()
            SettingsSectionHeader(stringResource(R.string.settings_dark_theme))
            Card(mark(SettingsTarget.DarkPages)) {
                val pages = listOf(DarkPages.Paper, DarkPages.Tinted)
                SettingSegmentedRow(
                    stringResource(R.string.settings_dark_pages),
                    listOf(stringResource(R.string.dark_pages_keep_light), stringResource(R.string.dark_pages_dark)),
                    pages.indexOf(settings.darkPages).coerceAtLeast(0),
                    { settings.updateDarkPages(pages[it]) },
                    "darkPages",
                    detail = stringResource(R.string.settings_ink_colors_hint),
                    scope = SettingScope.ThisDevice,
                )
            }
            // UI-27 (f8-m12): the fonts this library keeps, the catalog and "Download over mobile data".
            org.inkstead.app.editor.LocalInkRepository.current?.takeIf { it.core.isNative }?.let { repo ->
                org.inkstead.app.fonts.FontsInLibrarySection(
                    repo.library,
                    header = { SettingsSectionHeader(it) },
                    card = { content -> Card { content() } },
                )
            }
            // M9: eye comfort and e-ink mode; flow 8: Text size, on top of the system's font size.
            Column(mark(SettingsTarget.EyeComfort)) {
                org.inkstead.app.display.DisplaySettingsSection(
                    settings.display,
                    toolbar = false,
                    textSize = { Column(mark(SettingsTarget.TextSize)) { TextSizeRow(settings) } },
                )
            }
            RestoreDefaultsLink(group, onRestore)
        }
        SettingsGroup.Pen -> {
            // Flow 11 (UI-06): what opens beside the page moves away from the writing hand.
            SettingsSectionHeader(stringResource(R.string.settings_writing_hand), SettingScope.ThisDevice)
            Card(mark(SettingsTarget.WritingHand)) {
                WritingHandCards(settings.writingHand) { settings.updateWritingHand(it) }
            }
            // PEN-03 (flow 8): the pressure curve, under the hand as in the prototype.
            SettingsSectionHeader(stringResource(R.string.settings_pressure), SettingScope.ThisDevice)
            Card(mark(SettingsTarget.Pressure)) {
                PressureCurveCards(PenPressure.choice(settings.pressureCurve)) { settings.updatePressureCurve(it) }
            }
            SettingsSectionHeader(stringResource(R.string.settings_pen_and_touch))
            Card {
                Column(mark(SettingsTarget.Finger)) {
                    val choices = FingerDrawing.entries
                    SettingMenuRow(
                        stringResource(R.string.settings_draw_finger),
                        listOf(R.string.finger_automatic, R.string.finger_always, R.string.finger_never).map { stringResource(it) },
                        choices.indexOf(settings.fingerDrawing),
                        { settings.updateFingerDrawing(choices[it]) },
                        "settingsFinger",
                        detail = stringResource(R.string.settings_draw_finger_detail),
                        scope = SettingScope.ThisDevice,
                    )
                }
                HorizontalDivider(color = ink.outline)
                Column(mark(SettingsTarget.Palm)) {
                    val choices = PalmSize.entries
                    SettingSegmentedRow(
                        stringResource(R.string.settings_palm),
                        listOf(R.string.palm_small, R.string.palm_medium, R.string.palm_large).map { stringResource(it) },
                        choices.indexOf(settings.palm),
                        { settings.updatePalm(choices[it]) },
                        "settingsPalm",
                        scope = SettingScope.ThisDevice,
                    )
                }
                HorizontalDivider(color = ink.outline)
                Column(mark(SettingsTarget.StrokePrediction)) {
                    SettingSwitchRow(
                        stringResource(R.string.settings_stroke_prediction),
                        settings.strokePrediction,
                        settings::updateStrokePrediction,
                        "settingsStrokePrediction",
                        detail = stringResource(R.string.settings_stroke_prediction_detail),
                        scope = SettingScope.ThisDevice,
                    )
                }
            }
            // M10: a held finger gives the pen a second behavior (PEN-31, flow 12 settings A1).
            // Its own page, from a row (Ali 2026-11-26, A11).
            Column(mark(SettingsTarget.FingerHeld)) { HeldFingerRow() }
            SettingsSectionHeader(stringResource(R.string.settings_check_pen))
            var testing by remember { mutableStateOf(false) }
            Card(mark(SettingsTarget.PenTest)) {
                val curveName = stringResource(pressureCurveTitle(PenPressure.choice(settings.pressureCurve) ?: PressureCurveChoice.Default))
                SettingsLinkRow(
                    stringResource(R.string.settings_pen_test),
                    { testing = true },
                    "settingsPenTest",
                    detail = stringResource(R.string.settings_pen_test_detail) + " " + stringResource(R.string.settings_pressure_now, curveName),
                )
            }
            if (testing) PenTestDialog { testing = false }
            Column(mark(SettingsTarget.Pen)) { org.inkstead.app.canvas.CanvasSettingsSection() }
            RestoreDefaultsLink(group, onRestore)
        }
        SettingsGroup.Toolbar -> {
            Column(mark(SettingsTarget.Toolbar)) {
                org.inkstead.app.display.DisplaySettingsSection(settings.display, eyeComfort = false, eink = false)
            }
            RestoreDefaultsLink(group, onRestore)
        }
        SettingsGroup.Gestures -> {
            SettingsSectionHeader(stringResource(R.string.settings_gestures))
            Card {
                Column(mark(SettingsTarget.FingerTaps)) {
                    SettingMenuRow(
                        stringResource(R.string.gestures_two_finger),
                        listOf(stringResource(R.string.tap_undo), stringResource(R.string.tap_nothing)),
                        if (settings.twoFingerTap == TapAction.Nothing) 1 else 0,
                        { settings.updateTwoFingerTap(if (it == 0) TapAction.Undo else TapAction.Nothing) },
                        "settingsTwoFinger",
                        scope = SettingScope.FollowsYou,
                    )
                    HorizontalDivider(color = ink.outline)
                    SettingMenuRow(
                        stringResource(R.string.gestures_three_finger),
                        listOf(stringResource(R.string.tap_redo), stringResource(R.string.tap_nothing)),
                        if (settings.threeFingerTap == TapAction.Nothing) 1 else 0,
                        { settings.updateThreeFingerTap(if (it == 0) TapAction.Redo else TapAction.Nothing) },
                        "settingsThreeFinger",
                        scope = SettingScope.FollowsYou,
                    )
                }
                HorizontalDivider(color = ink.outline)
                Column(mark(SettingsTarget.TapTimeout)) { TapTimeoutRow(settings, "settingsTapTimeout") }
                HorizontalDivider(color = ink.outline)
                SettingsLinkRow(
                    stringResource(R.string.settings_gestures_pen),
                    { links.select(SettingsGroup.Pen) },
                    "settingsGesturesPen",
                    detail = stringResource(R.string.settings_gestures_pen_detail),
                    scope = SettingScope.ThisDevice,
                )
            }
            SettingsSectionHeader(stringResource(R.string.settings_keyboard))
            var shortcuts by remember { mutableStateOf(false) }
            Card(mark(SettingsTarget.Shortcuts)) {
                SettingsLinkRow(stringResource(R.string.settings_keyboard_shortcuts), { pages?.invoke(SettingsPage.Shortcuts) ?: run { shortcuts = true } }, "settingsShortcuts", value = shortcutsCount())
            }
            if (shortcuts) ShortcutsDialog { shortcuts = false }
            RestoreDefaultsLink(group, onRestore)
        }
        // M6: blocks, templates and daily notes, tasks, todo.txt and calendar.txt, slides, capture.
        SettingsGroup.Markdown -> {
            // #184: Simple or Advanced for new and opened notes.
            org.inkstead.app.markdown.MarkdownEditorSettings(settings.editorModes)
            Column(mark(SettingsTarget.Notes)) { org.inkstead.app.knowledge.KnowledgeSettingsSection() }
            RestoreDefaultsLink(group, onRestore)
        }
        SettingsGroup.Documents -> {
            Column(mark(SettingsTarget.Documents)) {
                org.inkstead.app.reader.DocumentSettingsSection(settings.documents)
            }
            RestoreDefaultsLink(group, onRestore)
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
            RestoreDefaultsLink(group, onRestore)
        }
        // M7: the study timer and focus mode (LRN-09, LRN-10).
        SettingsGroup.Study -> {
            // Flow 8: the daily reminder and the streak, then the timer.
            Column(mark(SettingsTarget.StudyDaily)) { StudyDailyCard(settings) }
            Column(mark(SettingsTarget.Study)) { org.inkstead.app.study.TimerSettingsSection() }
        }
        SettingsGroup.Sync -> {
            SyncGroup(links, mark)
            RestoreDefaultsLink(group, onRestore)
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
            val repository = org.inkstead.app.editor.LocalInkRepository.current
            val appLocked = org.inkstead.app.design.LocalAppLocked.current
            val exchange = repository?.let { rememberExchange(it) }
            var showEncryptedExport by remember { mutableStateOf(false) }
            if (exchange != null) {
                SettingsSectionHeader(stringResource(R.string.ex_settings_export))
                Card {
                    SettingsLinkRow(
                        stringResource(R.string.ex_export_library),
                        { exchange.export("", org.inkstead.app.exchange.ExportFormat.Zip) },
                        "settingsExportZip",
                    )
                    HorizontalDivider(color = ink.outline)
                    SettingsLinkRow(
                        stringResource(R.string.ex_export_encrypted_zip_age),
                        {
                            val lock = org.inkstead.app.encryption.AppLockController.of(context)
                            if (org.inkstead.app.encryption.AppLockGuards.canExportEncrypted(appLocked || lock.locked)) {
                                showEncryptedExport = true
                            }
                        },
                        "settingsExportEncrypted",
                        detail = stringResource(R.string.ex_export_encrypted_detail),
                    )
                }
                ExchangeDialogs(exchange)
                if (showEncryptedExport) {
                    EncryptedExportDialog(
                        onDismiss = { showEncryptedExport = false },
                        onExport = { password ->
                            showEncryptedExport = false
                            exchange.exportEncryptedLibrary(password)
                        },
                    )
                }
            }
            if (SettingsRestore.offered(group)) RestoreDefaultsLink(group, onRestore)
        }
        // M8 and M9: what keeps notes private, together (UI-03).
        SettingsGroup.Privacy -> PrivacyGroup(links, mark)
        SettingsGroup.Accessibility -> {
            SettingsSectionHeader(stringResource(R.string.settings_group_accessibility))
            Card {
                val openSystem = {
                    runCatching { context.startActivity(android.content.Intent(android.provider.Settings.ACTION_ACCESSIBILITY_SETTINGS)) }
                    Unit
                }
                Column(mark(SettingsTarget.Accessibility)) {
                    SettingsLinkRow(stringResource(R.string.a11y_text_size), openSystem, "settingsTextSize", value = stringResource(R.string.a11y_follows_system))
                }
                HorizontalDivider(color = ink.outline)
                // Flow 8 (spec 09 UI-22): System / On / Off for stronger lines and muted text.
                Column(mark(SettingsTarget.Contrast)) { IncreaseContrastRow(settings) }
                HorizontalDivider(color = ink.outline)
                Column(mark(SettingsTarget.ReduceMotion)) { ReduceMotionRow(settings) }
                HorizontalDivider(color = ink.outline)
                TapTimeoutRow(settings, "settingsA11yTapTimeout")
            }
            Hint(stringResource(R.string.a11y_footer))
            // UI-20: what TalkBack says on its own.
            SettingsSectionHeader(stringResource(R.string.a11y_talkback))
            Card {
                Column(mark(SettingsTarget.AnnounceTool)) {
                    SettingSwitchRow(
                        stringResource(R.string.a11y_announce_tool),
                        settings.announceToolChanges,
                        settings::updateAnnounceToolChanges,
                        "settingsAnnounceTool",
                        scope = SettingScope.FollowsYou,
                    )
                }
                HorizontalDivider(color = ink.outline)
                Column(mark(SettingsTarget.AnnounceRemote)) {
                    SettingSwitchRow(
                        stringResource(R.string.a11y_announce_remote),
                        settings.announceRemoteChanges,
                        settings::updateAnnounceRemoteChanges,
                        "settingsAnnounceRemote",
                        detail = stringResource(R.string.a11y_announce_remote_detail),
                        scope = SettingScope.FollowsYou,
                    )
                }
                HorizontalDivider(color = ink.outline)
                Column(mark(SettingsTarget.ReadHandwriting)) {
                    SettingSwitchRow(
                        stringResource(R.string.a11y_read_handwriting),
                        settings.readHandwritingAloud,
                        settings::updateReadHandwritingAloud,
                        "settingsReadHandwriting",
                        detail = stringResource(R.string.a11y_read_handwriting_detail),
                        scope = SettingScope.FollowsYou,
                    )
                }
            }
            RestoreDefaultsLink(group, onRestore)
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
                HorizontalDivider(color = ink.outline)
                var licenses by remember { mutableStateOf(false) }
                val parties = remember { thirdParties() }
                // Flow 8: the core's Rust crates too, from the list made from core/Cargo.lock.
                val crates = remember { CoreCrates.load(context) }
                Column(mark(SettingsTarget.Licenses)) {
                    SettingsLinkRow(stringResource(R.string.about_licenses), { pages?.invoke(SettingsPage.Licenses(parties, crates)) ?: run { licenses = true } }, "settingsLicenses", value = licensesCount(parties.size + crates.size))
                }
                if (licenses) LicensesDialog(parties, crates) { licenses = false }
            }
        }
    }
}

/**
 * Settings › Sync and devices (flow 8): the sync status and this library's devices in the group;
 * pairing, transports and turning sync off stay on the Sync screen.
 */
@Composable
private fun SyncGroup(links: SettingsLinks, mark: (SettingsTarget) -> Modifier) {
    val ink = LocalInkColors.current
    val repository = org.inkstead.app.editor.LocalInkRepository.current
    val status = repository?.syncStatus ?: org.inkstead.app.library.SyncStatus.Off
    val now = org.inkstead.app.ui.sync.rememberNow()
    SettingsSectionHeader(stringResource(R.string.sync_method))
    Card(mark(SettingsTarget.Sync)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clickable(role = Role.Button, onClick = links.sync)
                .heightIn(min = Size.hitTarget)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                .testTag("settingsSync"),
        ) {
            Icon(
                painterResource(org.inkstead.app.ui.sync.syncIcon(status)),
                contentDescription = null,
                tint = org.inkstead.app.ui.sync.syncTint(status),
                modifier = Modifier.size(24.dp),
            )
            SettingTitle(
                org.inkstead.app.ui.sync.syncTitle(status),
                Modifier.weight(1f).padding(horizontal = Spacing.s3),
                detail = org.inkstead.app.ui.sync.syncDetail(status, now),
            )
            Text(stringResource(R.string.sync_open_settings), style = MaterialTheme.typography.bodyMedium, color = ink.accent)
            Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
        }
    }
    if (repository != null && status.isOn) {
        var devices by remember { mutableStateOf<List<org.inkstead.app.library.DeviceInfo>>(emptyList()) }
        LaunchedEffect(status) {
            devices = runCatching { repository.io { devices() } }.getOrDefault(emptyList())
        }
        SettingsSectionHeader(stringResource(R.string.sync_devices))
        Card(mark(SettingsTarget.Devices)) {
            devices.forEachIndexed { i, device ->
                if (i > 0) HorizontalDivider(color = ink.outline)
                org.inkstead.app.ui.sync.DeviceRow(device, now)
            }
            if (devices.isNotEmpty()) HorizontalDivider(color = ink.outline)
            SettingsLinkRow(stringResource(R.string.sync_add_device), links.addDevice, "settingsAddDevice")
        }
    } else {
        Column(mark(SettingsTarget.Devices)) {}
    }
}

/**
 * Settings › Privacy (flow 8): the app lock with Lock after and quick capture, the lock screen
 * preview, encrypted notes, and what Inkstead collects.
 */
@Composable
private fun PrivacyGroup(links: SettingsLinks, mark: (SettingsTarget) -> Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val pages = LocalSettingsPages.current
    val scope = rememberCoroutineScope()
    // M9: the app lock of this device (UI-26).
    val lock = remember { org.inkstead.app.encryption.AppLockController.of(context) }
    val available = remember { org.inkstead.app.encryption.DeviceAuth.available(context) }
    val title = stringResource(R.string.applock_check_turn_on)
    val offTitle = stringResource(R.string.applock_check_turn_off)
    val lockSettings = lock.settings

    // Z4 (Ali 2026-11-27): weakening the lock (turning it off, or a longer Lock after) asks for the screen lock first.
    // Without a screen lock there is nothing to ask, and the lock can't be turned on in the first place.
    fun afterCheck(onPassed: () -> Unit) {
        val activity = context.findFragmentActivity()
        if (!available || activity == null) {
            onPassed()
            return
        }
        scope.launch { if (org.inkstead.app.encryption.DeviceAuth.check(activity, offTitle, null)) onPassed() }
    }
    val lumen = org.inkstead.app.lumen.settings.LocalLumenSettings.current
    // Lumen: from its own strings, which have it in Arabic too.
    SettingsSectionHeader(stringResource(if (lumen) R.string.lumen_settings_app_lock else R.string.applock_title))
    Card(mark(SettingsTarget.AppLock)) {
        SettingSwitchRow(
            stringResource(R.string.applock_toggle),
            lockSettings.on,
            { on ->
                if (!on) {
                    afterCheck { lock.save(lock.settings.copy(on = false)) }
                } else {
                    // One check first, so nobody locks themselves out.
                    val activity = context.findFragmentActivity()
                    if (activity != null) {
                        scope.launch {
                            if (org.inkstead.app.encryption.DeviceAuth.check(activity, title, null)) lock.save(lock.settings.copy(on = true))
                        }
                    }
                }
            },
            "appLockToggle",
            detail = if (available) stringResource(R.string.applock_toggle_detail) else org.inkstead.app.encryption.noScreenLockText(),
            scope = SettingScope.ThisDevice,
            enabled = available || lockSettings.on,
        )
        HorizontalDivider(color = ink.outline)
        // Flow 8: "Lock after · Immediately" as a menu row inside App lock (a longer time asks for the screen lock, Z4).
        run {
            var afterMenu by remember { mutableStateOf(false) }
            val choices = org.inkstead.app.encryption.AppLockSettings.AFTER_CHOICES
            val labelOf: @Composable (Int) -> String = { minutes ->
                stringResource(if (minutes == 0) R.string.applock_immediately else org.inkstead.app.encryption.autoLockLabel(minutes))
            }
            val labels = choices.map { labelOf(it) }
            // A longer time makes the lock weaker: the screen lock first (Z4).
            fun choose(minutes: Int) {
                val longer = minutes != lockSettings.afterMinutes && (lockSettings.afterMinutes == 0 || minutes > lockSettings.afterMinutes)
                if (longer) afterCheck { lock.save(lock.settings.copy(afterMinutes = minutes)) } else lock.save(lockSettings.copy(afterMinutes = minutes))
            }
            // Lumen keeps this row: its board shows Lock after as a value row with a menu too.
            Box(mark(SettingsTarget.LockAfter)) {
                org.inkstead.inkdesign.InkSettingsValueRow(
                    title = stringResource(R.string.enc_lock_after),
                    value = labels[choices.indexOf(lockSettings.afterMinutes).coerceAtLeast(0)],
                    onClick = { afterMenu = true },
                    enabled = lockSettings.on,
                    modifier = Modifier.testTag("appLockAfter"),
                )
                org.inkstead.inkdesign.InkListMenu(
                    expanded = afterMenu,
                    onDismiss = { afterMenu = false },
                    items = choices.mapIndexed { i, minutes ->
                        org.inkstead.inkdesign.InkMenuItem.Tick(labels[i], lockSettings.afterMinutes == minutes) {
                            afterMenu = false
                            choose(minutes)
                        }
                    },
                )
            }
        }
        HorizontalDivider(color = ink.outline)
        SettingSwitchRow(
            stringResource(R.string.applock_quick_capture),
            lockSettings.quickCapture,
            { on -> lock.save(lockSettings.copy(quickCapture = on)) },
            "appLockQuickCapture",
            detail = stringResource(R.string.applock_quick_capture_footer),
            scope = SettingScope.ThisDevice,
            enabled = lockSettings.on,
        )
    }
    SettingsFootnote(stringResource(R.string.privacy_lock_footer), R.drawable.ic_lock)
    // M8: encrypted notes (SYN-23). Not offered by a core without them.
    val encryption = org.inkstead.app.encryption.LocalEncryption.current
    if (encryption != null && encryption.model.available) {
        Card(Modifier.padding(top = Spacing.s2).then(mark(SettingsTarget.Encryption))) {
            SettingsLinkRow(
                stringResource(R.string.enc_settings_title),
                links.encryption,
                "settingsEncryption",
                value = stringResource(org.inkstead.app.encryption.encryptionValue(encryption.model.status)),
            )
        }
    }
    SettingsSectionHeader(stringResource(R.string.privacy_preview))
    var preview by remember { mutableStateOf(false) }
    Card(mark(SettingsTarget.LockPreview)) {
        SettingsLinkRow(
            stringResource(R.string.privacy_see_what),
            { preview = true },
            "settingsLockPreview",
            detail = stringResource(R.string.privacy_see_what_detail),
        )
    }
    if (preview) LockPreview { preview = false }
    // Flow 8: "Usage data": what leaves this device, then the crash reports.
    SettingsSectionHeader(stringResource(R.string.privacy_usage))
    var leaves by remember { mutableStateOf(false) }
    Card(mark(SettingsTarget.Collects)) {
        SettingsLinkRow(stringResource(R.string.privacy_what_leaves), { pages?.invoke(SettingsPage.WhatLeaves) ?: run { leaves = true } }, "settingsWhatLeaves", detail = stringResource(R.string.privacy_usage_detail))
    }
    if (leaves) WhatLeavesDialog { leaves = false }
    // M9: crash reports, only with consent (PLT-14).
    // Flow 8: "Crash reports" is a row of Usage data that opens its page; without a page stack it stays inline.
    if (pages != null) {
        Card(Modifier.padding(top = Spacing.s2).then(mark(SettingsTarget.Crash))) {
            SettingsLinkRow(stringResource(R.string.privacy_leaves_crash_title), { pages(SettingsPage.CrashReports) }, "settingsCrashReports")
        }
    } else {
        Column(mark(SettingsTarget.Crash)) { org.inkstead.app.crash.CrashSettingsSection() }
    }
}

private tailrec fun android.content.Context.findFragmentActivity(): androidx.fragment.app.FragmentActivity? = when (this) {
    is androidx.fragment.app.FragmentActivity -> this
    is android.content.ContextWrapper -> baseContext.findFragmentActivity()
    else -> null
}

/**
 * Flow 8, General: "Add the Welcome notebook again". The core writes the sample the app bundles for
 * the first run, in the app's language, into the top of the library as a new copy ("Welcome to
 * Inkstead (2)"); the library lists it at once. Dimmed without the core.
 */
@Composable
private fun WelcomeNotebookRow() {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val repository = org.inkstead.app.editor.LocalInkRepository.current
    val scope = rememberCoroutineScope()
    val enabled = repository?.core?.isNative == true
    var busy by remember { mutableStateOf(false) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(enabled = enabled && !busy, role = Role.Button) {
                val repo = repository ?: return@clickable
                busy = true
                scope.launch {
                    val language = androidx.appcompat.app.AppCompatDelegate.getApplicationLocales().get(0)?.language
                        ?: java.util.Locale.getDefault().language
                    val app = context.applicationContext
                    val added = runCatching {
                        repo.io {
                            val json = org.inkstead.app.library.SampleNotebook.json(language) { lang ->
                                runCatching { app.assets.open("sample/$lang.json").bufferedReader().use { it.readText() } }.getOrNull()
                            } ?: error("No sample")
                            addSampleNotebook("", json)
                        }
                    }
                    busy = false
                    added.onSuccess { item ->
                        repo.changed()
                        android.widget.Toast.makeText(context, uiResources.getString(R.string.settings_welcome_notebook_added, item.name), android.widget.Toast.LENGTH_SHORT).show()
                    }.onFailure {
                        toast(context, R.string.settings_welcome_notebook_failed)
                    }
                }
            }
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag("settingsWelcomeNotebook"),
    ) {
        SettingTitle(
            stringResource(R.string.settings_welcome_notebook),
            Modifier.weight(1f),
            detail = stringResource(R.string.settings_welcome_notebook_detail),
            enabled = enabled,
        )
        Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
    }
}

/** A white card that holds the rows of a section. */
private fun toast(context: android.content.Context, text: Int) {
    android.widget.Toast.makeText(context, context.getString(text), android.widget.Toast.LENGTH_SHORT).show()
}

@Composable
private fun Card(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    // Lumen: the white card with its soft shadow on the grouped canvas.
    if (org.inkstead.app.lumen.settings.LocalLumenSettings.current) {
        org.inkstead.inkdesign.LumenCard(modifier.fillMaxWidth()) { content() }
        return
    }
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
internal fun languageLabel(choice: LanguageChoice): String = when (choice) {
    LanguageChoice.System -> stringResource(R.string.language_system)
    LanguageChoice.English -> "English"
    LanguageChoice.Dutch -> "Nederlands"
    LanguageChoice.Arabic -> "العربية"
}

@Composable
internal fun ChoiceRow(label: String, selected: Boolean, onClick: () -> Unit, tag: String, enabled: Boolean = true) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .selectable(selected = selected, enabled = enabled, role = Role.RadioButton, onClick = onClick)
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s1)
            .testTag(tag),
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = if (enabled) ink.onSurface else ink.onSurfaceMuted, modifier = Modifier.weight(1f))
        InkRadio(selected = selected, onClick = null, enabled = enabled)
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
private val SearchMark = org.inkstead.app.design.InkTokens.Ink.hlYellow

/** "What leaves this device" (flow 8, set_privacy_data): each part of Inkstead that can send anything, and when. */
@Composable
private fun WhatLeavesDialog(onDismiss: () -> Unit) {
    org.inkstead.app.design.InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.privacy_what_leaves)) },
        text = { WhatLeavesBody() },
        confirmButton = { org.inkstead.inkdesign.InkButton(stringResource(R.string.done), onDismiss, style = org.inkstead.inkdesign.InkButtonStyle.Quiet) },
    )
}

/** On Android 13+ with Lumen Settings on, the clickable Language row carries the title alone (no duplicate heading). */
internal fun lumenSingleLanguageRow(lumenSettings: Boolean, systemLanguagePicker: Boolean): Boolean =
    lumenSettings && systemLanguagePicker

/** "What leaves this device": the dialog's body and the Settings page's. */
@Composable
internal fun WhatLeavesBody() {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        Text(stringResource(R.string.privacy_leaves_intro), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
        listOf(
            R.string.privacy_leaves_sync_title to R.string.privacy_leaves_sync,
            R.string.privacy_leaves_ai_title to R.string.privacy_leaves_ai,
            R.string.privacy_leaves_crash_title to R.string.privacy_leaves_crash,
            R.string.privacy_leaves_speech_title to R.string.privacy_leaves_speech,
        ).forEach { (title, body) ->
            Column(Modifier.semantics(mergeDescendants = true) {}) {
                Text(stringResource(title), style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                Text(stringResource(body), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            }
        }
    }
}
