// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import java.text.Normalizer
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

/** Where a search result leads: a group on the first page, a page of its own, or another screen. */
enum class SettingsTarget(@StringRes val place: Int) {
    General(R.string.settings_general),
    Appearance(R.string.settings_appearance),
    Display(R.string.display_this_device),
    Pen(R.string.settings_page_pen),
    Notes(R.string.settings_page_notes),
    Audio(R.string.settings_page_audio),
    Study(R.string.timer_settings),
    Sync(R.string.settings_sync_and_devices),
    Location(R.string.settings_sync_and_devices),
    Backup(R.string.settings_sync_and_devices),
    Encryption(R.string.settings_privacy),
    AppLock(R.string.settings_privacy),
    Crash(R.string.settings_privacy),
    About(R.string.settings_about),
}

/** One thing Settings search finds: its name, extra words it answers to, and where it is. */
data class SettingsEntry(@StringRes val title: Int, val target: SettingsTarget, @StringRes val synonyms: Int? = null)

/**
 * The settings search finds (UI-03 item 3), the same list on the iPad and HarmonyOS: every row of
 * the first page, the pages, and the main settings on them. Synonyms are translated, so "dark"
 * finds Theme in English and "donker" in Dutch.
 */
val SETTINGS_INDEX: List<SettingsEntry> = listOf(
    SettingsEntry(R.string.settings_language, SettingsTarget.General, R.string.syn_language),
    SettingsEntry(R.string.onb_show_again, SettingsTarget.General, R.string.syn_welcome),
    SettingsEntry(R.string.settings_theme, SettingsTarget.Appearance, R.string.syn_theme),
    SettingsEntry(R.string.settings_dark_pages, SettingsTarget.Appearance, R.string.syn_theme),
    SettingsEntry(R.string.display_eye_comfort, SettingsTarget.Display, R.string.syn_eye),
    SettingsEntry(R.string.display_toolbar, SettingsTarget.Display, R.string.syn_toolbar),
    SettingsEntry(R.string.display_eink, SettingsTarget.Display, R.string.syn_eink),
    SettingsEntry(R.string.settings_page_pen, SettingsTarget.Pen, R.string.syn_pen),
    SettingsEntry(R.string.cv_set_hold_for_shape, SettingsTarget.Pen),
    SettingsEntry(R.string.cv_set_scribble, SettingsTarget.Pen),
    SettingsEntry(R.string.cv_set_lasso_rect, SettingsTarget.Pen),
    SettingsEntry(R.string.cv_set_ruler_unit, SettingsTarget.Pen),
    SettingsEntry(R.string.cv_set_laser_trail, SettingsTarget.Pen),
    SettingsEntry(R.string.cv_set_typing_text_box, SettingsTarget.Pen),
    SettingsEntry(R.string.cv_set_side_hold, SettingsTarget.Pen),
    SettingsEntry(R.string.settings_page_notes, SettingsTarget.Notes, R.string.syn_notes),
    SettingsEntry(R.string.kb_settings_blocks, SettingsTarget.Notes),
    SettingsEntry(R.string.kb_settings_daily, SettingsTarget.Notes),
    SettingsEntry(R.string.kb_settings_tasks, SettingsTarget.Notes),
    SettingsEntry(R.string.kb_settings_txt, SettingsTarget.Notes),
    SettingsEntry(R.string.kb_settings_slides, SettingsTarget.Notes),
    SettingsEntry(R.string.settings_page_audio, SettingsTarget.Audio, R.string.syn_audio),
    SettingsEntry(R.string.audio_set_quality, SettingsTarget.Audio),
    SettingsEntry(R.string.audio_set_lead_in, SettingsTarget.Audio),
    SettingsEntry(R.string.audio_set_speed, SettingsTarget.Audio),
    SettingsEntry(R.string.speech_settings_voice, SettingsTarget.Audio),
    SettingsEntry(R.string.speech_settings_transcription, SettingsTarget.Audio),
    SettingsEntry(R.string.speech_settings_models, SettingsTarget.Audio),
    SettingsEntry(R.string.ai_speech_and_ai, SettingsTarget.Audio),
    SettingsEntry(R.string.timer_settings, SettingsTarget.Study, R.string.syn_timer),
    SettingsEntry(R.string.settings_sync_and_devices, SettingsTarget.Sync, R.string.syn_sync),
    SettingsEntry(R.string.location_title, SettingsTarget.Location, R.string.syn_location),
    SettingsEntry(R.string.backup_title, SettingsTarget.Backup, R.string.syn_backup),
    SettingsEntry(R.string.enc_settings_title, SettingsTarget.Encryption, R.string.syn_encryption),
    SettingsEntry(R.string.applock_title, SettingsTarget.AppLock, R.string.syn_applock),
    SettingsEntry(R.string.crash_settings, SettingsTarget.Crash, R.string.syn_crash),
    SettingsEntry(R.string.about_app_version, SettingsTarget.About, R.string.syn_about),
    SettingsEntry(R.string.about_license, SettingsTarget.About, R.string.syn_about),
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
}

/** The search field at the top of the first Settings page. */
@Composable
fun SettingsSearchField(query: String, onQuery: (String) -> Unit) {
    val ink = LocalInkColors.current
    OutlinedTextField(
        value = query,
        onValueChange = onQuery,
        placeholder = { Text(stringResource(R.string.settings_search)) },
        leadingIcon = { Icon(painterResource(R.drawable.ic_search), contentDescription = null, modifier = Modifier.size(20.dp)) },
        trailingIcon = if (query.isEmpty()) null else {
            {
                IconButton(onClick = { onQuery("") }) {
                    Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.cancel))
                }
            }
        },
        singleLine = true,
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        shape = MaterialTheme.shapes.large,
        colors = OutlinedTextFieldDefaults.colors(
            focusedContainerColor = ink.surfaceSunken,
            unfocusedContainerColor = ink.surfaceSunken,
            focusedBorderColor = ink.accent,
            unfocusedBorderColor = ink.surfaceSunken,
        ),
        modifier = Modifier.fillMaxWidth().padding(top = Spacing.s2).testTag("settingsSearch"),
    )
}

/** The results for [query]: the setting's name and where it is; a tap jumps there. */
@Composable
fun SettingsSearchResults(query: String, onPick: (SettingsTarget) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val hits = SettingsSearch.search(
        query,
        SETTINGS_INDEX,
        text = { e ->
            listOfNotNull(context.getString(e.title), context.getString(e.target.place), e.synonyms?.let { context.getString(it) }).joinToString(" ")
        },
        title = { e -> context.getString(e.title) },
    )
    if (hits.isEmpty()) {
        Text(
            stringResource(R.string.settings_search_none, query.trim()),
            style = MaterialTheme.typography.bodyLarge,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s6).testTag("settingsSearchNone"),
        )
        return
    }
    Text(
        stringResource(R.string.settings_search_results),
        style = MaterialTheme.typography.labelMedium,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s6, bottom = Spacing.s2).semantics { heading() },
    )
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column {
            hits.forEachIndexed { i, e ->
                if (i > 0) HorizontalDivider(color = ink.outline)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(role = Role.Button) { onPick(e.target) }
                        .heightIn(min = Size.hitTarget)
                        .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                        .testTag("settingsHit-${e.target.name}"),
                ) {
                    Text(stringResource(e.title), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                    Text(stringResource(e.target.place), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
            }
        }
    }
}
