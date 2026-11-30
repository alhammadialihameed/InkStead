// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.inkdesign.CalendarTokens
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.KbChip
import org.inkstead.app.knowledge.KbIconButton
import org.inkstead.app.knowledge.TaskFields
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalTime
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.time.temporal.WeekFields
import java.util.Locale
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.mayOpenWindow

/**
 * The date and reminder picker (flow 9, Reminder A1): a popover at the task's line with the month
 * on one side and on the other the quick days (Today, Tomorrow, the day after, Next week), Remind
 * me (None, 9:00, 13:00, 18:00, Other in steps of 15 minutes), Repeat (Never, Daily, Weekly,
 * Monthly, Custom) and Priority (None, High, Medium, Low); under them the task line as it will be
 * written, Clear and Done. A notebook task keeps them with its checkbox on the page, which the
 * note under them says. [anchor] is the line's bounds in the window; null centres it. On a narrow
 * window the two sides stack.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TaskDatePicker(
    title: String,
    kind: TaskPickerModel.Kind,
    initial: TaskFields,
    anchor: IntRect?,
    markedDays: Set<LocalDate>,
    preview: ((TaskFields) -> String?)?,
    previewLabel: String,
    notebookNote: String?,
    onDismiss: () -> Unit,
    onDone: (TaskFields) -> Unit,
    /** Where "Other" starts: Settings › Notes and tasks › reminder time. */
    otherTime: LocalTime = LocalTime.of(16, 0),
) {
    if (!mayOpenWindow()) return
    val config = LocalConfiguration.current
    val wide = config.screenWidthDp >= 720
    val positioner = remember(anchor) { PickerPosition(anchor) }
    Popup(
        popupPositionProvider = positioner,
        onDismissRequest = onDismiss,
        properties = PopupProperties(focusable = true, dismissOnClickOutside = true),
    ) {
        val maxH = (config.screenHeightDp - 32).dp
        PickerCard(title, kind, initial, wide, markedDays, preview, previewLabel, notebookNote, otherTime, onDismiss, onDone, Modifier.heightIn(max = maxH))
    }
}

/** Under the anchor, else over it, else as low as fits; centred when there is no anchor. */
private class PickerPosition(val anchor: IntRect?) : PopupPositionProvider {
    override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset {
        val a = anchor
        val margin = 16
        val maxX = (windowSize.width - popupContentSize.width - margin).coerceAtLeast(margin)
        val maxY = (windowSize.height - popupContentSize.height - margin).coerceAtLeast(margin)
        if (a == null) return IntOffset(((windowSize.width - popupContentSize.width) / 2).coerceAtLeast(0), ((windowSize.height - popupContentSize.height) / 2).coerceAtLeast(0))
        val x = if (layoutDirection == LayoutDirection.Rtl) a.left else a.right - popupContentSize.width
        val below = a.bottom + 8
        val above = a.top - 8 - popupContentSize.height
        val y = when {
            below + popupContentSize.height <= windowSize.height - margin -> below
            above >= margin -> above
            else -> maxY
        }
        return IntOffset(x.coerceIn(margin, maxX), y.coerceIn(margin, maxY))
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PickerCard(
    title: String,
    kind: TaskPickerModel.Kind,
    initial: TaskFields,
    wide: Boolean,
    markedDays: Set<LocalDate>,
    preview: ((TaskFields) -> String?)?,
    previewLabel: String,
    notebookNote: String?,
    otherTime: LocalTime,
    onDismiss: () -> Unit,
    onDone: (TaskFields) -> Unit,
    modifier: Modifier,
) {
    val ink = LocalInkColors.current
    val locale = LocalConfiguration.current.locales[0]
    val firstDay = WeekFields.of(locale).firstDayOfWeek
    val today = LocalDate.now()
    var model by remember { mutableStateOf(TaskPickerModel.of(kind, initial)) }
    var month by remember { mutableStateOf(YearMonth.from(model.due ?: today)) }
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val shape = RoundedCornerShape(InkTokens.Radius.l)
    val summary = (model.due?.let { TaskDisplay.due(context, it, today) } ?: stringResource(R.string.kb_no_date)) +
        (model.time?.let { ", " + TaskDates.clock(it) } ?: "")
    Column(
        modifier = modifier
            .widthIn(max = if (wide) 640.dp else 400.dp)
            .shadow(12.dp, shape)
            .background(ink.surfaceRaised, shape)
            .border(1.dp, ink.outline, shape)
            .semantics { paneTitle = uiResources.getString(R.string.kb_task_date) }
            .testTag("taskPicker"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s1, top = Spacing.s1)) {
            Icon(painterResource(R.drawable.ic_kb_calendar), contentDescription = null, tint = ink.accent, modifier = Modifier.size(16.dp))
            Text(
                "${title.ifBlank { stringResource(R.string.kb_task) }} · $summary",
                style = MaterialTheme.typography.labelLarge,
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f).padding(start = Spacing.s2),
            )
            KbIconButton(R.drawable.ic_close, stringResource(R.string.close), tag = "pickerClose", onClick = onDismiss)
        }
        Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState())) {
            val calendar: @Composable (Modifier) -> Unit = { m ->
                Column(m) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(TaskDisplay.monthYear(month.atDay(1)), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
                        KbIconButton(R.drawable.ic_chevron_left, stringResource(R.string.kb_previous_month)) { month = month.minusMonths(1) }
                        KbIconButton(R.drawable.ic_chevron_right, stringResource(R.string.kb_next_month)) { month = month.plusMonths(1) }
                    }
                    PickerGrid(month, firstDay, locale, model.due, today, markedDays) { d ->
                        model = model.pickDay(d)
                    }
                }
            }
            val options: @Composable (Modifier) -> Unit = { m ->
                Column(m, verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                    QuickDays(today, firstDay, model.due) { d ->
                        model = model.pickDay(d)
                        month = YearMonth.from(d)
                    }
                    // A handwritten task keeps them too, in its checkbox's task map on the page.
                    RemindRow(model, today, otherTime) { model = it }
                    RepeatRow(model, today) { model = it }
                    PriorityRow(model) { model = it }
                }
            }
            if (wide) {
                Row(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2), horizontalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                    calendar(Modifier.width(248.dp))
                    options(Modifier.weight(1f))
                }
            } else {
                Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                    options(Modifier.fillMaxWidth())
                    calendar(Modifier.fillMaxWidth())
                }
            }
        }
        HorizontalDivider(color = ink.outline)
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        ) {
            Column(Modifier.weight(1f)) {
                val line = preview?.invoke(model.fields(initial))
                when {
                    notebookNote != null -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        Icon(painterResource(R.drawable.ic_kb_pen), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(14.dp))
                        Text(notebookNote, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                    line != null -> {
                        Text(previewLabel, style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
                        Text(
                            line,
                            // A line of the file reads left to right whatever the app's language.
                            style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace, textDirection = TextDirection.Ltr),
                            color = ink.onSurface,
                            maxLines = 3,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier
                                .padding(top = 2.dp)
                                .background(ink.surfaceSunken, RoundedCornerShape(InkTokens.Radius.s))
                                .padding(horizontal = Spacing.s2, vertical = Spacing.s1)
                                .testTag("pickerLine"),
                        )
                    }
                }
            }
            InkButton(stringResource(R.string.kb_clear), { model = model.clear() }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("pickerClear"))
            InkButton(stringResource(R.string.done), { onDone(model.fields(initial)) }, modifier = Modifier.heightIn(min = InkTokens.Size.hitTarget).testTag("pickerDone"))
        }
    }
}

/** The quick days as cards: the name over the date ("Tomorrow" over "Sun 8"). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun QuickDays(today: LocalDate, firstDay: DayOfWeek, selected: LocalDate?, onPick: (LocalDate) -> Unit) {
    val days = TaskDates.quickDays(today, firstDay)
    val labels = listOf(
        stringResource(R.string.kb_today) to TaskDisplay.weekdayDay(days[0]),
        stringResource(R.string.kb_tomorrow) to TaskDisplay.weekdayDay(days[1]),
        TaskDisplay.weekdayLong(days[2]).replaceFirstChar { it.titlecase() } to TaskDisplay.weekdayMonthDay(days[2]),
        stringResource(R.string.kb_next_week) to TaskDisplay.weekdayMonthDay(days[3]),
    )
    val tags = listOf("pickToday", "pickTomorrow", "pickDayAfter", "pickNextWeek")
    FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        days.forEachIndexed { i, d ->
            Option(selected = selected == d, tag = tags[i], modifier = Modifier.widthIn(min = 92.dp), onClick = { onPick(d) }) { color ->
                Column {
                    Text(labels[i].first, style = MaterialTheme.typography.labelLarge, color = color, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                    Text(labels[i].second, style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun RemindRow(model: TaskPickerModel, today: LocalDate, otherTime: LocalTime, onChange: (TaskPickerModel) -> Unit) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
        SmallCaps(stringResource(R.string.kb_remind_me))
        FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Option(selected = model.time == null, tag = "remindNone", onClick = { onChange(model.pickTime(null, today)) }) { c ->
                Text(stringResource(R.string.kb_none), style = MaterialTheme.typography.labelLarge, color = c)
            }
            TaskDates.presetTimes.forEach { t ->
                Option(selected = model.time == t && !model.other, tag = "remind${t.hour}", onClick = { onChange(model.pickTime(t, today)) }) { c ->
                    Text(TaskDates.clock(t), style = MaterialTheme.typography.labelLarge, color = c)
                }
            }
            Option(selected = model.other, tag = "remindOther", onClick = { onChange(model.pickOther(otherTime, today)) }) { c ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Icon(painterResource(R.drawable.ic_kb_clock), contentDescription = null, tint = c, modifier = Modifier.size(14.dp))
                    Text(stringResource(R.string.kb_other), style = MaterialTheme.typography.labelLarge, color = c)
                }
            }
        }
        if (model.other && model.time != null) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                StepButton("−", stringResource(R.string.kb_earlier)) { onChange(model.step(-15)) }
                Text(
                    TaskDates.clock(model.time),
                    style = MaterialTheme.typography.titleMedium,
                    color = ink.onSurface,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.widthIn(min = 64.dp).testTag("reminderTime"),
                )
                StepButton("+", stringResource(R.string.kb_later_time)) { onChange(model.step(15)) }
                Text(stringResource(R.string.kb_steps_15), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun RepeatRow(model: TaskPickerModel, today: LocalDate, onChange: (TaskPickerModel) -> Unit) {
    val ink = LocalInkColors.current
    val choice = model.repeatChoice
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
        SmallCaps(stringResource(R.string.kb_repeat))
        val labels = listOf(R.string.kb_never, R.string.kb_daily_short, R.string.kb_weekly_short, R.string.kb_monthly_short, R.string.kb_custom)
        Segmented(TaskPickerModel.Repeat.entries.map { stringResource(labels[it.ordinal]) }, choice.ordinal, tagPrefix = "repeat") { i ->
            onChange(model.pickRepeat(TaskPickerModel.Repeat.entries[i], today))
        }
        if (choice == TaskPickerModel.Repeat.Custom) {
            val custom = model.custom
            if (custom == null) {
                // A rule the picker cannot step ("every monday") stays as it is.
                Text(model.repeat.orEmpty(), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
            } else {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    StepButton("−", stringResource(R.string.kb_fewer)) { onChange(model.setCustom(custom.first - 1, custom.second)) }
                    Text(
                        pluralStringResource(unitPlural(custom.second), custom.first, custom.first),
                        style = MaterialTheme.typography.bodyLarge,
                        color = ink.onSurface,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.widthIn(min = 120.dp).testTag("customRepeat"),
                    )
                    StepButton("+", stringResource(R.string.kb_more)) { onChange(model.setCustom(custom.first + 1, custom.second)) }
                }
                FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    TaskPickerModel.Unit.entries.forEach { u ->
                        KbChip(pluralStringResource(unitWord(u), 2), selected = custom.second == u) { onChange(model.setCustom(custom.first, u)) }
                    }
                }
            }
        }
    }
}

internal fun unitPlural(u: TaskPickerModel.Unit): Int = when (u) {
    TaskPickerModel.Unit.Day -> R.plurals.kb_every_days
    TaskPickerModel.Unit.Week -> R.plurals.kb_every_weeks
    TaskPickerModel.Unit.Month -> R.plurals.kb_every_months
    TaskPickerModel.Unit.Year -> R.plurals.kb_every_years
}

private fun unitWord(u: TaskPickerModel.Unit): Int = when (u) {
    TaskPickerModel.Unit.Day -> R.plurals.kb_unit_days
    TaskPickerModel.Unit.Week -> R.plurals.kb_unit_weeks
    TaskPickerModel.Unit.Month -> R.plurals.kb_unit_months
    TaskPickerModel.Unit.Year -> R.plurals.kb_unit_years
}

@Composable
private fun PriorityRow(model: TaskPickerModel, onChange: (TaskPickerModel) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
        SmallCaps(stringResource(R.string.kb_priority))
        val choices = TaskPickerModel.priorityChoices
        // T1 (Ali 2026-11-27): todo.txt letters on every source (A high, B medium, C low); the file keeps its own syntax.
        val labels = listOf(R.string.kb_none, R.string.kb_priority_a, R.string.kb_priority_b, R.string.kb_priority_c)
        val current = choices.indexOf(TaskPickerModel.priorityChoice(model.priority))
        Segmented(labels.map { stringResource(it) }, current, tagPrefix = "priority", flags = choices.map { priorityColorOf(it) }) { i ->
            val pick = choices[i]
            // Highest stays highest and lowest stays lowest while their choice is kept.
            onChange(model.copy(priority = if (TaskPickerModel.priorityChoice(model.priority) == pick) model.priority else pick))
        }
    }
}

/** The flag color of a priority: red, amber, blue; null for none. */
@Composable
fun priorityColorOf(priority: Int): Color? {
    val ink = LocalInkColors.current
    return when (priority) {
        1, 2 -> ink.danger
        3 -> ink.warning
        4, 5 -> InkTokens.Ink.inkBlue
        else -> null
    }
}

@Composable
private fun SmallCaps(text: String) {
    Text(
        text.uppercase(LocalConfiguration.current.locales[0]),
        style = MaterialTheme.typography.labelSmall.copy(letterSpacing = 0.6.sp),
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.semantics { heading() },
    )
}

/** A choice on the accent container while picked, outlined otherwise. */
@Composable
private fun Option(selected: Boolean, tag: String, modifier: Modifier = Modifier, onClick: () -> Unit, content: @Composable (Color) -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(InkTokens.Radius.m)
    Box(
        contentAlignment = Alignment.CenterStart,
        modifier = modifier
            .heightIn(min = InkTokens.Size.hitTarget)
            .clip(shape)
            .background(if (selected) ink.accentContainer else ink.surfaceRaised, shape)
            .then(if (selected) Modifier else Modifier.border(1.dp, ink.outline, shape))
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(horizontal = Spacing.s3, vertical = Spacing.s1)
            .testTag(tag),
    ) {
        content(if (selected) ink.onAccentContainer else ink.onSurface)
    }
}

/** A row of choices on a sunken track, the picked one raised (Main's Repeat and Priority). */
@Composable
private fun Segmented(labels: List<String>, selected: Int, tagPrefix: String, flags: List<Color?> = emptyList(), onPick: (Int) -> Unit) {
    val ink = LocalInkColors.current
    val track = RoundedCornerShape(InkTokens.Radius.m)
    val seg = RoundedCornerShape(InkTokens.Radius.s)
    Row(
        Modifier
            .fillMaxWidth()
            .background(ink.surfaceSunken, track)
            .padding(3.dp)
            .selectableGroup(),
    ) {
        labels.forEachIndexed { i, label ->
            val on = i == selected
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center,
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = 40.dp)
                    .clip(seg)
                    .background(if (on) ink.surfaceRaised else Color.Transparent, seg)
                    .selectable(selected = on, role = Role.RadioButton) { onPick(i) }
                    .padding(horizontal = 4.dp)
                    .testTag("$tagPrefix$i"),
            ) {
                flags.getOrNull(i)?.let { Icon(painterResource(R.drawable.ic_kb_flag), contentDescription = null, tint = it, modifier = Modifier.size(14.dp).padding(end = 2.dp)) }
                Text(label, style = MaterialTheme.typography.labelLarge, color = if (on) ink.accent else ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
private fun StepButton(symbol: String, label: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(InkTokens.Size.hitTarget)
            .border(1.dp, ink.outline, CircleShape)
            .clip(CircleShape)
            .clickable(role = Role.Button, onClickLabel = label, onClick = onClick)
            .semantics { contentDescription = label },
    ) {
        Text(symbol, style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
    }
}

/** The picker's month: small days, past days dimmed, today ringed, days with tasks dotted. */
@Composable
private fun PickerGrid(month: YearMonth, firstDay: DayOfWeek, locale: Locale, selected: LocalDate?, today: LocalDate, marked: Set<LocalDate>, onPick: (LocalDate) -> Unit) {
    val ink = LocalInkColors.current
    val long = DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale)
    Column(Modifier.fillMaxWidth().testTag("monthGrid")) {
        Row(Modifier.fillMaxWidth()) {
            (0 until 7).map { firstDay.plus(it.toLong()) }.forEach { d ->
                Text(d.getDisplayName(TextStyle.NARROW, locale), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted, textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            }
        }
        TaskDates.monthGrid(month, firstDay).forEach { week ->
            Row(Modifier.fillMaxWidth()) {
                week.forEach { date ->
                    Box(contentAlignment = Alignment.Center, modifier = Modifier.weight(1f).heightIn(min = 36.dp)) {
                        if (date != null) {
                            val on = date == selected
                            val past = date.isBefore(today)
                            Box(
                                contentAlignment = Alignment.Center,
                                modifier = Modifier
                                    .size(34.dp)
                                    .clip(CircleShape)
                                    .background(if (on) ink.accent else Color.Transparent, CircleShape)
                                    .then(if (date == today && !on) Modifier.border(1.5.dp, ink.accent, CircleShape) else Modifier)
                                    .selectable(selected = on, enabled = !past, role = Role.RadioButton) { onPick(date) }
                                    .semantics { contentDescription = date.format(long) },
                            ) {
                                Text(
                                    date.dayOfMonth.toString(),
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = when {
                                        on -> ink.onAccent
                                        past -> CalendarTokens.disabled(ink)
                                        else -> ink.onSurface
                                    },
                                )
                                if (date in marked) {
                                    Box(Modifier.align(Alignment.BottomCenter).padding(bottom = 3.dp).size(4.dp).background(if (on) ink.onAccent else ink.accent, CircleShape))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * A month as a grid of days, weeks starting on [firstDay]. [marked] days get a dot (daily notes
 * that exist); [selected] is filled; today is outlined.
 */
@Composable
fun MonthGrid(
    month: YearMonth,
    firstDay: DayOfWeek,
    locale: Locale,
    selected: LocalDate?,
    today: LocalDate,
    marked: Set<LocalDate>,
    onPick: (LocalDate) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val days = (0 until 7).map { firstDay.plus(it.toLong()) }
    val long = DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale)
    Column(modifier.fillMaxWidth().testTag("monthGrid")) {
        Row(Modifier.fillMaxWidth()) {
            days.forEach { d ->
                Text(
                    d.getDisplayName(TextStyle.NARROW, locale),
                    style = MaterialTheme.typography.labelSmall,
                    color = ink.onSurfaceMuted,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.weight(1f),
                )
            }
        }
        TaskDates.monthGrid(month, firstDay).forEach { week ->
            Row(Modifier.fillMaxWidth()) {
                week.forEach { date ->
                    Box(contentAlignment = Alignment.Center, modifier = Modifier.weight(1f).aspectRatio(1.2f)) {
                        if (date != null) {
                            val isSelected = date == selected
                            Box(
                                contentAlignment = Alignment.Center,
                                modifier = Modifier
                                    .widthIn(min = 40.dp)
                                    .heightIn(min = 40.dp)
                                    .background(if (isSelected) ink.accent else ink.surfaceRaised, CircleShape)
                                    .then(if (date == today && !isSelected) Modifier.border(1.dp, ink.accent, CircleShape) else Modifier)
                                    .clickable(role = Role.Button) { onPick(date) }
                                    .semantics { contentDescription = date.format(long) },
                            ) {
                                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                    Text(
                                        date.dayOfMonth.toString(),
                                        style = MaterialTheme.typography.bodyMedium,
                                        color = if (isSelected) ink.onAccent else ink.onSurface,
                                    )
                                    if (date in marked) {
                                        Box(Modifier.widthIn(min = 4.dp, max = 4.dp).heightIn(min = 4.dp, max = 4.dp).background(if (isSelected) ink.onAccent else ink.accent, CircleShape))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
