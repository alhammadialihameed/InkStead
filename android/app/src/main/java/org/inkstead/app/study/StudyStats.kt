// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.Canvas
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt
import org.inkstead.inkdesign.StudyStatisticsTokens

/*
 * Progress and statistics (LRN-05 step 9, flow 6 "Stats" A1): the streak, reviews, retention
 * and time a day, study days over the year, reviews a day split into right and Again, the next
 * 30 days, and a note when the scheduler was trained on the user's own reviews.
 */

@Composable
fun StudyStatsView(repository: InkRepository, days: Int, deck: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    var stats by remember { mutableStateOf(StudyStatsInfo()) }
    var trained by remember { mutableStateOf<TrainedPreset?>(null) }
    // Time with the study timer (LRN-09 step 8).
    var time by remember { mutableStateOf(TimerStatsInfo()) }

    LaunchedEffect(days, deck, repository.revision, repository.settingsRevision) {
        val now = System.currentTimeMillis()
        val (s, t) = repository.studying {
            runCatching { stats(deck, days, now) }.getOrDefault(StudyStatsInfo()) to runCatching { trainedPreset() }.getOrNull()
        }
        stats = s
        trained = t
        time = repository.studying { runCatching { timerStats(days, now) }.getOrDefault(TimerStatsInfo()) }
    }

    Column(
        verticalArrangement = Arrangement.spacedBy(Spacing.s4),
        modifier = modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(Spacing.s6).testTag("studyStats"),
    ) {
        val s = stats
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            val columns = if (maxWidth > 720.dp) 4 else 2
            val tiles = listOf<@Composable (Modifier) -> Unit>(
                { m -> Tile(stringResource(R.string.study_streak), pluralStringResource(R.plurals.study_days_count, s.streak, s.streak), pluralStringResource(R.plurals.study_best_days, s.bestStreak, s.bestStreak), m) },
                { m -> Tile(stringResource(R.string.study_reviews), "${s.ratingsPeriod}", stringResource(R.string.study_a_day_avg, StudyFormat.amount(context, s.ratingsPerDay)), m) },
                { m -> Tile(stringResource(R.string.study_retention), s.retentionPeriod?.let { "${it.roundToInt()} %" } ?: "–", stringResource(R.string.study_target, s.targetRetention.roundToInt()), m) },
                { m ->
                    Tile(
                        stringResource(R.string.study_time_a_day),
                        stringResource(R.string.study_min_text, StudyFormat.amount(context, s.minutesPerDay)),
                        stringResource(R.string.study_s_per_card, String.format(StudyFormat.locale(context), "%.1f", s.msPerCard / 1000.0)),
                        m,
                    )
                },
            )
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                tiles.chunked(columns).forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s4)) { row.forEach { it(Modifier.weight(1f)) } }
                }
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth().studyCard()) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.study_study_days), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
                HeatLegend()
            }
            StudyDays(s.heatmap, s.heatmapStart)
        }
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            val wide = maxWidth > 600.dp
            val reviews: @Composable (Modifier) -> Unit = { m -> ReviewsChart(s, m) }
            // The forecast follows the range: the next 7 or 30 days.
            val forecast: @Composable (Modifier) -> Unit = { m -> ForecastChart(s.forecast.take(days), days, m) }
            if (wide) {
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                    reviews(Modifier.weight(1f))
                    forecast(Modifier.weight(1f))
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                    reviews(Modifier.fillMaxWidth())
                    forecast(Modifier.fillMaxWidth())
                }
            }
        }
        if (time.minutes > 0) StudyTimeCard(time)
        val t = trained
        val before = t?.errorBefore
        val after = t?.errorAfter
        if (before != null && after != null && after < before) {
            val locale = StudyFormat.locale(context)
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier.fillMaxWidth().background(ink.accentContainer, RoundedCornerShape(Radius.l)).padding(Spacing.s4),
            ) {
                Icon(painterResource(R.drawable.ic_ai), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(20.dp))
                Text(
                    stringResource(R.string.study_trained, String.format(locale, "%.1f", before), String.format(locale, "%.1f", after)),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onAccentContainer,
                )
            }
        }
    }
}


/**
 * The deck filter and the range, "All decks" and 7 days / 30 days: at the end of the row of the
 * Decks and Statistics tabs, as in the prototype.
 */
@Composable
fun StatsControls(days: Int, onDays: (Int) -> Unit, deck: String, decks: List<DeckInfo>, onDeck: (String) -> Unit) {
    val ink = LocalInkColors.current
    var deckMenu by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Box {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
                modifier = Modifier
                    .heightIn(min = 40.dp)
                    .clip(RoundedCornerShape(Radius.m))
                    .clickable(role = Role.Button) { deckMenu = true }
                    .padding(horizontal = Spacing.s2)
                    .testTag("studyStatsDeck"),
            ) {
                Text(
                    if (deck.isEmpty()) stringResource(R.string.study_all_decks) else StudyFormat.deckTitle(deck),
                    style = MaterialTheme.typography.labelLarge,
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                )
                Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(14.dp))
            }
            InkDropdownMenu(expanded = deckMenu, onDismissRequest = { deckMenu = false }) {
                DropdownMenuItem(text = { Text(stringResource(R.string.study_all_decks)) }, onClick = {
                    onDeck("")
                    deckMenu = false
                })
                for (d in decks) {
                    DropdownMenuItem(text = { Text(StudyFormat.deckTitle(d.deck)) }, onClick = {
                        onDeck(d.deck)
                        deckMenu = false
                    })
                }
            }
        }
        StudySegments(
            options = listOf(stringResource(R.string.study_7_days), stringResource(R.string.study_30_days)),
            selected = StatsMath.ranges.indexOf(days),
            onSelect = { onDays(StatsMath.ranges[it]) },
            tags = StatsMath.ranges.map { "studyDays$it" },
        )
    }
}

@Composable
private fun Tile(title: String, value: String, note: String, modifier: Modifier) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(4.dp), modifier = modifier.studyCard()) {
        Text(title, style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
        Text(value, style = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.Bold), color = ink.onSurface, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
        Text(note, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
    }
}

@Composable
private fun ReviewsChart(s: StudyStatsInfo, modifier: Modifier) {
    val ink = LocalInkColors.current
    val n = s.rightPerDay.size
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = modifier.studyCard()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.study_reviews_a_day), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
            Legend(StudyStatisticsTokens.right(ink), stringResource(R.string.study_right))
            Box(Modifier.size(Spacing.s2))
            Legend(StudyStatisticsTokens.again(ink), stringResource(R.string.study_again))
        }
        Bars(
            values = List(n) { s.rightPerDay[it] + s.againPerDay.getOrElse(it) { 0 } },
            lower = s.rightPerDay,
            upperColor = StudyStatisticsTokens.again(ink),
            lowerColor = ink.accent,
            // Today is marked, in the highlighter's yellow.
            lastColor = StudyColors.today,
            label = reviewsLabel(s),
        )
        DayAxis(listOf(-(n - 1), -(n / 2), 0))
    }
}

@Composable
private fun ForecastChart(forecast: List<Int>, days: Int, modifier: Modifier) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = modifier.studyCard()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(if (days == 7) R.string.study_next_7 else R.string.study_next_30), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
            Text(stringResource(R.string.study_cards_due), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        }
        Bars(forecast, null, StudyStatisticsTokens.right(ink), StudyStatisticsTokens.right(ink), firstColor = StudyColors.today, label = forecastLabel(forecast))
        DayAxis(listOf(0, (days - 1) / 2, days - 1))
    }
}

/** Minutes with the study timer per day, and the subjects with the most time. */
@Composable
private fun StudyTimeCard(t: TimerStatsInfo) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth().studyCard().testTag("studyTime")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.timer_study_time), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
            Text(pluralStringResource(R.plurals.timer_minutes_blocks, t.blocks, t.minutes, t.blocks), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        }
        // Oldest day first, as the reviews chart; today is the last bar.
        val n = t.minutesPerDay.size.coerceAtLeast(1)
        Bars(t.minutesPerDay, null, StudyStatisticsTokens.right(ink), StudyStatisticsTokens.right(ink), label = pluralStringResource(R.plurals.timer_minutes_blocks, t.blocks, t.minutes, t.blocks))
        DayAxis(listOf(-(n - 1), -(n / 2), 0))
        val top = t.subjects.maxOfOrNull { it.minutes }?.coerceAtLeast(1) ?: 1
        for (subject in t.subjects.sortedByDescending { it.minutes }.take(5)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                Text(
                    StudyTimer.subjectName(subject.subject).ifEmpty { "–" },
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurface,
                    maxLines = 1,
                    modifier = Modifier.width(140.dp),
                )
                Box(Modifier.weight(1f).height(8.dp)) {
                    Box(Modifier.fillMaxWidth(subject.minutes.toFloat() / top).fillMaxHeight().background(StudyStatisticsTokens.right(ink), RoundedCornerShape(4.dp)))
                }
                Text(stringResource(R.string.study_min_text, subject.minutes.toString()), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            }
        }
    }
}

@Composable
private fun Legend(color: Color, text: String) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Box(Modifier.size(8.dp).background(color, RoundedCornerShape(2.dp)))
        Text(text, style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
    }
}

/**
 * Bars from the start edge; [lower] is drawn over the bottom of each bar in [lowerColor]. The
 * first or last bar can stand out ([firstColor], [lastColor]); [label] reads the chart out.
 */
@Composable
private fun Bars(
    values: List<Int>,
    lower: List<Int>?,
    upperColor: Color,
    lowerColor: Color,
    firstColor: Color? = null,
    lastColor: Color? = null,
    label: String = "",
) {
    val ink = LocalInkColors.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    Canvas(Modifier.fillMaxWidth().height(160.dp).clearAndSetSemantics { contentDescription = label }) {
        if (values.isEmpty()) return@Canvas
        val top = (values.maxOrNull() ?: 0).coerceAtLeast(1)
        val step = size.width / values.size
        val bar = (step * 0.7f).coerceAtLeast(1f)
        drawLine(ink.outline, Offset(0f, size.height), Offset(size.width, size.height), 1f)
        values.forEachIndexed { i, v ->
            val x = (if (rtl) size.width - (i + 1) * step else i * step) + (step - bar) / 2
            val h = size.height * v / top
            val marked = when {
                i == 0 && firstColor != null -> firstColor
                i == values.lastIndex && lastColor != null -> lastColor
                else -> null
            }
            if (h > 0f) drawRoundRect(marked ?: upperColor, Offset(x, size.height - h), Size(bar, h), CornerRadius(2f))
            val low = lower?.getOrNull(i) ?: 0
            if (lower != null && low > 0 && marked == null) {
                val lh = size.height * low / top
                drawRoundRect(lowerColor, Offset(x, size.height - lh), Size(bar, lh), CornerRadius(2f))
            }
        }
    }
}

@Composable
private fun reviewsLabel(s: StudyStatsInfo): String {
    val t = StatsMath.reviewTotals(s.rightPerDay, s.againPerDay)
    return stringResource(R.string.study_reviews_chart, s.rightPerDay.size, t.right, t.again, s.rightPerDay.lastOrNull()?.plus(s.againPerDay.lastOrNull() ?: 0) ?: 0)
}

@Composable
private fun forecastLabel(forecast: List<Int>): String {
    val f = StatsMath.forecastTotals(forecast)
    return stringResource(R.string.study_forecast_chart, forecast.size, f.cards, forecast.firstOrNull() ?: 0)
}

/**
 * The study days of the year: a square a day in columns of a week, as wide as the card, with
 * every other month named under it (flow 6 "Stats" A1).
 */
@Composable
private fun StudyDays(counts: List<Int>, start: String) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val first = remember(start, counts.size) { StatsMath.heatStart(start, counts.size, LocalDate.now()) }
    val months = remember(first, counts.size) { StatsMath.monthStarts(first, counts.size) }
    val format = remember { DateTimeFormatter.ofPattern("LLL", StudyFormat.locale(context)) }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val cols = ((counts.size + 6) / 7).coerceAtLeast(1)
        val gap = 3.dp
        val side = ((maxWidth - gap * (cols - 1)) / cols).coerceIn(6.dp, 18.dp)
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Heatmap(counts, Modifier.width((side + gap) * cols - gap).height(side * 7 + gap * 6))
            Box(Modifier.fillMaxWidth().height(16.dp).clearAndSetSemantics {}) {
                for ((col, month) in months) {
                    Text(
                        month.format(format),
                        style = MaterialTheme.typography.labelSmall,
                        color = ink.onSurfaceMuted,
                        maxLines = 1,
                        modifier = Modifier.offset(x = (side + gap) * col),
                    )
                }
            }
        }
    }
}

/** Labels under a day chart: offsets from today (0), as "Today" or a short date. */
@Composable
private fun DayAxis(offsets: List<Int>) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val today = stringResource(R.string.study_today)
    val format = remember {
        val locale = StudyFormat.locale(context)
        DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(locale, "MMMd"), locale)
    }
    Row(Modifier.fillMaxWidth().widthIn(min = 1.dp)) {
        offsets.forEachIndexed { i, d ->
            val label = if (d == 0) today else LocalDate.now().plusDays(d.toLong()).format(format)
            Text(
                label,
                style = MaterialTheme.typography.labelSmall,
                color = ink.onSurfaceMuted,
                textAlign = when (i) {
                    0 -> androidx.compose.ui.text.style.TextAlign.Start
                    offsets.lastIndex -> androidx.compose.ui.text.style.TextAlign.End
                    else -> androidx.compose.ui.text.style.TextAlign.Center
                },
                maxLines = 1,
                modifier = Modifier.weight(1f),
            )
        }
    }
}
