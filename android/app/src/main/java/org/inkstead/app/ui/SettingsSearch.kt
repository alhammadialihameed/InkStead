// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import java.text.Normalizer
import org.inkstead.app.lumen.settings.lumenHue
import org.inkstead.inkdesign.lumenCard
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSearchField

/** Where a search result leads: a group of Settings (flow 8), whose name shows above the result. */
enum class SettingsTarget(val group: SettingsGroup) {
    Language(SettingsGroup.General),
    Startup(SettingsGroup.General),
    Resume(SettingsGroup.General),
    Location(SettingsGroup.General),
    Welcome(SettingsGroup.General),
    WelcomeNotebook(SettingsGroup.General),
    Tips(SettingsGroup.General),
    Theme(SettingsGroup.Appearance),
    DarkPages(SettingsGroup.Appearance),
    TextSize(SettingsGroup.Appearance),
    EyeComfort(SettingsGroup.Appearance),
    Eink(SettingsGroup.Appearance),
    WritingHand(SettingsGroup.Pen),
    Finger(SettingsGroup.Pen),
    Palm(SettingsGroup.Pen),
    StrokePrediction(SettingsGroup.Pen),
    Pressure(SettingsGroup.Pen),
    FingerHeld(SettingsGroup.Pen),
    PenTest(SettingsGroup.Pen),
    Pen(SettingsGroup.Pen),
    Toolbar(SettingsGroup.Toolbar),
    FingerTaps(SettingsGroup.Gestures),
    TapTimeout(SettingsGroup.Gestures),
    Shortcuts(SettingsGroup.Gestures),
    Notes(SettingsGroup.Markdown),
    Documents(SettingsGroup.Documents),
    Audio(SettingsGroup.Audio),
    Ai(SettingsGroup.Audio),
    StudyDaily(SettingsGroup.Study),
    Study(SettingsGroup.Study),
    Sync(SettingsGroup.Sync),
    Devices(SettingsGroup.Sync),
    Backup(SettingsGroup.Backup),
    Encryption(SettingsGroup.Privacy),
    AppLock(SettingsGroup.Privacy),
    LockAfter(SettingsGroup.Privacy),
    LockPreview(SettingsGroup.Privacy),
    Collects(SettingsGroup.Privacy),
    Crash(SettingsGroup.Privacy),
    Accessibility(SettingsGroup.Accessibility),
    Contrast(SettingsGroup.Accessibility),
    ReduceMotion(SettingsGroup.Accessibility),
    AnnounceTool(SettingsGroup.Accessibility),
    AnnounceRemote(SettingsGroup.Accessibility),
    ReadHandwriting(SettingsGroup.Accessibility),
    About(SettingsGroup.About),
    Licenses(SettingsGroup.About);

    /** The group's name, shown above the result. */
    @get:StringRes val place: Int get() = group.title
}

/** One thing Settings search finds: its name, extra words it answers to, and where it is. */
data class SettingsEntry(@StringRes val title: Int, val target: SettingsTarget, @StringRes val synonyms: Int? = null)

/**
 * The settings search finds (UI-03 item 3), the same list on the iPad and HarmonyOS: the groups and
 * the main settings in them. Synonyms are translated, so "dark" finds Theme in English and "donker"
 * in Dutch.
 */
val SETTINGS_INDEX: List<SettingsEntry> = listOf(
    SettingsEntry(R.string.settings_language, SettingsTarget.Language, R.string.syn_language),
    SettingsEntry(R.string.settings_open_at_startup, SettingsTarget.Startup, R.string.syn_startup),
    SettingsEntry(R.string.settings_resume, SettingsTarget.Resume, R.string.syn_resume),
    SettingsEntry(R.string.location_title, SettingsTarget.Location, R.string.syn_location),
    SettingsEntry(R.string.settings_welcome_tour, SettingsTarget.Welcome, R.string.syn_welcome),
    SettingsEntry(R.string.settings_welcome_notebook, SettingsTarget.WelcomeNotebook, R.string.syn_welcome_notebook),
    SettingsEntry(R.string.settings_show_tips, SettingsTarget.Tips, R.string.syn_tips),
    SettingsEntry(R.string.settings_show_tips_again, SettingsTarget.Tips, R.string.syn_tips),
    SettingsEntry(R.string.tips_seen_title, SettingsTarget.Tips, R.string.syn_tips),
    SettingsEntry(R.string.settings_theme, SettingsTarget.Theme, R.string.syn_theme),
    SettingsEntry(R.string.settings_dark_pages, SettingsTarget.DarkPages, R.string.syn_theme),
    SettingsEntry(R.string.settings_text_size, SettingsTarget.TextSize, R.string.syn_text_size),
    SettingsEntry(R.string.display_eye_comfort, SettingsTarget.EyeComfort, R.string.syn_eye),
    SettingsEntry(R.string.display_eink, SettingsTarget.Eink, R.string.syn_eink),
    SettingsEntry(R.string.settings_writing_hand, SettingsTarget.WritingHand, R.string.syn_hand),
    SettingsEntry(R.string.settings_draw_finger, SettingsTarget.Finger, R.string.syn_finger),
    SettingsEntry(R.string.settings_palm, SettingsTarget.Palm, R.string.syn_palm),
    SettingsEntry(R.string.settings_stroke_prediction, SettingsTarget.StrokePrediction, R.string.syn_stroke_prediction),
    SettingsEntry(R.string.settings_pressure_curve, SettingsTarget.Pressure, R.string.syn_pressure),
    SettingsEntry(R.string.settings_finger_held, SettingsTarget.FingerHeld),
    SettingsEntry(R.string.settings_finger_master, SettingsTarget.FingerHeld),
    SettingsEntry(R.string.settings_check_pen, SettingsTarget.PenTest, R.string.syn_pen_test),
    SettingsEntry(R.string.settings_group_pen, SettingsTarget.Pen, R.string.syn_pen),
    SettingsEntry(R.string.cv_set_hold_for_shape, SettingsTarget.Pen),
    // PEN-35, as Apple's "Circle to select" entry.
    SettingsEntry(R.string.cv_set_circle_select, SettingsTarget.Pen, R.string.syn_circle_select),
    SettingsEntry(R.string.cv_set_scribble, SettingsTarget.Pen),
    SettingsEntry(R.string.cv_set_lasso_rect, SettingsTarget.Pen),
    SettingsEntry(R.string.cv_set_ruler_unit, SettingsTarget.Pen),
    SettingsEntry(R.string.cv_set_laser_trail, SettingsTarget.Pen),
    SettingsEntry(R.string.cv_set_typing_text_box, SettingsTarget.Pen),
    SettingsEntry(R.string.cv_set_side_hold, SettingsTarget.Pen),
    SettingsEntry(R.string.display_toolbar, SettingsTarget.Toolbar, R.string.syn_toolbar),
    SettingsEntry(R.string.gestures_two_finger, SettingsTarget.FingerTaps, R.string.syn_finger_tap),
    SettingsEntry(R.string.gestures_three_finger, SettingsTarget.FingerTaps, R.string.syn_finger_tap),
    SettingsEntry(R.string.settings_tap_timeout, SettingsTarget.TapTimeout, R.string.syn_tap_timeout),
    SettingsEntry(R.string.settings_keyboard_shortcuts, SettingsTarget.Shortcuts, R.string.syn_shortcuts),
    SettingsEntry(R.string.settings_page_notes, SettingsTarget.Notes, R.string.syn_notes),
    SettingsEntry(R.string.kb_settings_blocks, SettingsTarget.Notes),
    SettingsEntry(R.string.kb_settings_daily, SettingsTarget.Notes),
    SettingsEntry(R.string.kb_settings_tasks, SettingsTarget.Notes),
    SettingsEntry(R.string.kb_settings_txt, SettingsTarget.Notes),
    SettingsEntry(R.string.kb_settings_slides, SettingsTarget.Notes),
    SettingsEntry(R.string.settings_group_documents, SettingsTarget.Documents, R.string.syn_documents),
    SettingsEntry(R.string.doc_set_book_text, SettingsTarget.Documents, R.string.syn_documents),
    SettingsEntry(R.string.doc_set_page_turn, SettingsTarget.Documents, R.string.syn_documents),
    SettingsEntry(R.string.doc_set_show_page_strip, SettingsTarget.Documents, R.string.syn_documents),
    SettingsEntry(R.string.doc_set_offer_ocr, SettingsTarget.Documents, R.string.syn_documents),
    SettingsEntry(R.string.doc_set_two_finger_tap, SettingsTarget.Documents, R.string.syn_documents),
    SettingsEntry(R.string.settings_page_audio, SettingsTarget.Audio, R.string.syn_audio),
    SettingsEntry(R.string.audio_set_quality, SettingsTarget.Audio),
    SettingsEntry(R.string.audio_set_lead_in, SettingsTarget.Audio),
    SettingsEntry(R.string.audio_set_speed, SettingsTarget.Audio),
    SettingsEntry(R.string.speech_settings_voice, SettingsTarget.Audio),
    SettingsEntry(R.string.speech_settings_transcription, SettingsTarget.Audio),
    SettingsEntry(R.string.speech_settings_models, SettingsTarget.Audio),
    SettingsEntry(R.string.ai_speech_and_ai, SettingsTarget.Ai),
    SettingsEntry(R.string.study_reminder_setting, SettingsTarget.StudyDaily, R.string.syn_reminder),
    SettingsEntry(R.string.settings_show_streak, SettingsTarget.StudyDaily, R.string.syn_streak),
    SettingsEntry(R.string.timer_settings, SettingsTarget.Study, R.string.syn_timer),
    SettingsEntry(R.string.settings_sync_and_devices, SettingsTarget.Sync, R.string.syn_sync),
    SettingsEntry(R.string.sync_devices, SettingsTarget.Devices, R.string.syn_devices),
    SettingsEntry(R.string.backup_title, SettingsTarget.Backup, R.string.syn_backup),
    SettingsEntry(R.string.enc_settings_title, SettingsTarget.Encryption, R.string.syn_encryption),
    SettingsEntry(R.string.applock_toggle, SettingsTarget.AppLock, R.string.syn_applock),
    SettingsEntry(R.string.enc_lock_after, SettingsTarget.LockAfter, R.string.syn_lock_after),
    SettingsEntry(R.string.privacy_see_what, SettingsTarget.LockPreview, R.string.syn_lock_preview),
    SettingsEntry(R.string.privacy_usage, SettingsTarget.Collects, R.string.syn_usage),
    SettingsEntry(R.string.crash_settings, SettingsTarget.Crash, R.string.syn_crash),
    SettingsEntry(R.string.a11y_text_size, SettingsTarget.Accessibility, R.string.syn_text_size),
    SettingsEntry(R.string.a11y_contrast, SettingsTarget.Contrast, R.string.syn_contrast),
    SettingsEntry(R.string.a11y_reduce_motion, SettingsTarget.ReduceMotion, R.string.syn_motion),
    SettingsEntry(R.string.a11y_announce_tool, SettingsTarget.AnnounceTool, R.string.syn_announce_tool),
    SettingsEntry(R.string.a11y_announce_remote, SettingsTarget.AnnounceRemote, R.string.syn_announce_remote),
    SettingsEntry(R.string.a11y_read_handwriting, SettingsTarget.ReadHandwriting, R.string.syn_read_handwriting),
    SettingsEntry(R.string.about_app_version, SettingsTarget.About, R.string.syn_about),
    SettingsEntry(R.string.about_license, SettingsTarget.About, R.string.syn_about),
    SettingsEntry(R.string.about_licenses, SettingsTarget.Licenses, R.string.syn_licenses),
)

object SettingsSearch {
    /** Lowercase, without accents or Arabic vowel marks, so "theme" finds "Thème" and "خط" finds "خطّ". */
    fun normalize(text: String): String =
        Normalizer.normalize(text.lowercase(), Normalizer.Form.NFD).replace(Regex("\\p{Mn}+"), "")

    /** True when every word of [query] is somewhere in [text] (the name, the place and the synonyms). */
    fun matches(query: String, text: String): Boolean {
        val words = normalize(query).split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (words.isEmpty()) return false
        val hay = normalize(text)
        return words.all { hay.contains(it) }
    }

    /** The entries for [query], in the order of the settings, each name once. */
    fun <T> search(query: String, entries: List<T>, text: (T) -> String, title: (T) -> String): List<T> =
        entries.filter { matches(query, text(it)) }.distinctBy(title)

    /** The most results the list shows, as in the design (flow 8). */
    const val MAX_HITS = 8

    /**
     * The results for [query] as the design shows them: names that start with it first, then names
     * that hold it, then the ones found through another word ([others]: the synonyms and the place);
     * at most [MAX_HITS].
     */
    fun <T> hits(
        query: String,
        entries: List<T>,
        text: (T) -> String,
        title: (T) -> String,
        others: (T) -> String,
    ): List<SettingsHit<T>> {
        val trimmed = query.trim()
        val words = trimmed.split(Regex("\\s+")).filter { it.isNotEmpty() }
        return search(query, entries, text, title)
            .map { e ->
                val name = title(e)
                val mark = mark(trimmed, name) ?: words.firstNotNullOfOrNull { mark(it, name) }
                val synonym = if (mark == null) synonymWord(words, others(e)) else null
                SettingsHit(e, name, mark, synonym)
            }
            .sortedBy { hit -> hit.mark?.let { if (it.first == 0) 0 else 1 } ?: 2 }
            .take(MAX_HITS)
    }

    /** Where [word] is in [title], without case or accents; null when it is not there. */
    fun mark(word: String, title: String): IntRange? {
        val needle = normalize(word)
        if (needle.isEmpty()) return null
        // Fold the title one character at a time, so a place in it maps back to the original.
        val folded = StringBuilder()
        val from = ArrayList<Int>()
        title.forEachIndexed { i, c ->
            normalize(c.toString()).forEach { f ->
                folded.append(f)
                from.add(i)
            }
        }
        val at = folded.indexOf(needle)
        if (at < 0) return null
        return from[at]..from[at + needle.length - 1]
    }

    /**
     * The other word a result was found by, in lowercase as the prototype shows it: the first word in
     * [text] that starts with a word of the query, or else holds one.
     */
    fun synonymWord(words: List<String>, text: String): String? {
        val candidates = text.lowercase().split(Regex("[\\s,،.()]+")).filter { it.isNotEmpty() }
        val query = words.map(::normalize)
        return candidates.firstOrNull { c -> query.any { normalize(c).startsWith(it) } }
            ?: candidates.firstOrNull { c -> query.any { normalize(c).contains(it) } }
    }
}

/** One result as the list shows it: the setting, its name, the part of it the query matched, or else the other word it was found by. */
data class SettingsHit<T>(val item: T, val title: String, val mark: IntRange?, val synonym: String?)

/** The search field above the groups of Settings. */
@Composable
fun SettingsSearchField(query: String, onQuery: (String) -> Unit) {
    val lumen = LocalAppSettings.current?.lumen?.settings == true
    InkSearchField(
        query,
        onQuery,
        stringResource(R.string.settings_search),
        stringResource(R.string.clear_search),
        modifier = Modifier.padding(top = Spacing.s2),
        fieldModifier = Modifier.testTag("settingsSearch"),
        lumen = lumen,
    )
}

/**
 * The results for [query], as in the design (flow 8): how many there are, then per result where it
 * is above its name, the part of the name that matched marked, or the other word it was found by.
 * A tap jumps there.
 */
@Composable
fun SettingsSearchResults(query: String, onPick: (SettingsTarget) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val hits = SettingsSearch.hits(
        query,
        SETTINGS_INDEX,
        text = { e ->
            listOfNotNull(uiResources.getString(e.title), uiResources.getString(e.target.place), e.synonyms?.let { uiResources.getString(it) }).joinToString(" ")
        },
        title = { e -> uiResources.getString(e.title) },
        others = { e -> listOfNotNull(e.synonyms?.let { uiResources.getString(it) }, uiResources.getString(e.target.place)).joinToString(", ") },
    )
    if (hits.isEmpty()) {
        val words = listOf(R.string.settings_search_try_1, R.string.settings_search_try_2, R.string.settings_search_try_3).map { stringResource(it) }
        val sentence = stringResource(R.string.settings_search_none, words[0], words[1], words[2])
        Text(
            buildAnnotatedString {
                append(sentence)
                words.forEach { w ->
                    val at = sentence.indexOf(w)
                    if (at >= 0) addStyle(SpanStyle(color = ink.onSurface, fontWeight = FontWeight.SemiBold), at, at + w.length)
                }
            },
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            modifier = Modifier
                .padding(top = Spacing.s4)
                .fillMaxWidth()
                .background(ink.surfaceSunken, RoundedCornerShape(Radius.m))
                .padding(Spacing.s3)
                .testTag("settingsSearchNone"),
        )
        return
    }
    Text(
        pluralStringResource(R.plurals.settings_search_count, hits.size, hits.size, query.trim()),
        style = MaterialTheme.typography.labelMedium,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s6, bottom = Spacing.s2).semantics { heading() }.testTag("settingsSearchCount"),
    )
    // Lumen (LumenArea.Settings): the results on a Lumen card, each with its group's tile.
    val lumen = org.inkstead.app.lumen.settings.LocalLumenSettings.current
    val card = if (lumen) Modifier.fillMaxWidth().lumenCard() else Modifier.fillMaxWidth()
    Surface(color = if (lumen) androidx.compose.ui.graphics.Color.Transparent else ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = card) {
        Column {
            hits.forEachIndexed { i, hit ->
                val e = hit.item
                if (i > 0) HorizontalDivider(color = ink.outline)
                androidx.compose.foundation.layout.Row(
                    verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
                    horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(Spacing.s4),
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(role = Role.Button) { onPick(e.target) }
                        .heightIn(min = Size.hitTarget)
                        .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                        .testTag("settingsHit-${e.target.name}"),
                ) {
                if (lumen) {
                    val group = e.target.group
                    org.inkstead.inkdesign.LumenSettingsTile(
                        androidx.compose.ui.res.painterResource(group.icon),
                        group.lumenHue,
                    )
                }
                Column(Modifier.weight(1f)) {
                    // A page's own entry has no place above it, as on the iPad and HarmonyOS.
                    val place = stringResource(e.target.place)
                    if (place != hit.title) Text(place, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    Text(
                        buildAnnotatedString {
                            append(hit.title)
                            hit.mark?.let { addStyle(SpanStyle(background = InkTokens.Ink.hlYellow, color = InkTokens.Ink.inkBlack), it.first, it.last + 1) }
                        },
                        style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Medium),
                        color = ink.onSurface,
                    )
                    hit.synonym?.let {
                        Text(stringResource(R.string.settings_search_matches, it), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                }
                }
            }
        }
    }
}
