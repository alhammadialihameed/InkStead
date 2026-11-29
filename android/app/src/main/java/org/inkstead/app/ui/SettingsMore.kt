// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.Manifest
import android.content.Context
import android.os.Build
import android.text.format.DateFormat
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkSwitch
import org.json.JSONObject
import java.text.NumberFormat
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/*
 * The settings of flow 8 and flow 11 that this round adds: text size, tap timeout, the study
 * reminder and the streak, "Tips you have seen", the core's crates under Licenses, and what
 * "Restore <group> defaults" puts back for the groups whose settings live outside AppSettings.
 */

/** The core's Rust crates for Licenses, from assets/licenses/core-crates.json (tools/licenses). */
internal object CoreCrates {
    const val ASSET = "licenses/core-crates.json"

    fun parse(json: String): List<ThirdParty> {
        val crates = JSONObject(json).optJSONArray("crates") ?: return emptyList()
        return (0 until crates.length()).mapNotNull { i ->
            val c = crates.optJSONObject(i) ?: return@mapNotNull null
            val name = c.optString("name").takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            ThirdParty("$name ${c.optString("version")}".trim(), c.optString("license").ifEmpty { "–" })
        }
    }

    fun load(context: Context): List<ThirdParty> =
        runCatching { context.assets.open(ASSET).use { parse(it.readBytes().decodeToString()) } }.getOrDefault(emptyList())
}

/**
 * "Restore <group> defaults" (flow 8) for every group: AppSettings keeps most; the Markdown,
 * PDF and ePub, Audio and AI, Pen and Backup groups keep theirs elsewhere. Returns false for a
 * group with nothing to put back.
 */
internal object SettingsRestore {
    fun restore(context: Context, settings: AppSettings, group: SettingsGroup): Boolean = when (group) {
        SettingsGroup.Pen -> {
            val store = org.inkstead.app.canvas.CanvasPrefsStore(context)
            val defaults = org.inkstead.app.canvas.CanvasPrefs()
            store.save(defaults)
            org.inkstead.app.canvas.CanvasPrefsStore.changed(defaults)
            settings.restoreDefaults(group)
        }
        // Templates, daily notes, tasks, todo.txt, calendar.txt, slides and capture; each folder's
        // own default template is kept, as it belongs to the folder.
        SettingsGroup.Markdown -> {
            org.inkstead.app.knowledge.KnowledgeSettings.forApp(context).restoreDefaults()
            // The editor for new and opened notes is Simple again (#184).
            settings.editorModes.restoreDefault()
            true
        }
        // Each book's reading settings (theme, font, size, margins, scrolling).
        SettingsGroup.Documents -> {
            context.getSharedPreferences(READER_PREFS, Context.MODE_PRIVATE).edit().clear().apply()
            // And the group's own rows: new books' text size, the page strip, the scan offer, the two-finger tap.
            settings.restoreDefaults(group)
            true
        }
        // Recording, playback and transcription; the speech model that is chosen stays chosen.
        SettingsGroup.Audio -> {
            org.inkstead.app.audio.AudioPrefs(context).save(org.inkstead.app.audio.AudioSettings())
            val speech = org.inkstead.app.speech.SpeechPrefs(context)
            speech.save(org.inkstead.app.speech.SpeechSettings(model = speech.load().model))
            true
        }
        // The core's default: a backup every day, once a server is set up.
        SettingsGroup.Backup -> restoreBackup(context)
        else -> settings.restoreDefaults(group)
    }

    /** Whether the group has a Restore link at all. */
    fun offered(group: SettingsGroup): Boolean = when (group) {
        SettingsGroup.Backup -> org.inkstead.app.backup.BackupBridge.support != null
        SettingsGroup.Study, SettingsGroup.Privacy, SettingsGroup.About -> false
        else -> true
    }

    private fun restoreBackup(context: Context): Boolean {
        val repository = org.inkstead.app.editor.InkRepository.sharedOrNull() ?: return false
        val service = runCatching { org.inkstead.app.backup.BackupBridge.support?.service(repository.library) }.getOrNull() ?: return false
        val set = runCatching { service.settings().url.isNotEmpty() }.getOrDefault(false)
        if (!set) return true
        return runCatching {
            service.setSchedule(org.inkstead.app.backup.BackupSchedule.Daily)
            org.inkstead.app.backup.BackupRunner.schedule(context, org.inkstead.app.backup.BackupSchedule.Daily)
        }.isSuccess
    }

    private const val READER_PREFS = "inkstead-reader"
}

/** Settings › Appearance › Text size: a slider of five stops between a small and a large A. */
@Composable
internal fun TextSizeRow(settings: AppSettings) {
    val ink = LocalInkColors.current
    val stops = TextScale.STOPS
    var position by remember(settings.textScale) { mutableFloatStateOf(stops.indexOf(settings.textScale).coerceAtLeast(0).toFloat()) }
    val shown = stops[position.toInt().coerceIn(stops.indices)]
    val percent = NumberFormat.getPercentInstance().format(shown / 100.0)
    Column(Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s3).testTag("settingsAppTextSize")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            SettingTitle(
                stringResource(R.string.settings_text_size),
                Modifier.weight(1f),
                detail = stringResource(R.string.settings_text_size_detail),
                scope = SettingScope.FollowsYou,
            )
            Text(percent, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(start = Spacing.s2))
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Icon(painterResource(R.drawable.ic_text_size), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
            val label = stringResource(R.string.settings_text_size)
            org.inkstead.inkdesign.InkSlider(
                label = label,
                value = position,
                onValue = { position = it },
                onValueEnd = { settings.updateTextScale(stops[it.toInt().coerceIn(stops.indices)]) },
                valueText = percent,
                valueRange = 0f..(stops.size - 1).toFloat(),
                steps = stops.size - 2,
                showLabel = false,
                modifier = Modifier.weight(1f).testTag("settingsTextSizeSlider"),
            )
            Icon(painterResource(R.drawable.ic_text_size), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(24.dp))
        }
    }
}

/** Settings › Gestures and keyboard and Accessibility › Tap timeout. */
@Composable
internal fun TapTimeoutRow(settings: AppSettings, tag: String) {
    val choices = TapTimeout.entries
    SettingMenuRow(
        stringResource(R.string.settings_tap_timeout),
        listOf(R.string.tap_timeout_short, R.string.tap_timeout_normal, R.string.tap_timeout_long).map { stringResource(it) },
        choices.indexOf(settings.tapTimeout),
        { settings.updateTapTimeout(choices[it]) },
        tag,
        detail = stringResource(R.string.settings_tap_timeout_detail),
        scope = SettingScope.FollowsYou,
    )
}

/** Settings › Accessibility › Reduce motion: System / On / Off (flow 8; Off keeps animations whatever the system says). */
@Composable
internal fun ReduceMotionRow(settings: AppSettings) {
    SettingMenuRow(
        stringResource(R.string.a11y_reduce_motion),
        listOf(stringResource(R.string.reduce_motion_system), stringResource(R.string.reduce_motion_on), stringResource(R.string.reduce_motion_off)),
        settings.motionChoice,
        { settings.updateMotion(it) },
        "settingsReduceMotion",
        detail = stringResource(R.string.reduce_motion_detail),
        scope = SettingScope.FollowsYou,
    )
}

/**
 * Settings › PDF and ePub (owner-kept rows, flow 8): the text size a new book opens with, whether the PDF reader shows
 * its page strip, whether a scanned PDF offers to recognize its text, and what a two-finger tap does in a PDF.
 */
@Composable
internal fun DocumentsCard(settings: AppSettings) {
    val ink = LocalInkColors.current
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column {
            val sizes = NewBookText.choices
            SettingMenuRow(
                stringResource(R.string.docs_new_book_text),
                sizes.map { stringResource(R.string.docs_percent, it) },
                sizes.indexOf(settings.newBookTextPercent),
                { settings.updateNewBookTextPercent(sizes[it]) },
                "settingsNewBookText",
                detail = stringResource(R.string.docs_new_book_text_detail),
                scope = SettingScope.ThisDevice,
            )
            HorizontalDivider(color = ink.outline)
            SettingSwitchRow(
                stringResource(R.string.docs_page_strip),
                settings.pdfPageStrip,
                settings::updatePdfPageStrip,
                "settingsPdfPageStrip",
                scope = SettingScope.ThisDevice,
            )
            HorizontalDivider(color = ink.outline)
            SettingSwitchRow(
                stringResource(R.string.docs_offer_scan_text),
                settings.offerScanText,
                settings::updateOfferScanText,
                "settingsOfferScanText",
                detail = stringResource(R.string.docs_offer_scan_text_detail),
                scope = SettingScope.ThisDevice,
            )
            // Recognition languages: only where the build reads text in pictures.
            if (org.inkstead.app.scan.OcrBridge.available) {
                HorizontalDivider(color = ink.outline)
                OcrLanguagesRow(settings)
            }
            HorizontalDivider(color = ink.outline)
            val taps = PdfTwoFingerTap.entries
            SettingMenuRow(
                stringResource(R.string.docs_two_finger_tap),
                listOf(R.string.docs_tap_nothing, R.string.docs_tap_undo, R.string.docs_tap_strip).map { stringResource(it) },
                taps.indexOf(settings.pdfTwoFingerTap),
                { settings.updatePdfTwoFingerTap(taps[it]) },
                "settingsPdfTwoFingerTap",
                scope = SettingScope.ThisDevice,
            )
        }
    }
}

/**
 * Settings › PDF and ePub › Recognition languages (owner-kept rows, flow 8; flow 10's request): the languages text is
 * recognized in, in scans and photos, several at once; none ticked is automatic.
 */
@Composable
private fun OcrLanguagesRow(settings: AppSettings) {
    var picking by remember { mutableStateOf(false) }
    val chosen = settings.ocrLanguages
    val names = chosen.map { languageName(it) }
    SettingsLinkRow(
        stringResource(R.string.docs_ocr_languages),
        { picking = true },
        "settingsOcrLanguages",
        detail = stringResource(R.string.docs_ocr_languages_detail),
        value = if (names.isEmpty()) stringResource(R.string.docs_ocr_automatic) else names.joinToString(", "),
    )
    if (picking) OcrLanguagesDialog(settings) { picking = false }
}

/** The languages to tick for recognition (flow 8 and flow 10's scan): those the reader knows; none ticked is automatic. */
@Composable
internal fun OcrLanguagesDialog(settings: AppSettings, onClose: () -> Unit) {
    val chosen = settings.ocrLanguages
    val known = remember { org.inkstead.app.scan.OcrBridge.known() }
    var ticked by remember { mutableStateOf(chosen.toSet()) }
    org.inkstead.app.design.InkAlertDialog(
        onDismissRequest = onClose,
        modifier = Modifier.testTag("ocrLanguages"),
        title = { Text(stringResource(R.string.docs_ocr_languages)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                known.forEach { code ->
                    org.inkstead.inkdesign.InkCheckboxRow(
                        languageName(code),
                        code in ticked,
                        { on -> ticked = if (on) ticked + code else ticked - code },
                        modifier = Modifier.testTag("ocrLanguage-$code"),
                    )
                }
                Text(stringResource(R.string.docs_ocr_none_ticked), style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted)
            }
        },
        confirmButton = {
            org.inkstead.inkdesign.InkButton(stringResource(R.string.done), {
                settings.updateOcrLanguages(known.filter { it in ticked })
                onClose()
            }, style = org.inkstead.inkdesign.InkButtonStyle.Quiet, modifier = Modifier.testTag("ocrLanguagesDone"))
        },
        dismissButton = {
            org.inkstead.inkdesign.InkButton(stringResource(R.string.cancel), onClose, style = org.inkstead.inkdesign.InkButtonStyle.Quiet)
        },
    )
}

/** A language's name in the app's language ("Arabic", "العربية" in Arabic). */
@Composable
private fun languageName(code: String): String {
    val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
    return java.util.Locale.forLanguageTag(code).getDisplayName(locale).replaceFirstChar { it.titlecase(locale) }
}

/**
 * Settings › Accessibility › Increase contrast as System / On / Off (owner-kept rows, flow 8; spec 09 UI-22), as Reduce
 * motion: it follows the system's contrast by default. This device only.
 */
@Composable
internal fun ContrastRow(settings: AppSettings) {
    SettingMenuRow(
        stringResource(R.string.a11y_contrast),
        listOf(stringResource(R.string.reduce_motion_system), stringResource(R.string.reduce_motion_on), stringResource(R.string.reduce_motion_off)),
        settings.contrastChoice,
        { settings.updateContrastChoice(it) },
        "settingsContrast",
        detail = stringResource(R.string.a11y_contrast_detail),
        scope = SettingScope.ThisDevice,
    )
}

/** Settings › Study › Daily study (flow 8): the daily reminder and Show streak. */
@Composable
internal fun StudyDailyCard(settings: AppSettings) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val reminder = settings.studyReminder
    fun pickTime(start: StudyReminderTime) {
        android.app.TimePickerDialog(
            context,
            { _, h, m -> settings.updateStudyReminder(StudyReminderTime(h, m)) },
            start.hour,
            start.minute,
            DateFormat.is24HourFormat(context),
        ).show()
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) settings.updateStudyReminder(settings.studyReminder ?: StudyReminderTime.DEFAULT)
    }
    SettingsSectionHeader(stringResource(R.string.settings_daily_study), SettingScope.FollowsYou)
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column {
            val time = reminder?.let { formatTime(context, it) }
            val off = stringResource(R.string.study_reminder_off)
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(role = Role.Switch) {
                        if (reminder != null) {
                            settings.updateStudyReminder(null)
                        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !org.inkstead.app.study.StudyReminder.canNotify(context)) {
                            permission.launch(Manifest.permission.POST_NOTIFICATIONS)
                        } else {
                            settings.updateStudyReminder(StudyReminderTime.DEFAULT)
                        }
                    }
                    .semantics { stateDescription = time ?: off }
                    .heightIn(min = Size.hitTarget)
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                    .testTag("settingsStudyReminder"),
            ) {
                SettingTitle(
                    stringResource(R.string.study_reminder_setting),
                    Modifier.weight(1f),
                    detail = stringResource(R.string.study_reminder_detail),
                )
                InkSwitch(
                    checked = reminder != null,
                    onCheckedChange = null,
                    modifier = Modifier.padding(start = Spacing.s3),
                )
            }
            if (reminder != null && time != null) {
                HorizontalDivider(color = ink.outline)
                SettingsLinkRow(stringResource(R.string.study_reminder_time), { pickTime(reminder) }, "settingsStudyReminderTime", value = time)
            }
            HorizontalDivider(color = ink.outline)
            SettingSwitchRow(
                stringResource(R.string.settings_show_streak),
                settings.showStreak,
                settings::updateShowStreak,
                "settingsStreak",
                detail = stringResource(R.string.settings_show_streak_detail),
                scope = SettingScope.FollowsYou,
            )
        }
    }
}

private fun formatTime(context: Context, time: StudyReminderTime): String {
    val pattern = if (DateFormat.is24HourFormat(context)) "HH:mm" else "h:mm a"
    return java.time.LocalTime.of(time.hour, time.minute).format(DateTimeFormatter.ofPattern(pattern, context.resources.configuration.locales[0]))
}

/** The name of a tip in "Tips you have seen". */
private val TipId.title: Int
    get() = when (this) {
        TipId.TwoFingerUndo -> R.string.tips_seen_undo
        TipId.LassoDrag -> R.string.tips_seen_lasso
        TipId.WriteHint -> R.string.tips_seen_write
        TipId.BaseCellEdit -> R.string.tips_seen_base
        TipId.LiveMathOff -> R.string.tips_seen_live_math
    }

/** "N of M tips seen. Seen tips come back one by one." */
@Composable
internal fun tipsSeenLine(tips: Tips): String =
    stringResource(R.string.tips_seen_count, tips.seen.size, TipId.entries.size)

/** Settings › General › Tips you have seen (flow 11, Tips A4): each seen tip and when. */
@Composable
internal fun TipsSeenCard(tips: Tips) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    SettingsSectionHeader(stringResource(R.string.tips_seen_title))
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth().testTag("tipsSeen")) {
        Column {
            val list = tips.seenList
            if (list.isEmpty()) {
                Text(
                    stringResource(R.string.tips_seen_none),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
                )
            }
            val now = System.currentTimeMillis()
            val zone = ZoneId.systemDefault()
            list.forEachIndexed { i, tip ->
                if (i > 0) HorizontalDivider(color = ink.outline)
                val whenText = tip.atMs?.let { at ->
                    when (SeenWhen.day(at, now, zone)) {
                        SeenDay.Today -> stringResource(R.string.tips_seen_today)
                        SeenDay.Yesterday -> stringResource(R.string.tips_seen_yesterday)
                        SeenDay.Earlier -> java.time.Instant.ofEpochMilli(at).atZone(zone).toLocalDate()
                            .format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(androidx.compose.ui.platform.LocalConfiguration.current.locales[0]))
                    }
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .semantics(mergeDescendants = true) {}
                        .heightIn(min = Size.hitTarget)
                        .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                        .testTag("tipSeen-${tip.id.stored}"),
                ) {
                    Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.accent, modifier = Modifier.size(18.dp))
                    Text(
                        stringResource(tip.id.title),
                        style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Medium),
                        color = ink.onSurface,
                        modifier = Modifier.weight(1f).padding(horizontal = Spacing.s3),
                    )
                    if (whenText != null) Text(whenText, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                }
            }
        }
    }
}
