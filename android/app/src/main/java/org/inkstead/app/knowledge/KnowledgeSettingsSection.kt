// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.inkdesign.lumenCard
import org.inkstead.app.lumen.knowledge.knowledgeOn
import androidx.annotation.StringRes
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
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
import androidx.compose.ui.text.style.TextDirection
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.KnowledgeSettings.Companion as K
import org.inkstead.inkdesign.InkSwitch

/*
 * The M6 settings (MD-11 to MD-22, LRN-01, 02, 11 to 14, ORG-14): one section file, included
 * from the settings screen with one line. Synced keys live in the library's settings, so they
 * follow the library to other devices; "On this device" keys stay here.
 */

private sealed interface Row {
    val key: String
    val label: Int

    data class Toggle(override val key: String, @StringRes override val label: Int) : Row
    data class Choice(override val key: String, @StringRes override val label: Int, val options: List<Pair<String, Int>>) : Row
    data class Field(override val key: String, @StringRes override val label: Int, val number: Boolean = false, val ltr: Boolean = false) : Row
}

private class Group(@StringRes val title: Int, val rows: List<Row>)

private val GROUPS = listOf(
    Group(
        R.string.kb_settings_blocks,
        listOf(
            Row.Toggle(K.RENDER_MATH, R.string.kb_set_render_math),
            Row.Toggle(K.RENDER_DIAGRAMS, R.string.kb_set_render_diagrams),
            Row.Toggle(K.DIAGRAM_THEME_FOLLOWS, R.string.kb_set_diagram_theme),
            Row.Toggle(K.CODE_LINE_NUMBERS, R.string.kb_set_code_line_numbers),
            Row.Toggle(K.CODE_WRAP, R.string.kb_set_code_wrap),
            Row.Choice(K.CODE_TAB_WIDTH, R.string.kb_set_code_tab_width, listOf("2" to R.string.kb_two, "4" to R.string.kb_four, "8" to R.string.kb_eight)),
            Row.Toggle(K.STACK_COLUMNS, R.string.kb_set_stack_columns),
        ),
    ),
    Group(
        R.string.kb_settings_daily,
        listOf(
            Row.Field(K.TEMPLATES_FOLDER, R.string.kb_set_templates_folder),
            Row.Field(K.DAILY_FOLDER, R.string.kb_set_daily_folder),
            Row.Field(K.DAILY_FORMAT, R.string.kb_set_daily_format, ltr = true),
            Row.Field(K.DAILY_TEMPLATE, R.string.kb_set_daily_template),
            Row.Field(K.DAILY_DAY_START, R.string.kb_set_day_start, ltr = true),
            Row.Toggle(K.DAILY_ON_LAUNCH, R.string.kb_set_daily_on_launch),
            Row.Toggle(K.DAILY_INK_BLOCK, R.string.kb_set_daily_ink_block),
        ),
    ),
    Group(
        R.string.kb_settings_tasks,
        listOf(
            Row.Toggle(K.TASKS_NATURAL_LANGUAGE, R.string.kb_set_natural_language),
            Row.Choice(K.TASKS_SYNTAX, R.string.kb_set_task_syntax, listOf("emoji" to R.string.kb_syntax_emoji, "dataview" to R.string.kb_syntax_dataview)),
            Row.Field(K.TASKS_REMINDER_TIME, R.string.kb_set_reminder_time, ltr = true),
            Row.Toggle(K.REMIND_HERE, R.string.kb_set_remind_here),
            Row.Toggle(K.CHECKLIST_MOVE_CHECKED, R.string.kb_set_move_checked),
            Row.Toggle(K.CHECKLIST_COLLAPSE_CHECKED, R.string.kb_set_collapse_checked),
            Row.Toggle(K.CHECKLIST_STRIKE, R.string.kb_set_strike_checked),
        ),
    ),
    Group(
        R.string.kb_settings_txt,
        listOf(
            Row.Field(K.TODO_PATH, R.string.kb_set_todo_path, ltr = true),
            Row.Field(K.TODO_DONE_PATH, R.string.kb_set_done_path, ltr = true),
            Row.Toggle(K.TODO_CREATION_DATE, R.string.kb_set_creation_date),
            Row.Toggle(K.TODO_HIDE_FUTURE, R.string.kb_set_hide_future),
            Row.Toggle(K.TODO_REMIND_DUE, R.string.kb_set_remind_due),
            Row.Field(K.CALENDAR_PATH, R.string.kb_set_calendar_path, ltr = true),
            Row.Toggle(K.CALENDAR_REMINDERS, R.string.kb_set_calendar_reminders),
            Row.Field(K.CALENDAR_LEAD, R.string.kb_set_calendar_lead, number = true),
            Row.Toggle(K.CALENDAR_HIJRI, R.string.kb_set_hijri),
        ),
    ),
    Group(
        R.string.kb_settings_slides,
        listOf(
            Row.Choice(K.SLIDES_ASPECT, R.string.kb_set_aspect, listOf("16:9" to R.string.kb_aspect_16_9, "16:10" to R.string.kb_aspect_16_10, "4:3" to R.string.kb_aspect_4_3)),
            Row.Choice(K.SLIDES_THEME, R.string.kb_set_slide_theme, listOf("default" to R.string.kb_theme_light, "dark" to R.string.kb_theme_dark, "contrast" to R.string.kb_theme_contrast)),
            Row.Field(K.SLIDES_INK_FADE, R.string.kb_set_ink_fade, number = true),
            Row.Choice(K.PRESENT_ON_EXTERNAL, R.string.kb_set_external, listOf("ask" to R.string.kb_external_ask, "always" to R.string.kb_external_always, "never" to R.string.kb_external_never)),
        ),
    ),
    Group(
        R.string.kb_quick_capture,
        listOf(
            Row.Choice(K.CAPTURE_TYPE, R.string.kb_set_capture_type, listOf("note" to R.string.kb_capture_type, "notebook" to R.string.kb_capture_write)),
            Row.Toggle(K.CAPTURE_LOCK_SCREEN, R.string.kb_set_capture_lock_screen),
            Row.Toggle(K.CAPTURE_OPEN_AFTER, R.string.kb_set_capture_open_after),
        ),
    ),
)

/** The M6 groups of the settings screen, in the style of the groups around them. */
@Composable
fun KnowledgeSettingsSection() {
    val context = LocalContext.current
    val settings = remember { KnowledgeSettings.forApp(context) }
    var editing by remember { mutableStateOf<Row.Field?>(null) }
    GROUPS.forEach { group -> SettingsGroup(settings, group) { editing = it } }
    editing?.let { field ->
        TextPromptDialog(
            title = stringResource(field.label),
            label = stringResource(field.label),
            initial = settings[field.key],
            confirm = stringResource(R.string.kb_save),
            onDismiss = { editing = null },
        ) { value ->
            editing = null
            val clean = value.trim()
            if (field.number && clean.toIntOrNull() == null) return@TextPromptDialog
            settings.set(field.key, clean)
        }
    }
}

@Composable
private fun SettingsGroup(settings: KnowledgeSettings, group: Group, onEdit: (Row.Field) -> Unit) {
    val ink = LocalInkColors.current
    org.inkstead.app.ui.SettingsSectionHeader(stringResource(group.title), org.inkstead.app.ui.SettingScope.FollowsYou)
    Surface(
        color = ink.surfaceRaised,
        shape = if (knowledgeOn) MaterialTheme.shapes.extraLarge else MaterialTheme.shapes.large,
        modifier = if (knowledgeOn) Modifier.fillMaxWidth().lumenCard() else Modifier.fillMaxWidth(),
    ) {
        Column {
            group.rows.forEachIndexed { i, row ->
                if (i > 0) HorizontalDivider(color = ink.outline)
                when (row) {
                    is Row.Toggle -> ToggleRow(settings, row)
                    is Row.Choice -> ChoiceRow(settings, row)
                    is Row.Field -> FieldRow(settings, row, onEdit)
                }
            }
        }
    }
}

@Composable
private fun RowFrame(label: Int, modifier: Modifier, trailing: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2),
    ) {
        Text(stringResource(label), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f).padding(end = Spacing.s3))
        trailing()
    }
}

@Composable
private fun ToggleRow(settings: KnowledgeSettings, row: Row.Toggle) {
    val ink = LocalInkColors.current
    val on = settings.bool(row.key)
    RowFrame(row.label, Modifier.clickable(role = Role.Switch) { settings.set(row.key, !on) }.testTag("setting-${row.key}")) {
        InkSwitch(
            checked = on,
            onCheckedChange = null,
        )
    }
}

@Composable
private fun ChoiceRow(settings: KnowledgeSettings, row: Row.Choice) {
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    val current = row.options.firstOrNull { it.first == settings[row.key] } ?: row.options.first()
    RowFrame(row.label, Modifier.clickable(role = Role.DropdownList) { open = true }.testTag("setting-${row.key}")) {
        Box {
            Text(stringResource(current.second), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
            InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                row.options.forEach { (value, label) ->
                    DropdownMenuItem(
                        text = { Text(stringResource(label)) },
                        trailingIcon = { if (value == current.first) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                        onClick = {
                            open = false
                            settings.set(row.key, value)
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun FieldRow(settings: KnowledgeSettings, row: Row.Field, onEdit: (Row.Field) -> Unit) {
    val ink = LocalInkColors.current
    val value = settings[row.key]
    RowFrame(row.label, Modifier.clickable(role = Role.Button) { onEdit(row) }.testTag("setting-${row.key}")) {
        Text(
            value.ifEmpty { stringResource(R.string.kb_none) },
            style = MaterialTheme.typography.bodyLarge.copy(textDirection = if (row.ltr) TextDirection.Ltr else TextDirection.Content),
            color = ink.onSurfaceMuted,
            maxLines = 1,
        )
    }
}
