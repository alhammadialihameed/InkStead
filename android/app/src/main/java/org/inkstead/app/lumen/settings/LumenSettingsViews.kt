// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.ui.SettingsGroup
import org.inkstead.inkdesign.InkSearchField
import org.inkstead.app.ui.languageLabel
import org.inkstead.app.backup.BackupSchedule
import org.inkstead.app.lumen.library.overview
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.ai.EngineKind
import org.inkstead.app.ui.StartupChoice
import org.inkstead.app.ui.TapAction
import androidx.compose.foundation.border
import androidx.compose.foundation.Canvas
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalEink
import org.inkstead.inkdesign.LumenSettingsTileLook
import org.inkstead.inkdesign.LumenTones
import org.inkstead.app.ui.SettingsSearchResults
import org.inkstead.app.ui.SettingsTarget
import org.inkstead.app.ui.ThemeChoice
import org.inkstead.inkdesign.AppLockTokens
import org.inkstead.inkdesign.InkAppLock
import org.inkstead.inkdesign.InkLabelAction
import org.inkstead.inkdesign.InkSwitchRow
import org.inkstead.inkdesign.LumenBrandTile
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.LumenSettingsTile
import org.inkstead.inkdesign.LumenTileHue
import org.inkstead.inkdesign.SettingsRowsTokens
import org.inkstead.inkdesign.lumenSelected

/** Set by SettingsScreen when the Lumen look is on (LumenArea.Settings), read by the rows of its groups. */
val LocalLumenSettings = staticCompositionLocalOf { false }

/** The row inset of a divider in a Lumen card: past the tile, so the tiles stand in one column. */
private val DividerInset = 72.dp

/**
 * The leading column of Lumen Settings: the search field, then one continuous list with coloured tiles, and in a
 * debug build Developer last; the search results while there is a query (as the classic list). On a tablet [split] is
 * true and [selected] is the open group (null while Developer is open); on a phone a row opens its group on top, with
 * a chevron.
 */
@Composable
fun LumenSettingsGroupList(
    split: Boolean,
    selected: SettingsGroup?,
    developerOpen: Boolean,
    query: String,
    onQuery: (String) -> Unit,
    onSelect: (SettingsGroup) -> Unit,
    onPick: (SettingsTarget) -> Unit,
    onDeveloper: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    Column(modifier.testTag("lumenSettingsList")) {
        InkSearchField(
            query, onQuery, stringResource(R.string.settings_search), stringResource(R.string.clear_search),
            modifier = Modifier.padding(top = Spacing.s2), fieldModifier = Modifier.testTag("settingsSearch"), lumen = true,
        )
        if (query.isNotBlank()) {
            SettingsSearchResults(query, onPick)
            return@Column
        }
        LumenCard(Modifier.padding(top = Spacing.s3).fillMaxWidth().testTag("settingsCategories")) {
            LumenSettingsRoot.sections.flatten().forEachIndexed { index, group ->
                if (index > 0) CategoryDivider()
                LumenGroupRow(
                    title = stringResource(group.title),
                    detail = groupDetail(group),
                    icon = when (group) {
                        SettingsGroup.Pen -> R.drawable.ic_pencil
                        SettingsGroup.Audio -> R.drawable.ic_waveform
                        SettingsGroup.Study -> R.drawable.ic_sym_school
                        SettingsGroup.Sync -> R.drawable.ic_device
                        else -> group.icon
                    },
                    hue = group.lumenHue,
                    split = split,
                    on = split && selected == group,
                    tag = "settingsGroup-${group.name}",
                ) { onSelect(group) }
            }
            if (onDeveloper != null) {
                CategoryDivider()
                LumenGroupRow(
                    title = stringResource(R.string.lumen_settings_developer),
                    icon = R.drawable.ic_code,
                    hue = LumenTileHue.Gray,
                    split = split,
                    on = split && developerOpen,
                    tag = "settingsDeveloper",
                    onClick = onDeveloper,
                )
            }
        }
    }
}

@Composable
private fun CategoryDivider() {
    HorizontalDivider(color = SettingsRowsTokens.divider(LocalInkColors.current), modifier = Modifier.padding(start = DividerInset))
}

/** Read the choices directly so split screens update while the detail pane stays open. */
@Composable
private fun groupDetail(group: SettingsGroup): String? {
    val settings = org.inkstead.app.ui.LocalAppSettings.current ?: return null
    return when (group) {
        SettingsGroup.Appearance -> {
            val tone = stringResource(if (settings.theme == ThemeChoice.Paper) R.string.lumen_settings_paper else R.string.lumen_settings_blue)
            "$tone · " + stringResource(LumenThemeSegment.of(settings.theme).label)
        }
        SettingsGroup.Pen -> {
            val hand = when (settings.writingHand) {
                org.inkstead.app.ui.WritingHand.Left -> stringResource(R.string.hand_left)
                org.inkstead.app.ui.WritingHand.Right -> stringResource(R.string.hand_right)
                null -> null
            }
            val finger = stringResource(when (settings.fingerDrawing) {
                org.inkstead.app.ui.FingerDrawing.Automatic -> R.string.shell_finger_auto
                org.inkstead.app.ui.FingerDrawing.Always -> R.string.shell_finger_always
                org.inkstead.app.ui.FingerDrawing.Never -> R.string.shell_finger_never
            })
            listOfNotNull(hand, finger).joinToString(" · ")
        }
        SettingsGroup.Sync -> LocalInkRepository.current?.syncStatus?.let { status ->
            val state = org.inkstead.app.ui.sync.syncTitle(status)
            if (status.isOn && status.deviceCount > 0) {
                state + " · " + androidx.compose.ui.res.pluralStringResource(R.plurals.shell_devices, status.deviceCount, status.deviceCount)
            } else state
        }
        SettingsGroup.General -> languageLabel(settings.language) + " · " + stringResource(when (settings.startup) {
            StartupChoice.LastNotebook -> R.string.startup_last_notebook
            StartupChoice.Library -> R.string.startup_library
            StartupChoice.NewNote -> R.string.startup_new_note
        })
        SettingsGroup.Toolbar -> stringResource(R.string.lumen_settings_tools, settings.display.toolbar.tools.size)
        SettingsGroup.Gestures -> stringResource(R.string.gestures_two_finger) + " · " + stringResource(when (settings.twoFingerTap) {
            TapAction.Undo -> R.string.tap_undo
            TapAction.Redo -> R.string.tap_redo
            TapAction.Nothing -> R.string.tap_nothing
        })
        SettingsGroup.Markdown -> stringResource(if (settings.editorModes.deviceDefault == org.inkstead.app.markdown.EditorMode.Simple)
            R.string.md_editor_simple else R.string.md_editor_advanced)
        SettingsGroup.Documents -> stringResource(if (settings.documents.pageTurn == org.inkstead.app.reader.PdfPageTurn.Scroll)
            R.string.doc_set_page_turn_scroll else R.string.doc_set_page_turn_pages)
        SettingsGroup.Audio -> {
            val engine = LocalInkRepository.current?.overview {
                org.inkstead.app.ai.AiBridge.support?.service(this)?.engineConfig(null)?.engine
            }?.getOrNull()
            engine?.let {
                stringResource(R.string.privacy_leaves_ai_title) + " · " + stringResource(when (it) {
                    EngineKind.Off -> R.string.ai_off
                    EngineKind.System -> R.string.ai_system_model
                    EngineKind.Local -> R.string.ai_local_model
                    EngineKind.OwnKey -> R.string.ai_own_key
                    EngineKind.OwnServer -> R.string.ai_own_server
                })
            }
        }
        SettingsGroup.Study -> stringResource(R.string.lumen_settings_reminder,
            settings.studyReminder?.toString() ?: stringResource(R.string.study_reminder_off))
        SettingsGroup.Backup -> {
            val schedule = LocalInkRepository.current?.overview {
                org.inkstead.app.backup.BackupBridge.support?.service(this)?.settings()?.let {
                    if (it.isSetUp) it.schedule else BackupSchedule.Off
                }
            }?.getOrNull()
            schedule?.let { stringResource(when (it) {
                BackupSchedule.Off -> R.string.backup_schedule_off
                BackupSchedule.Daily -> R.string.backup_schedule_daily
                BackupSchedule.Weekly -> R.string.backup_schedule_weekly
            }) }
        }
        SettingsGroup.Privacy -> stringResource(if (org.inkstead.app.encryption.AppLockController.of(LocalContext.current).settings.on)
            R.string.lumen_settings_lock_on else R.string.lumen_settings_lock_off)
        SettingsGroup.Accessibility -> stringResource(R.string.a11y_text_size) + " · " + settings.textScale + "%"
        SettingsGroup.About -> org.inkstead.app.BuildConfig.VERSION_NAME
    }
}

@Composable
private fun LumenGroupRow(title: String, detail: String? = null, icon: Int, hue: LumenTileHue, split: Boolean, on: Boolean, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
        modifier = Modifier
            .fillMaxWidth()
            .lumenSelected(on, corner = 4.dp)
            .clip(RoundedCornerShape(4.dp))
            .clickable(role = if (split) Role.Tab else Role.Button, onClick = onClick)
            .then(if (split) Modifier.semantics { this.selected = on } else Modifier)
            .heightIn(min = 56.dp)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
            .testTag(tag),
    ) {
        if (LumenSettingsTileLook.isPlain(ink, LocalEink.current)) {
            LumenSettingsTile(painterResource(icon), hue, Modifier.size(40.dp).clip(CircleShape))
        } else Box(Modifier.size(40.dp).background(hue.fill, CircleShape), contentAlignment = Alignment.Center) {
            Icon(painterResource(icon), null, Modifier.size(22.dp), tint = InkTokens.light.surfaceRaised)
        }
        Column(Modifier.weight(1f)) {
            Text(
                title,
                style = MaterialTheme.typography.bodyLarge.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal),
                color = SettingsRowsTokens.title(ink),
            )
            if (detail != null) Text(detail, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        }
        if (!split) {
            Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = SettingsRowsTokens.chevron(ink), modifier = Modifier.size(18.dp))
        }
    }
}

/** The two paper colours use the existing light theme variants. */
@Composable
fun LumenThemeCard(theme: ThemeChoice, onPick: (ThemeChoice) -> Unit) {
    val ink = LocalInkColors.current
    val current = LumenThemeSegment.of(theme)
    Column(Modifier.padding(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        Row(Modifier.fillMaxWidth().selectableGroup(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            LumenThemeSegment.entries.forEach { segment ->
                val selected = current == segment
                LookChoice(stringResource(segment.label), selected, Modifier.weight(1f).testTag("lumenTheme-${segment.name}"),
                    { onPick(segment.theme(theme == ThemeChoice.Paper)) }) {
                    ThemeSample(segment)
                }
            }
        }
        if (current == LumenThemeSegment.Light) {
            Text(stringResource(R.string.lumen_settings_colour), style = MaterialTheme.typography.titleMedium, color = ink.accent)
            Row(Modifier.fillMaxWidth().selectableGroup(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                listOf(ThemeChoice.Light, ThemeChoice.Paper).forEach { choice ->
                    val paper = choice == ThemeChoice.Paper
                    val tint = if (LocalEink.current) ink.onSurface else if (paper) LumenTileHue.Brown.fill else ink.accent
                    val selected = theme == choice
                    val shape = RoundedCornerShape(18.dp)
                    Row(
                        Modifier.weight(1f).testTag(if (paper) "lumenWarmPaper" else "lumenBlue")
                            .clip(shape).background(if (selected) LumenTones.secondary(ink) else ink.surfaceGrouped)
                            .then(if (selected) Modifier.border(2.dp, ink.accent, shape) else Modifier)
                            .selectable(selected, role = Role.RadioButton, onClick = { onPick(choice) })
                            .heightIn(min = 56.dp).padding(10.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(Modifier.size(24.dp).background(tint, CircleShape))
                        Text(stringResource(if (paper) R.string.lumen_settings_paper else R.string.lumen_settings_blue),
                            style = MaterialTheme.typography.labelLarge)
                    }
                }
            }
        }
    }
}

@Composable
private fun LookChoice(label: String, on: Boolean, modifier: Modifier, select: () -> Unit, preview: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(20.dp)
    Column(
        modifier.clip(shape).background(if (on) LumenTones.secondary(ink) else ink.surfaceGrouped)
            .then(if (on) Modifier.border(2.dp, ink.accent, shape) else Modifier)
            .selectable(on, role = Role.RadioButton, onClick = select)
            .padding(horizontal = 8.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        preview()
        Text(label, style = MaterialTheme.typography.labelLarge, textAlign = TextAlign.Center,
            color = if (on) LumenTones.onSecondary(ink) else ink.onSurface)
    }
}

@Composable
private fun ThemeSample(segment: LumenThemeSegment) {
    val shape = RoundedCornerShape(12.dp)
    val ink = LocalInkColors.current
    Canvas(Modifier.fillMaxWidth().height(76.dp).clip(shape).border(1.dp, ink.outline, shape)) {
        val split = when (segment) {
            LumenThemeSegment.Light -> size.width
            LumenThemeSegment.Dark -> 0f
            LumenThemeSegment.Automatic -> size.width / 2
        }
        drawRect(InkTokens.dark.surface)
        drawRect(InkTokens.light.surfaceRaised, size = Size(split, size.height))
        listOf(0.52f, 0.64f, 0.40f).forEachIndexed { index, length ->
            val start = size.width * 0.18f
            val end = start + length * size.width
            val y = size.height * (0.30f + 0.15f * index)
            val alpha = if (index == 0) 1f else 0.35f
            if (start < split) drawLine(InkTokens.light.onSurface, Offset(start, y), Offset(minOf(split, end), y), 4.dp.toPx(), alpha = alpha)
            if (end > split) drawLine(InkTokens.dark.onSurface, Offset(maxOf(start, split), y), Offset(end, y), 4.dp.toPx(), alpha = alpha)
        }
    }
}

/**
 * Settings › Developer (debug builds only): one switch per Lumen area of this device, Extra places last with what it
 * brings back. With the `lumen.all` launch extra on, a line says so: those areas are on for this start whatever their
 * switch says, all but Extra places.
 */
@Composable
fun LumenDeveloperPage(flags: LumenFlags, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier.testTag("lumenDeveloper")) {
        if (flags.allOnForThisRun) {
            Text(
                stringResource(R.string.lumen_settings_all_on),
                style = MaterialTheme.typography.bodyMedium,
                color = SettingsRowsTokens.hint(ink),
                modifier = Modifier.padding(start = Spacing.s1, end = Spacing.s1, top = Spacing.s4),
            )
        }
        LumenCard(Modifier.fillMaxWidth().padding(top = Spacing.s4)) {
            LumenDeveloper.areas.forEachIndexed { i, area ->
                if (i > 0) HorizontalDivider(color = SettingsRowsTokens.divider(ink))
                InkSwitchRow(
                    stringResource(LumenDeveloper.title(area)),
                    flags.isOn(area),
                    { on -> flags.set(area, on) },
                    modifier = Modifier.testTag("lumenFlag-${area.key}"),
                    hint = if (area == LumenArea.ExtraPlaces) stringResource(R.string.lumen_area_extra_places_detail) else null,
                )
            }
        }
        Text(
            stringResource(R.string.lumen_settings_developer_footer),
            style = MaterialTheme.typography.bodySmall,
            color = SettingsRowsTokens.hint(ink),
            modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s2, bottom = Spacing.s6),
        )
    }
}

/** The title of the Developer page's detail pane or top app bar. */
@Composable
fun lumenDeveloperTitle(): String = stringResource(R.string.lumen_settings_developer)

/**
 * The app lock's cover in Lumen: a token-only reskin of the lock screen (decision 2 of the Lumen plan). The Lumen
 * Arch tile instead of the lock circle, one filled Unlock, and Quick note as the quiet other way, only when quick
 * capture is allowed while locked (the same rule the capture screen keeps). As opaque as the classic cover: every
 * touch stops here, nothing of the app shows through, and TalkBack hears only the cover.
 */
@Composable
fun LumenLockCover(onUnlock: () -> Unit, onQuickNote: (() -> Unit)?) {
    val lockedTitle = stringResource(R.string.applock_locked_title)
    val ink = LocalInkColors.current
    org.inkstead.app.encryption.LockCoverBarIcons(AppLockTokens.screen(ink))
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(AppLockTokens.screen(ink))
            // Every touch stops here, without a nameless button for TalkBack (UI-20).
            .pointerInput(Unit) { awaitPointerEventScope { while (true) awaitPointerEvent().changes.forEach { it.consume() } } }
            .semantics { paneTitle = lockedTitle }
            .testTag("appLockScreen"),
    ) {
        InkAppLock(
            title = lockedTitle,
            line = stringResource(R.string.applock_locked_message),
            unlock = InkLabelAction(stringResource(R.string.enc_unlock), onClick = onUnlock),
            others = listOfNotNull(onQuickNote?.let { InkLabelAction(stringResource(R.string.lumen_settings_quick_note), onClick = it) }),
            mark = { LumenBrandTile(76.dp, Modifier.testTag("lumenLockMark")) },
            modifier = Modifier.testTag("lumenLockCover"),
        )
    }
}

/** Opens a quick note from the lock cover: the capture screen, which shows nothing of the library while locked. */
@Composable
fun rememberLockQuickNote(): () -> Unit {
    val context = LocalContext.current
    return { context.startActivity(org.inkstead.app.capture.QuickCaptureActivity.intent(context, "note", "app")) }
}
