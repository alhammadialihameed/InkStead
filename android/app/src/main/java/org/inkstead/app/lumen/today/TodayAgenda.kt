// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.today

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import org.inkstead.app.R
import org.inkstead.app.audio.AudioTime
import org.inkstead.app.audio.TimeLink
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.AgendaItem
import org.inkstead.app.lumen.voice.LocalOpenRecording
import org.inkstead.app.planner.PlannerEvent
import org.inkstead.app.speech.RecordingSummary
import org.inkstead.inkdesign.LumenCard

internal data class TimelineEntry(
    val title: String,
    val start: String?,
    val end: String?,
    val place: String? = null,
    val projects: List<String> = emptyList(),
    val note: AgendaItem? = null,
    val event: PlannerEvent? = null,
) {
    val minute = start?.let { time ->
        runCatching { LocalTime.parse(time.padStart(5, '0')).toSecondOfDay() / 60 }.getOrNull()
    } ?: -1
}

internal fun timeline(agenda: List<AgendaItem>, events: List<PlannerEvent>, day: LocalDate, zone: ZoneId): List<TimelineEntry> {
    val notes = agenda.map {
        val details = TodayLumenModel.agendaDetails(it.title, it.start != null)
        TimelineEntry(details.title, it.start, it.end, place = details.place, projects = details.projects, note = it)
    }
    val device = events.map {
        fun time(ms: Long): String? {
            if (it.allDay) return null
            val date = Instant.ofEpochMilli(ms).atZone(zone)
            return when {
                date.toLocalDate() < day -> "00:00"
                date.toLocalDate() > day -> "24:00"
                else -> date.format(DateTimeFormatter.ofPattern("HH:mm", Locale.ROOT))
            }
        }
        TimelineEntry(it.title, time(it.startMs), time(it.endMs), event = it)
    }
    return (notes + device).sortedBy { it.minute }
}

@Composable
internal fun AgendaSection(
    agenda: List<AgendaItem>,
    events: List<PlannerEvent>,
    day: LocalDate,
    zone: ZoneId,
    now: LocalTime?,
    folderColors: Map<String, Color> = emptyMap(),
    onAddToCalendar: (() -> Unit)? = null,
    onOpen: (AgendaItem) -> Unit,
) {
    val ink = LocalInkColors.current
    val entries = timeline(agenda, events, day, zone)
    val marker = now?.let { clock ->
        entries.indexOfFirst { it.minute > clock.toSecondOfDay() / 60 }.let { if (it < 0) entries.size else it }
    }
    SectionTitle(stringResource(R.string.lumen_today_agenda))
    LumenCard(Modifier.fillMaxWidth().testTag("todayLumenAgenda")) {
        if (entries.isEmpty()) {
            Text(stringResource(R.string.lumen_today_agenda_empty), style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted, modifier = Modifier.padding(16.dp))
        } else {
            for (index in 0..entries.size) {
                if (index == marker && now != null) {
                    Row(Modifier.padding(horizontal = 16.dp).testTag("todayNow"), verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(TodayLumenModel.ltr(now.format(DateTimeFormatter.ofPattern("HH:mm"))),
                            style = MaterialTheme.typography.labelSmall, color = ink.danger)
                        Box(Modifier.weight(1f).height(2.dp).background(ink.danger, CircleShape))
                    }
                }
                entries.getOrNull(index)?.let { AgendaRow(it, folderColors, onOpen) }
            }
        }
        if (onAddToCalendar != null) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .clickable(role = Role.Button, onClick = onAddToCalendar)
                    .padding(horizontal = 16.dp, vertical = 10.dp)
                    .testTag("todayAddCalendar"),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Icon(painterResource(R.drawable.ic_plus), null, Modifier.size(20.dp), tint = ink.accent)
                Text(
                    stringResource(R.string.lumen_today_add_calendar),
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.SemiBold,
                    color = ink.accent,
                )
            }
        }
    }
}

internal fun resolveFolderColor(key: String?, folderColors: Map<String, Color>): Color? {
    if (key.isNullOrBlank()) return null
    val lower = key.lowercase(Locale.ROOT)
    folderColors[lower]?.let { return it }
    return folderColors.entries.firstOrNull { it.key.startsWith(lower) || lower.startsWith(it.key) }?.value
}

@Composable
private fun AgendaRow(entry: TimelineEntry, folderColors: Map<String, Color>, onOpen: (AgendaItem) -> Unit) {
    val ink = LocalInkColors.current
    val modifier = if (entry.note != null) Modifier.clickable(role = Role.Button) { onOpen(entry.note) }
        else Modifier.testTag("todaySystemEvent:${entry.event?.id}")
    val mono = LocalEink.current
    val projectColor = if (!mono) resolveFolderColor(entry.projects.firstOrNull(), folderColors) else null
    val bar = entry.event?.color?.takeIf { it != 0 && !mono }?.let { Color(it) } ?: projectColor ?: ink.accent
    val subtitle = entry.place ?: if (entry.event != null) stringResource(R.string.lumen_today_from_calendar) else null
    Row(modifier.fillMaxWidth().height(IntrinsicSize.Min).heightIn(min = 60.dp).padding(horizontal = 16.dp, vertical = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.width(46.dp * LocalDensity.current.fontScale.coerceIn(1f, 2f))) {
            Text(entry.start?.let(TodayLumenModel::ltr) ?: stringResource(R.string.kb_all_day),
                style = MaterialTheme.typography.labelLarge, color = ink.onSurface, fontWeight = FontWeight.SemiBold)
            entry.end?.let { Text(TodayLumenModel.ltr(it), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted) }
        }
        Box(Modifier.width(4.dp).fillMaxHeight().background(bar, CircleShape))
        Column(Modifier.weight(1f)) {
            Text(entry.title, style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
            if (subtitle != null) {
                Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            }
        }
    }
}

@Composable
internal fun LatestRecording(row: RecordingSummary, openOwner: (String) -> Unit) {
    val ink = LocalInkColors.current
    val openRecording = LocalOpenRecording.current
    val locale = LocalConfiguration.current.locales[0]
    val duration = AudioTime.format(row.durationMs, AudioTime.wantsArabicDigits(locale))
    SectionTitle(stringResource(R.string.lumen_today_latest))
    LumenCard(Modifier.fillMaxWidth().testTag("todayRecording")) {
        Column(Modifier.fillMaxWidth().clickable(role = Role.Button) {
            if (openRecording != null && !row.owner.endsWith(".md", true)) {
                openRecording(TimeLink(row.owner, row.id, row.path.substringAfterLast('.'), 0L, row.path))
            } else openOwner(row.owner)
        }.heightIn(min = 48.dp).padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(painterResource(R.drawable.ic_mic), null, Modifier.size(18.dp), tint = ink.danger)
                Text(row.title.ifBlank { stringResource(R.string.audio_recording) }, Modifier.weight(1f),
                    style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                Text(TodayLumenModel.ltr(duration), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            row.waveform?.takeIf { it.isNotEmpty() }?.let { bars ->
                Canvas(Modifier.fillMaxWidth().padding(top = 8.dp).height(26.dp)) {
                    val step = size.width / bars.size
                    bars.forEachIndexed { index, level ->
                        val x = (index + .5f) * step
                        val half = center.y * level.coerceIn(.06f, 1f)
                        drawLine(ink.accent, Offset(x, center.y - half), Offset(x, center.y + half), step * .5f, StrokeCap.Round)
                    }
                }
            }
        }
    }
}
