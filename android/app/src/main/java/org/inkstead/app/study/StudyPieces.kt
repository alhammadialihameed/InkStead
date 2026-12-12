// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.RollingCount
import org.inkstead.app.editor.InkRepository
import java.time.LocalDate
import java.time.format.TextStyle

/*
 * Pieces of the Study place (flow 6): the daily goal, the week, the heatmap and the deck tiles.
 */

/** A raised card of the study screens. */
@Composable
fun Modifier.studyCard(): Modifier {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(Radius.l)
    return this.background(ink.surfaceRaised, shape).border(1.dp, ink.outline, shape).padding(Spacing.s4)
}

@Composable
fun GoalCard(done: Int, goal: Int, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val share = if (goal > 0) (done.toFloat() / goal).coerceAtMost(1f) else 0f
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s4), modifier = modifier.fillMaxWidth()) {
        Box(contentAlignment = Alignment.Center, modifier = Modifier.size(64.dp)) {
            Canvas(Modifier.fillMaxSize().padding(4.dp)) {
                val stroke = 7.dp.toPx()
                drawArc(ink.surfaceSunken, 0f, 360f, false, style = Stroke(stroke))
                drawArc(ink.accent, -90f, 360f * share, false, style = Stroke(stroke, cap = StrokeCap.Round))
            }
            Text("${(share * 100).toInt()} %", style = MaterialTheme.typography.labelLarge, color = ink.onSurface)
        }
        Column {
            Text(stringResource(R.string.study_daily_goal), style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
            Text(stringResource(R.string.study_goal_done, done, goal), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

/** Ratings on each of the last 7 days, today last. */
@Composable
fun WeekCard(days: List<Int>, best: Int, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.study_this_week), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
            Text(pluralStringResource(R.plurals.study_best_colon, best, best), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        }
        WeekDots(days)
    }
}

/** The last 7 days as circles, today last: checked once studied, today in the highlight yellow. */
@Composable
fun WeekDots(days: List<Int>, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val locale = StudyFormat.locale(LocalContext.current)
    val week = (List(7) { 0 } + days).takeLast(7)
    val today = LocalDate.now()
    // Read out as one line: how many of the last 7 days were studied.
    val label = stringResource(R.string.study_heat_label, week.count { it > 0 }, 7)
    Row(modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = label }) {
        week.forEachIndexed { i, count ->
            val isToday = i == 6
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.weight(1f)) {
                Box(contentAlignment = Alignment.Center, modifier = Modifier.size(30.dp)) {
                    Canvas(Modifier.fillMaxSize()) {
                        if (count > 0) {
                            // Today, once studied, is marked like the streak: in the highlight yellow.
                            drawCircle(if (isToday) InkTokens.Ink.hlYellow else ink.accent)
                        } else {
                            val width = (if (isToday) 2.dp else 1.2.dp).toPx()
                            drawCircle(ink.accent, radius = (size.minDimension - width) / 2, style = Stroke(width, pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 2.dp.toPx()))))
                        }
                    }
                    if (count > 0) Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = if (isToday) InkTokens.Ink.inkBlack else ink.onAccent, modifier = Modifier.size(14.dp))
                }
                Text(
                    today.plusDays((i - 6).toLong()).dayOfWeek.getDisplayName(TextStyle.NARROW, locale),
                    style = MaterialTheme.typography.labelSmall.copy(fontWeight = if (isToday) FontWeight.SemiBold else FontWeight.Normal),
                    color = if (isToday) ink.onSurface else ink.onSurfaceMuted,
                )
            }
        }
    }
}

@Composable
fun HeatmapCard(counts: List<Int>, title: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = modifier.fillMaxWidth().studyCard()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
            HeatLegend()
        }
        Heatmap(counts, Modifier.fillMaxWidth().height(14.dp * 7))
    }
}

@Composable
fun HeatLegend(outlined: Boolean = false) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(stringResource(R.string.study_less), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
        val shape = RoundedCornerShape(2.dp)
        for (level in 0..4) {
            val square = Modifier.size(9.dp).background(heatColor(level, ink, outlined), shape)
            Box(if (outlined && level == 0) square.border(1.dp, ink.outlineStrong, shape) else square)
        }
        Text(stringResource(R.string.study_more), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
    }
}

fun heatColor(level: Int, ink: InkTokens.Colors, outlined: Boolean = false): Color {
    // The outlined grid starts at the accent so even the lightest filled day stands out on the card.
    if (outlined && level > 0) return lerp(ink.accent, ink.onSurface, (level - 1) * 0.22f)
    return when (level) {
        0 -> ink.surfaceSunken
        // Steps from no study to the accent, mixed solid so each step keeps its contrast.
        1 -> lerp(ink.surfaceSunken, ink.accent, 0.3f)
        2 -> lerp(ink.surfaceSunken, ink.accent, 0.5f)
        3 -> lerp(ink.surfaceSunken, ink.accent, 0.75f)
        else -> ink.accent
    }
}

/** Days as squares in columns of a week, today at the end of the last column. */
@Composable
fun Heatmap(counts: List<Int>, modifier: Modifier = Modifier, rows: Int = 7, outlined: Boolean = false) {
    val ink = LocalInkColors.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val label = stringResource(R.string.study_heat_label, counts.count { it > 0 }, counts.size)
    Canvas(modifier.clearAndSetSemantics { contentDescription = label }) {
        val cols = (counts.size + rows - 1) / rows
        if (cols == 0) return@Canvas
        val gap = 3.dp.toPx()
        val side = minOf((size.width - gap * (cols - 1)) / cols, (size.height - gap * (rows - 1)) / rows)
        val top = counts.maxOrNull() ?: 0
        counts.forEachIndexed { i, n ->
            val col = i / rows
            val row = i % rows
            val level = if (n == 0 || top == 0) 0 else minOf(4, 1 + (n.toFloat() / top * 3.99f).toInt())
            // Time runs with the reading direction: today is at the start's far end in Arabic.
            val x = if (rtl) size.width - (col + 1) * side - col * gap else col * (side + gap)
            val origin = Offset(x, row * (side + gap))
            val size = Size(side, side)
            val radius = CornerRadius(2.dp.toPx())
            drawRoundRect(heatColor(level, ink, outlined), origin, size, radius)
            if (outlined && level == 0) {
                val stroke = 1.dp.toPx()
                drawRoundRect(ink.outlineStrong, origin + Offset(stroke / 2, stroke / 2),
                    Size(side - stroke, side - stroke), radius, style = Stroke(stroke))
            }
        }
    }
}

@Composable
fun CountLegend() {
    val ink = LocalInkColors.current
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalAlignment = Alignment.CenterVertically) {
        for ((color, name) in listOf(StudyColors.new to R.string.study_new, StudyColors.learning to R.string.study_learning, StudyColors.due to R.string.study_due)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Box(Modifier.size(7.dp).background(color, CircleShape))
                Text(stringResource(name), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            }
        }
    }
}

@Composable
fun DeckCounts(deck: DeckInfo) {
    val ink = LocalInkColors.current
    if (deck.waiting == 0) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = StudyColors.due, modifier = Modifier.size(14.dp))
            Text(stringResource(R.string.study_deck_done), style = MaterialTheme.typography.labelMedium, color = StudyColors.due)
        }
        return
    }
    val label = stringResource(R.string.study_counts, deck.new, deck.learning, deck.due)
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.clearAndSetSemantics { contentDescription = label }) {
        for ((count, color) in listOf(deck.new to StudyColors.new, deck.learning to StudyColors.learning, deck.due to StudyColors.due)) {
            RollingCount(count) { n ->
                Text(
                    if (n == 0) "–" else "$n",
                    style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                    color = if (n == 0) ink.onSurfaceMuted else color,
                    textAlign = TextAlign.End,
                    modifier = Modifier.widthIn(min = 20.dp),
                )
            }
        }
    }
}

/** A deck on the shelf: a small stack of cards showing one of its questions. */
@Composable
fun DeckTile(
    deck: DeckInfo,
    sample: Flashcard?,
    repository: InkRepository,
    modifier: Modifier = Modifier,
    onSettings: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(Radius.l)
    Column(verticalArrangement = Arrangement.spacedBy(2.dp), modifier = modifier) {
        // A small stack of three cards, 128 high, as in the prototype.
        Box(Modifier.fillMaxWidth().height(128.dp).padding(bottom = 8.dp)) {
            Box(Modifier.fillMaxWidth().height(110.dp).padding(horizontal = 18.dp).background(ink.surfaceRaised, shape).border(1.dp, ink.outline, shape))
            Box(Modifier.fillMaxWidth().padding(top = 7.dp).height(110.dp).padding(horizontal = 9.dp).background(ink.surfaceRaised, shape).border(1.dp, ink.outline, shape))
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 14.dp)
                    .height(114.dp)
                    .shadow(8.dp, shape)
                    .background(ink.surfaceRaised, shape)
                    .border(1.dp, ink.outline, shape)
                    .clip(shape)
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s3),
            ) {
                if (sample != null && !sample.isOcclusion) {
                    CardSide(sample.front, sample.path, repository, prominent = false, cloze = sample.isCloze, tile = true, modifier = Modifier.clearAndSetSemantics {})
                } else {
                    Icon(painterResource(R.drawable.ic_kb_cards), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(32.dp))
                }
            }
            if (deck.due > 0) {
                Text(
                    "${deck.due}",
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                    color = ink.onAccent,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(top = 26.dp, end = 10.dp)
                        .background(StudyColors.due, RoundedCornerShape(Radius.full))
                        .widthIn(min = 26.dp)
                        .padding(horizontal = 7.dp, vertical = 3.dp),
                )
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                deck.name,
                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            if (onSettings != null) {
                org.inkstead.inkdesign.InkIconButton(
                    painterResource(R.drawable.ic_more),
                    stringResource(R.string.study_deck_settings),
                    onClick = onSettings,
                    modifier = Modifier.testTag("deckSettings:${deck.deck}"),
                )
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            val parent = deck.parent?.substringAfterLast('/')?.let { "$it · " }.orEmpty()
            Text(
                parent + pluralStringResource(R.plurals.study_card_count, deck.total, deck.total),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                textAlign = TextAlign.Start,
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.size(Spacing.s2))
            DeckCounts(deck)
        }
    }
}

/**
 * A few choices on a sunken track with the chosen one raised, as the prototype draws "7 days /
 * 30 days", the answer's Type / Write / Select on page and One way / Both ways.
 */
@Composable
fun StudySegments(
    options: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    tags: List<String?> = emptyList(),
    fill: Boolean = false,
) {
    // #741: three or more become a menu at the accessibility sizes, as InkSegmented does.
    if (options.size in 3..4 && org.inkstead.inkdesign.segmentedAsMenu(options.size, icons = false, fontScale = androidx.compose.ui.platform.LocalDensity.current.fontScale)) {
        org.inkstead.inkdesign.InkSegmented(options, selected, onSelect, modifier, tags = tags.takeIf { t -> t.size == options.size && t.all { it != null } }?.map { it!! })
        return
    }
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(10.dp)
    Row(
        horizontalArrangement = Arrangement.spacedBy(2.dp),
        modifier = modifier.background(ink.surfaceSunken, RoundedCornerShape(12.dp)).padding(3.dp).selectableGroup(),
    ) {
        options.forEachIndexed { i, label ->
            val on = i == selected
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .then(if (fill) Modifier.weight(1f) else Modifier)
                    .heightIn(min = 34.dp)
                    .then(if (on) Modifier.shadow(1.dp, shape).background(ink.surfaceRaised, shape) else Modifier)
                    // Phase 5 (M3 sizes, 5.5): the accent edge carries the choice.
                    .then(if (on) Modifier.border(1.5.dp, org.inkstead.inkdesign.SegmentedControlTokens.pill(ink), shape) else Modifier)
                    .clip(shape)
                    .selectable(selected = on, role = Role.Tab, onClick = { onSelect(i) })
                    .padding(horizontal = if (fill) 6.dp else 12.dp)
                    .then(tags.getOrNull(i)?.let { Modifier.testTag(it) } ?: Modifier),
            ) {
                Text(
                    label,
                    style = (if (fill) MaterialTheme.typography.labelMedium else MaterialTheme.typography.labelLarge).copy(fontWeight = FontWeight.SemiBold),
                    color = if (on) ink.accent else ink.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}
