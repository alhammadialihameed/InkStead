// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/** One day in a calendar: its number as shown, what TalkBack says ("Friday, November 20, 2026, has a note"), a dot. */
class InkDay(val number: String, val spoken: String, val dot: Boolean = false, val today: Boolean = false, val enabled: Boolean = true)

/**
 * Calendar (group 1, `design/elements/calendar.json`), the variant "Month grid": a [title] (November 2026), the
 * [weekdays] in the region's order and the [days] in weeks of seven (null for the blanks before and after the month).
 * Today is ringed, the [chosen] day filled, a dot marks a day with something. Android ladder step: own control (our
 * grid, for the dots and the rings). The app passes the names, numbers and spoken dates in the region's calendar,
 * first day of the week and digits, so this grid only lays them out; in Arabic the weeks run right to left by
 * themselves. Every day is at least 44 dp. TalkBack: "Friday, November 20, 2026, has a note, selected".
 */
@Composable
fun InkMonthGrid(
    title: String,
    weekdays: List<String>,
    days: List<InkDay?>,
    chosen: Int?,
    onChoose: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    require(weekdays.size == 7 && days.size % 7 == 0) { "seven weekdays and whole weeks of days" }
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, style = MaterialTheme.typography.titleMedium, color = CalendarTokens.title(ink), modifier = Modifier.semantics { heading() }.padding(bottom = 4.dp))
        Row(Modifier.fillMaxWidth().clearAndSetSemantics {}) {
            weekdays.forEach {
                Text(it, style = MaterialTheme.typography.labelMedium, color = CalendarTokens.weekday(ink), textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            }
        }
        days.chunked(7).forEach { week ->
            Row(Modifier.fillMaxWidth()) {
                week.forEach { day ->
                    Box(Modifier.weight(1f).heightIn(min = 44.dp).aspectRatio(1f, matchHeightConstraintsFirst = false), contentAlignment = Alignment.Center) {
                        if (day != null) {
                            val index = days.indexOf(day)
                            DayCell(day, index == chosen) { onChoose(index) }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DayCell(day: InkDay, chosen: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val circle = Modifier
        .size(44.dp)
        .let { if (chosen) it.background(CalendarTokens.chosenFill(ink), CircleShape) else it }
        .let { if (day.today && !chosen) it.border(1.5.dp, CalendarTokens.todayRing(ink), CircleShape) else it }
    Box(
        contentAlignment = Alignment.Center,
        modifier = circle
            .selectable(selected = chosen, enabled = day.enabled, role = Role.Button, interactionSource = null, indication = ripple(bounded = false, radius = 22.dp), onClick = onClick)
            .semantics { contentDescription = day.spoken },
    ) {
        Text(
            day.number,
            style = MaterialTheme.typography.bodyLarge,
            color = when {
                !day.enabled -> CalendarTokens.disabled(ink)
                chosen -> CalendarTokens.chosenLabel(ink)
                day.today -> CalendarTokens.todayLabel(ink)
                else -> CalendarTokens.day(ink)
            },
            modifier = Modifier.clearAndSetSemantics {},
        )
        if (day.dot) {
            Box(
                Modifier
                    .align(Alignment.BottomCenter)
                    .offset(y = (-6).dp)
                    .size(4.dp)
                    .background(if (chosen) CalendarTokens.dotChosen(ink) else CalendarTokens.dot(ink), CircleShape),
            )
        }
    }
}
