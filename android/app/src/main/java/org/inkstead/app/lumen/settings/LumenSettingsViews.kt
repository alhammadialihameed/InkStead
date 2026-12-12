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
import org.inkstead.app.ui.SettingsSearchField
import org.inkstead.app.ui.SettingsSearchResults
import org.inkstead.app.ui.SettingsTarget
import org.inkstead.app.ui.ThemeChoice
import org.inkstead.app.ui.ThemePreview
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
        SettingsSearchField(query, onQuery)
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
                    icon = group.icon,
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
        SettingsGroup.Appearance -> stringResource(when (settings.theme) {
            ThemeChoice.Light -> R.string.theme_light
            ThemeChoice.Dark -> R.string.theme_dark
            ThemeChoice.Paper -> R.string.theme_paper
            ThemeChoice.System -> R.string.theme_system
        })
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
        SettingsGroup.Sync -> org.inkstead.app.editor.LocalInkRepository.current?.let { org.inkstead.app.ui.sync.syncTitle(it.syncStatus) }
        SettingsGroup.General -> stringResource(R.string.settings_language_and_startup)
        SettingsGroup.Toolbar -> stringResource(R.string.display_customize_toolbar)
        SettingsGroup.Gestures -> stringResource(R.string.settings_keyboard_shortcuts)
        SettingsGroup.Markdown -> stringResource(R.string.graph_show_daily_notes)
        SettingsGroup.Documents -> stringResource(R.string.doc_set_page_turn)
        SettingsGroup.Audio -> stringResource(R.string.privacy_leaves_speech_title)
        SettingsGroup.Study -> stringResource(R.string.timer_study_timer)
        SettingsGroup.Backup -> stringResource(R.string.ex_export_library)
        SettingsGroup.Privacy -> stringResource(R.string.lumen_settings_app_lock)
        SettingsGroup.Accessibility -> stringResource(R.string.a11y_talkback) + " · " + stringResource(R.string.a11y_text_size)
        SettingsGroup.About -> stringResource(R.string.about_licenses)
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
        LumenSettingsTile(painterResource(icon), hue, Modifier.size(40.dp).clip(CircleShape))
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

/**
 * Settings › Appearance › Theme in Lumen: Light, Dark and Automatic as three page previews, and on Light the warm paper
 * look as a switch. [onPick] is the classic cards' call (AppSettings.updateTheme through the theme crossfade).
 */
@Composable
fun LumenThemeCard(theme: ThemeChoice, onPick: (ThemeChoice) -> Unit) {
    val ink = LocalInkColors.current
    val shown = LumenThemeSegment.of(theme)
    val paper = theme == ThemeChoice.Paper
    Column {
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().padding(Spacing.s3).selectableGroup(),
        ) {
            LumenThemeSegment.entries.forEach { segment ->
                val on = segment == shown
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier
                        .weight(1f)
                        .lumenSelected(on, corner = 20.dp)
                        .clip(RoundedCornerShape(20.dp))
                        .selectable(selected = on, role = Role.RadioButton) { if (!on) onPick(segment.theme(paper)) }
                        .padding(Spacing.s2)
                        .testTag("lumenTheme-${segment.name}"),
                ) {
                    ThemePreview(
                        segment.preview,
                        Modifier.fillMaxWidth().height(64.dp).clip(RoundedCornerShape(12.dp)).background(ink.surfaceSunken),
                    )
                    Text(
                        stringResource(segment.label),
                        style = MaterialTheme.typography.bodyMedium.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal),
                        color = ink.onSurface,
                        textAlign = TextAlign.Center,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
        if (shown == LumenThemeSegment.Light) {
            HorizontalDivider(color = SettingsRowsTokens.divider(ink))
            InkSwitchRow(
                stringResource(R.string.lumen_settings_warm_paper),
                paper,
                { on -> onPick(LumenThemeSegment.withPaper(theme, on)) },
                modifier = Modifier.testTag("lumenWarmPaper"),
                hint = stringResource(R.string.lumen_settings_warm_paper_detail),
            )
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
