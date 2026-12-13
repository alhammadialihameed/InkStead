// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.study

import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.graphics.lerp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.contrastRatio
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.library.LumenEmptyBlock
import org.inkstead.app.lumen.library.LumenLargeTitle
import org.inkstead.app.lumen.shell.lumenLargeTitle
import org.inkstead.app.lumen.library.LumenLibraryLook
import org.inkstead.app.study.DeckInfo
import androidx.compose.foundation.Canvas
import androidx.compose.material3.Icon
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.semantics.contentDescription
import org.inkstead.app.design.LocalEink
import org.inkstead.app.study.heatColor
import org.inkstead.inkdesign.LumenSettingsTileLook
import org.inkstead.app.study.HeatLegend
import org.inkstead.app.study.StudyFormat
import org.inkstead.app.study.StudyHome
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenCanvas
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.LumenGlowLight
import org.inkstead.inkdesign.LumenOrganise
import org.inkstead.inkdesign.LumenTones
import org.inkstead.inkdesign.LumenTonalAction
import org.inkstead.inkdesign.lumenHeroLight
import androidx.compose.ui.graphics.Color
import org.inkstead.app.lumen.shell.lumenOverline
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.foundation.shape.CircleShape
import org.inkstead.inkdesign.LumenTileHue
import org.inkstead.inkdesign.lumenCard
import java.time.LocalDate

@Composable
internal fun LumenStudy(
    home: StudyHome,
    showStreak: Boolean,
    onStart: () -> Unit,
    onPractice: () -> Unit,
    onDeck: (DeckInfo) -> Unit,
    onSettings: (DeckInfo?) -> Unit,
    onStatistics: () -> Unit,
    onTimer: () -> Unit,
    onQuiz: () -> Unit,
    onNewDeck: () -> Unit,
    onMakeCards: () -> Unit,
    onFromNote: (() -> Unit)?,
) {
    val overview = home.overview
    val bar = LocalStudyBar.current
    if (bar != null) {
        val statistics by rememberUpdatedState(onStatistics)
        val settings by rememberUpdatedState(onSettings)
        DisposableEffect(bar, overview.decks.isEmpty()) {
            bar.statistics = { statistics() }
            bar.deckSettings = if (overview.decks.isEmpty()) null else ({ settings(null) })
            onDispose {
                bar.statistics = null
                bar.deckSettings = null
            }
        }
    }
    val summary = studySummary(overview.decks)
    val decks = pluralStringResource(R.plurals.lumen_study_decks, summary.decks, summary.decks)
    val cards = pluralStringResource(R.plurals.study_card_count, summary.cards, summary.cards)
    val gap = Arrangement.spacedBy(Spacing.s4)
    LumenCanvas(Modifier.fillMaxSize().testTag("lumenStudy")) {
        BoxWithConstraints(Modifier.align(Alignment.TopCenter).widthIn(max = 1100.dp).fillMaxSize()) {
            val wide = maxWidth >= 660.dp && LocalDensity.current.fontScale < 1.5f
            val margin = LumenLibraryLook.margin()
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())
                .padding(start = margin, end = margin, bottom = margin, top = if (wide) margin else 0.dp), verticalArrangement = gap) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        val locale = StudyFormat.locale(LocalContext.current)
                        val pattern = android.text.format.DateFormat.getBestDateTimePattern(locale, "EEEEdMMMM")
                        Text(LocalDate.now().format(java.time.format.DateTimeFormatter.ofPattern(pattern, locale)).uppercase(locale),
                            color = LocalInkColors.current.onSurfaceMuted, style = lumenOverline())
                        if (wide) LumenLargeTitle(stringResource(R.string.study), "$decks · $cards") else {
                            Text(stringResource(R.string.study), Modifier.semantics { heading() }.lumenLargeTitle(),
                                style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.Bold, color = LocalInkColors.current.onSurface)
                        }
                    }
                    if (bar == null && overview.decks.isNotEmpty()) {
                        InkIconButton(painterResource(R.drawable.ic_settings), stringResource(R.string.study_deck_settings),
                            { onSettings(null) }, Modifier.testTag("studyDeckSettings"))
                    }
                }
                if (overview.decks.isEmpty()) {
                    LumenEmptyBlock(
                        stringResource(R.string.study_no_cards), icon = R.drawable.ic_kb_cards,
                        body = stringResource(R.string.study_no_cards_body),
                        primary = stringResource(R.string.study_new_deck) to onNewDeck,
                        secondary = stringResource(R.string.study_statistics) to onStatistics,
                    )
                } else {
                    val stats: @Composable () -> Unit = {
                        StudyFacts(home, showStreak)
                        ActivityCard(home.stats.heatmap.takeLast(91), onStatistics)
                    }
                    if (wide) {
                        Row(horizontalArrangement = gap) {
                            Column(Modifier.weight(1.34f), verticalArrangement = gap) {
                                TodayCard(home, summary, wide, onStart, onPractice)
                                Tools(onFromNote, onMakeCards, onQuiz, onTimer)
                                DeckList(overview.shelf, home.retention, onDeck, onSettings, onNewDeck)
                            }
                            Column(Modifier.weight(1f), verticalArrangement = gap) {
                                stats()
                                if (home.stats.forecast.isNotEmpty()) Forecast(home.stats.forecast)
                            }
                        }
                    } else {
                        TodayCard(home, summary, wide, onStart, onPractice)
                        stats()
                        Tools(onFromNote, onMakeCards, onQuiz, onTimer)
                        if (home.stats.forecast.isNotEmpty()) Forecast(home.stats.forecast)
                        DeckList(overview.shelf, home.retention, onDeck, onSettings, onNewDeck)
                    }
                }
            }
        }
    }
}

@Composable
@OptIn(ExperimentalLayoutApi::class)
private fun TodayCard(home: StudyHome, summary: StudySummary, wide: Boolean, onStart: () -> Unit, onPractice: () -> Unit) {
    val ink = LocalInkColors.current
    val o = home.overview
    val waiting = o.waiting
    Column(Modifier.fillMaxWidth().lumenCard(radius = 28.dp).lumenHeroLight().padding(horizontal = 22.dp, vertical = 20.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                val nextDeck = home.upNext.firstOrNull()?.deck?.takeIf { waiting > 0 && it.isNotBlank() }
                val today = stringResource(R.string.study_today).uppercase(StudyFormat.locale(LocalContext.current))
                Text(
                    if (nextDeck == null) today else "$today · \u2068${StudyFormat.deckTitle(nextDeck)}\u2069",
                    style = lumenOverline(), color = ink.onSurfaceMuted,
                )
                Text(
                    if (waiting > 0) stringResource(
                        R.string.study_waiting_line, pluralStringResource(R.plurals.study_cards_waiting, waiting, waiting),
                        pluralStringResource(R.plurals.study_about_minutes, home.minutes, home.minutes),
                    ) else stringResource(R.string.study_all_done),
                    Modifier.testTag("studyToday"), style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold, color = ink.onSurface,
                )
                if (waiting > 0) {
                    Detail(stringResource(R.string.study_counts, summary.new, summary.learning, summary.review))
                } else {
                    o.nextDueMs?.let {
                        val next = StudyFormat.whenDue(LocalContext.current, it)
                        Detail(stringResource(R.string.study_next_back, "\u2066$next\u2069"))
                    }
                }
            }
            if (wide && o.dailyGoal > 0 && LocalDensity.current.fontScale <= 1.25f) {
                Box(Modifier.size(76.dp).clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
                    GoalRing(o.studiedToday, o.dailyGoal, Modifier.fillMaxSize())
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        val locale = StudyFormat.locale(LocalContext.current)
                        Text(String.format(locale, "%d", o.studiedToday), style = MaterialTheme.typography.titleLarge,
                            fontWeight = FontWeight.Bold, color = ink.onSurface)
                        Text(stringResource(R.string.lumen_study_of, o.dailyGoal), style = MaterialTheme.typography.labelSmall,
                            color = ink.onSurfaceMuted)
                    }
                }
            }
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            if (waiting > 0) {
                InkButton(stringResource(R.string.study_start), onStart, Modifier.testTag("studyStart"), icon = painterResource(R.drawable.ic_play))
                LumenTonalAction(stringResource(R.string.study_practice), onPractice, Modifier.testTag("studyPractice"))
            } else {
                InkButton(stringResource(R.string.study_practice_more), onPractice, Modifier.testTag("studyPractice"))
            }
        }
    }
}

@Composable
private fun GoalRing(done: Int, goal: Int, modifier: Modifier) {
    val ink = LocalInkColors.current
    val share = (done.toFloat() / goal).coerceIn(0f, 1f)
    Canvas(modifier.padding(3.dp)) {
        val stroke = Stroke(4.dp.toPx(), cap = StrokeCap.Round)
        drawCircle(LumenTones.secondary(ink), style = stroke)
        drawArc(ink.accent, -90f, 360f * share, false, style = stroke)
    }
}

@Composable
private fun StudyFacts(home: StudyHome, showStreak: Boolean) {
    val ink = LocalInkColors.current
    val o = home.overview
    val streak = showStreak && o.streak > 0
    if (!streak && o.dailyGoal <= 0) return
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        if (streak) {
            Fact(Modifier.weight(1f).testTag("studyStreak"),
                pluralStringResource(R.plurals.study_days_count, o.streak, o.streak),
                stringResource(R.string.study_streak) + " · " + pluralStringResource(R.plurals.study_best_days, o.bestStreak, o.bestStreak),
            ) {
                Icon(painterResource(R.drawable.ic_callout_flame), null,
                    tint = if (LocalEink.current) ink.onSurface else LumenTileHue.Orange.fill, modifier = Modifier.size(24.dp))
            }
        }
        if (o.dailyGoal > 0) {
            Fact(Modifier.weight(1f).testTag("studyGoal"),
                stringResource(R.string.lumen_study_progress, o.studiedToday, o.dailyGoal), stringResource(R.string.study_daily_goal),
            ) {
                GoalRing(o.studiedToday, o.dailyGoal, Modifier.size(40.dp))
            }
        }
    }
}

@Composable
private fun Fact(modifier: Modifier, value: String, caption: String, symbol: @Composable () -> Unit) {
    Column(modifier.fillMaxHeight().lumenCard().semantics(mergeDescendants = true) {}.padding(horizontal = 16.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp)) {
        symbol()
        Text(value, style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp, lineHeight = 26.sp), fontWeight = FontWeight.Bold, color = LocalInkColors.current.onSurface)
        Detail(caption)
    }
}

private data class Tool(val title: Int, val hint: Int, val icon: Int, val hue: LumenTileHue, val tag: String, val action: () -> Unit)

@Composable
private fun Tools(fromNote: (() -> Unit)?, handwriting: () -> Unit, quiz: () -> Unit, timer: () -> Unit) {
    val tools = buildList {
        if (fromNote != null) add(Tool(R.string.lumen_study_ai, R.string.lumen_study_ai_hint, R.drawable.ic_lumen_study_spark, LumenTileHue.Purple, "studyCardsFromNote", fromNote))
        add(Tool(R.string.cfn_from_handwriting, R.string.lumen_study_handwriting, R.drawable.ic_lumen_study_write, LumenTileHue.Orange, "studyMakeCards", handwriting))
        add(Tool(R.string.study_quiz, R.string.lumen_study_quiz, R.drawable.ic_lumen_study_quiz, LumenTileHue.Cobalt, "studyQuiz", quiz))
        add(Tool(R.string.timer_study_timer, R.string.lumen_study_timer, R.drawable.ic_kb_timer, LumenTileHue.Green, "studyTimer", timer))
    }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val columns = shortcutColumns(maxWidth.value, LocalDensity.current.fontScale, tools.size)
        val gap = Arrangement.spacedBy(Spacing.s3)
        Column(verticalArrangement = gap) {
            tools.chunked(columns).forEach { row ->
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = gap) {
                    row.forEach { tool ->
                        Column(
                            Modifier.weight(1f).fillMaxHeight().lumenCard().clickable(role = Role.Button, onClick = tool.action)
                                .testTag(tool.tag).padding(Spacing.s3),
                            verticalArrangement = Arrangement.spacedBy(Spacing.s1),
                        ) {
                            StudyTile(tool.icon, tool.hue)
                            Text(stringResource(tool.title), style = MaterialTheme.typography.titleSmall, color = LocalInkColors.current.onSurface)
                            Detail(stringResource(tool.hint))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun StudyTile(icon: Int, hue: LumenTileHue, round: Boolean = false) {
    val ink = LocalInkColors.current
    val plain = LumenSettingsTileLook.isPlain(ink, LocalEink.current)
    val color = when (hue) {
        LumenTileHue.Purple -> LumenOrganise.violet
        LumenTileHue.Green -> LumenOrganise.sage
        else -> hue.fill
    }
    Box(Modifier.size(if (round) 40.dp else 36.dp).background(if (plain) ink.accentContainer else color,
        if (round) CircleShape else RoundedCornerShape(12.dp)), contentAlignment = Alignment.Center) {
        Icon(painterResource(icon), null, Modifier.size(22.dp), tint = if (plain) ink.onAccentContainer else InkTokens.light.onAccent)
    }
}

@Composable
private fun Detail(text: String) {
    Text(text, style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted)
}

@Composable
private fun Heading(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier.semantics { heading() }, style = MaterialTheme.typography.titleMedium, color = LocalInkColors.current.onSurface)
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ActivityCard(counts: List<Int>, onStatistics: () -> Unit) {
    LumenCard(Modifier.fillMaxWidth().testTag("studyActivity")) {
        Column(Modifier.fillMaxWidth().padding(Spacing.s4), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Heading(stringResource(R.string.study_last_3_months), Modifier.padding(vertical = Spacing.s3))
                InkButton(stringResource(R.string.study_statistics), onStatistics, Modifier.testTag("studyStatistics"), InkButtonStyle.Quiet)
            }
            if (counts.isNotEmpty()) ActivityGrid(counts)
        }
    }
}

// Keep the low end blue without making a day of study disappear against either neighbouring surface.
internal fun activityColors(ink: InkTokens.Colors) = (0..4).map { level ->
    val candidate = when (level) {
        0 -> ink.surfaceSunken
        1 -> lerp(ink.accent, ink.surfaceSunken, 0.24f)
        2 -> lerp(ink.accent, ink.surfaceSunken, 0.12f)
        3 -> ink.accent
        else -> lerp(ink.accent, ink.onSurface, 0.24f)
    }
    if (level == 0 || (contrastRatio(candidate, ink.surfaceRaised) >= 3f && contrastRatio(candidate, ink.surfaceSunken) >= 3f)) {
        candidate
    } else heatColor(level, ink, outlined = true)
}

internal fun softActivityColors(ink: InkTokens.Colors) = listOf(
    LumenTones.secondary(ink),
    lerp(ink.surfaceRaised, ink.accent, 0.28f),
    lerp(ink.surfaceRaised, ink.accent, 0.50f),
    lerp(ink.surfaceRaised, ink.accent, 0.74f),
    ink.accent,
)

internal fun activityCellSide(availableWidth: Float, weeks: Int, gap: Float = 5f): Float =
    minOf(28f, (availableWidth - gap * (weeks - 1)) / weeks).coerceAtLeast(1f)

@Composable
private fun ActivityGrid(counts: List<Int>) {
    val ink = LocalInkColors.current
    val outlined = LumenSettingsTileLook.isPlain(ink, LocalEink.current)
    val label = stringResource(R.string.study_heat_label, counts.count { it > 0 }, counts.size)
    val weeks = (counts.size + 6) / 7
    val peak = counts.maxOrNull() ?: 0
    val colors = if (outlined) activityColors(ink) else softActivityColors(ink)
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val gap = 5.dp
        val side = activityCellSide(maxWidth.value, weeks, gap.value).dp
        Canvas(Modifier.fillMaxWidth().height(side * 7 + gap * 6).clearAndSetSemantics { contentDescription = label }) {
            val step = (side + gap).toPx()
            val cell = Size(side.toPx(), side.toPx())
            val radius = CornerRadius(3.dp.toPx())
            counts.forEachIndexed { index, count ->
                val level = activityLevel(count, peak)
                val x = (index / 7) * step
                val left = if (layoutDirection == LayoutDirection.Rtl) size.width - x - cell.width else x
                val origin = Offset(left, (index % 7) * step)
                drawRoundRect(colors[level], origin, cell, radius)
                if (outlined && level == 0) drawRoundRect(ink.outlineStrong, origin, cell, radius, style = Stroke(1.dp.toPx()))
            }
        }
    }
    if (outlined) HeatLegend(outlined = true)
}

internal fun forecastTint(ink: InkTokens.Colors): Color =
    if (ink == InkTokens.dark) lerp(LumenTones.secondary(ink), ink.accent, 0.22f) else LumenTones.secondary(ink)

@Composable
private fun Forecast(counts: List<Int>) {
    val ink = LocalInkColors.current
    val locale = StudyFormat.locale(LocalContext.current)
    val days = forecastDays(counts, LocalDate.now(), locale)
    val peak = days.maxOf { it.second }.coerceAtLeast(1)
    LumenCard(Modifier.fillMaxWidth().testTag("studyForecast")) {
        Column(Modifier.padding(Spacing.s4), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            Heading(stringResource(R.string.study_next_7))
            val bar = if (LocalEink.current || !LumenGlowLight.shows(ink)) ink.onSurfaceMuted else forecastTint(ink)
            BoxWithConstraints(Modifier.fillMaxWidth()) {
                val slot = maxWidth / days.size
                Row(Modifier.horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.Bottom) {
                    days.forEachIndexed { index, (day, count) ->
                        Column(
                            Modifier.widthIn(min = slot).semantics(mergeDescendants = true) {},
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(Spacing.s1),
                        ) {
                            Text(String.format(locale, "%d", count), style = MaterialTheme.typography.labelMedium, color = ink.onSurface)
                            Spacer(Modifier.width((slot - 10.dp).coerceIn(14.dp, 34.dp)).height(76.dp * (count.toFloat() / peak))
                                .background(if (index == 0) ink.accent else bar, RoundedCornerShape(8.dp, 8.dp, 4.dp, 4.dp)))
                            Detail(day)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DeckList(decks: List<DeckInfo>, retention: Map<String, DeckRetention?>, onDeck: (DeckInfo) -> Unit, onSettings: (DeckInfo) -> Unit, onNew: () -> Unit) {
    val ink = LocalInkColors.current
    val hues = listOf(LumenTileHue.Orange, LumenTileHue.Cobalt, LumenTileHue.Green)
    Column {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Heading(stringResource(R.string.study_decks), Modifier.weight(1f))
            InkButton(stringResource(R.string.study_new_deck), onNew, Modifier.testTag("studyNewDeck"), InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_plus))
        }
        LumenCard(Modifier.fillMaxWidth()) {
            decks.forEachIndexed { index, deck ->
                if (index > 0) HorizontalDivider(Modifier.padding(start = 58.dp), color = ink.outline)
                val title = "\u2068${StudyFormat.deckTitle(deck.deck)}\u2069"
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Row(
                        Modifier.weight(1f).clickable(role = Role.Button) { onDeck(deck) }
                            .testTag("studyDeck:${deck.deck}").padding(Spacing.s4),
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalAlignment = Alignment.CenterVertically,
                    ) {
                        StudyTile(R.drawable.ic_lumen_study_cards, hues[index % hues.size], round = true)
                        val stat = retention[deck.deck]
                        val percent = if (stat != null && stat.reviews > 0) stat.percent else null
                        Column(Modifier.weight(1f)) {
                            Text(title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                            Detail(deckLine(deck))
                            if (deck.deck in retention && percent == null) {
                                Detail(stringResource(if (stat?.reviews == 0) R.string.deck_no_reviews else R.string.deck_retention_failed))
                            }
                        }
                        if (percent != null && stat != null) {
                            val description = stringResource(R.string.deck_retention_count, percent, stat.reviews)
                            Text(String.format(StudyFormat.locale(LocalContext.current), "%d%%", percent),
                                Modifier.testTag("studyRetention:${deck.deck}").clearAndSetSemantics { stateDescription = description },
                                style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                        }
                    }
                    InkIconButton(painterResource(R.drawable.ic_settings), "${stringResource(R.string.study_deck_settings)} · $title",
                        { onSettings(deck) }, Modifier.testTag("studyDeckSettings:${deck.deck}"))
                }
            }
        }
    }
}

@Composable
private fun deckLine(deck: DeckInfo): String {
    val parts = mutableListOf<String>()
    if (deck.waiting == 0) parts += stringResource(R.string.study_deck_done)
    if (deck.new > 0) parts += pluralStringResource(R.plurals.lumen_study_new, deck.new, deck.new)
    if (deck.learning > 0) parts += pluralStringResource(R.plurals.lumen_study_learning, deck.learning, deck.learning)
    if (deck.due > 0) parts += pluralStringResource(R.plurals.lumen_study_review, deck.due, deck.due)
    parts += pluralStringResource(R.plurals.study_card_count, deck.total, deck.total)
    return parts.joinToString(" · ")
}

internal class StudyBar {
    var statistics by mutableStateOf<(() -> Unit)?>(null)
    var deckSettings by mutableStateOf<(() -> Unit)?>(null)
}

internal val LocalStudyBar = staticCompositionLocalOf<StudyBar?> { null }
