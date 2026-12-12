// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.study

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
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.library.LumenEmptyBlock
import org.inkstead.app.lumen.library.LumenLargeTitle
import org.inkstead.app.lumen.library.LumenLibraryLook
import org.inkstead.app.study.DeckInfo
import org.inkstead.app.study.GoalCard
import org.inkstead.app.study.HeatLegend
import org.inkstead.app.study.Heatmap
import org.inkstead.app.study.StreakChip
import org.inkstead.app.study.StudyFormat
import org.inkstead.app.study.StudyHome
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenCanvas
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.LumenGlow
import org.inkstead.inkdesign.LumenSettingsTile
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
    val summary = studySummary(overview.decks)
    val decks = pluralStringResource(R.plurals.lumen_study_decks, summary.decks, summary.decks)
    val cards = pluralStringResource(R.plurals.study_card_count, summary.cards, summary.cards)
    val gap = Arrangement.spacedBy(Spacing.s4)
    LumenCanvas(Modifier.fillMaxSize().testTag("lumenStudy")) {
        BoxWithConstraints(Modifier.align(Alignment.TopCenter).widthIn(max = 1100.dp).fillMaxSize()) {
            val wide = maxWidth >= 760.dp && LocalDensity.current.fontScale < 1.5f
            val margin = LumenLibraryLook.margin()
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(margin), verticalArrangement = gap) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    LumenLargeTitle(stringResource(R.string.study), "$decks · $cards", Modifier.weight(1f))
                    if (overview.decks.isNotEmpty()) {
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
                    val plan: @Composable () -> Unit = {
                        TodayCard(home, summary, showStreak, onStart, onPractice)
                        Tools(onFromNote, onMakeCards, onQuiz, onTimer)
                    }
                    val stats: @Composable () -> Unit = {
                        ActivityCard(home.stats.heatmap.takeLast(91), onStatistics)
                        if (home.stats.forecast.isNotEmpty()) Forecast(home.stats.forecast)
                    }
                    if (wide) {
                        Row(horizontalArrangement = gap) {
                            Column(Modifier.weight(1.45f), verticalArrangement = gap) {
                                plan()
                                DeckList(overview.shelf, home.retention, onDeck, onSettings, onNewDeck)
                            }
                            Column(Modifier.weight(1f), verticalArrangement = gap) { stats() }
                        }
                    } else {
                        plan()
                        stats()
                        DeckList(overview.shelf, home.retention, onDeck, onSettings, onNewDeck)
                    }
                }
            }
        }
    }
}

@Composable
private fun TodayCard(home: StudyHome, summary: StudySummary, showStreak: Boolean, onStart: () -> Unit, onPractice: () -> Unit) {
    val ink = LocalInkColors.current
    val o = home.overview
    val waiting = o.waiting
    LumenGlow(live = false, modifier = Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Text(stringResource(R.string.study_today), style = MaterialTheme.typography.labelLarge, color = ink.accent)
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
                InkButton(stringResource(R.string.study_start), onStart, Modifier.testTag("studyStart"), icon = painterResource(R.drawable.ic_play))
            } else {
                o.nextDueMs?.let {
                    val next = StudyFormat.whenDue(LocalContext.current, it)
                    Detail(stringResource(R.string.study_next_back, "\u2066$next\u2069"))
                }
            }
            InkButton(
                stringResource(R.string.study_practice_more), onPractice, Modifier.testTag("studyPractice"),
                if (waiting > 0) InkButtonStyle.Quiet else InkButtonStyle.Primary,
            )
            if (o.dailyGoal > 0) GoalCard(o.studiedToday, o.dailyGoal)
            if (showStreak && o.streak > 0) {
                StreakChip(o.streak)
                Detail(pluralStringResource(R.plurals.study_best_days, o.bestStreak, o.bestStreak))
            }
        }
    }
}

private data class Tool(val title: Int, val hint: Int, val icon: Int, val hue: LumenTileHue, val tag: String, val action: () -> Unit)

@Composable
private fun Tools(fromNote: (() -> Unit)?, handwriting: () -> Unit, quiz: () -> Unit, timer: () -> Unit) {
    val tools = buildList {
        if (fromNote != null) add(Tool(R.string.lumen_study_ai, R.string.lumen_study_ai_hint, R.drawable.ic_note, LumenTileHue.Purple, "studyCardsFromNote", fromNote))
        add(Tool(R.string.cfn_from_handwriting, R.string.lumen_study_handwriting, R.drawable.ic_lasso, LumenTileHue.Orange, "studyMakeCards", handwriting))
        add(Tool(R.string.study_quiz, R.string.lumen_study_quiz, R.drawable.ic_callout_help, LumenTileHue.Cobalt, "studyQuiz", quiz))
        add(Tool(R.string.timer_study_timer, R.string.lumen_study_timer, R.drawable.ic_kb_timer, LumenTileHue.Green, "studyTimer", timer))
    }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val columns = if (maxWidth >= 300.dp * LocalDensity.current.fontScale) 2 else 1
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
                            LumenSettingsTile(painterResource(tool.icon), tool.hue)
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
    LumenCard(Modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth().padding(Spacing.s4), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Heading(stringResource(R.string.study_last_3_months), Modifier.padding(vertical = Spacing.s3))
                InkButton(stringResource(R.string.study_statistics), onStatistics, Modifier.testTag("studyStatistics"), InkButtonStyle.Quiet)
            }
            Detail(stringResource(R.string.study_heat_label, counts.count { it > 0 }, counts.size))
            // The squares follow the card's width (13 weeks across), so the grid fills it on a phone; a fixed height would
            // size them by height and leave a gap beside the grid.
            BoxWithConstraints(Modifier.fillMaxWidth()) {
                val weeks = (counts.size + 6) / 7
                val gap = 3.dp
                val side = (maxWidth - gap * (weeks - 1).coerceAtLeast(0)) / weeks.coerceAtLeast(1)
                Heatmap(counts, Modifier.fillMaxWidth().height(side * 7 + gap * 6).clearAndSetSemantics {}, outlined = true)
            }
            HeatLegend(outlined = true)
        }
    }
}

@Composable
private fun Forecast(counts: List<Int>) {
    val ink = LocalInkColors.current
    val locale = StudyFormat.locale(LocalContext.current)
    val days = forecastDays(counts, LocalDate.now(), locale)
    val peak = days.maxOf { it.second }.coerceAtLeast(1)
    LumenCard(Modifier.fillMaxWidth().testTag("studyForecast")) {
        Column(Modifier.padding(Spacing.s4), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            Heading(stringResource(R.string.study_next_7))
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
                            Spacer(Modifier.width(18.dp).height(72.dp * (count.toFloat() / peak))
                                .background(if (index == 0) ink.accent else ink.onSurfaceMuted, RoundedCornerShape(6.dp)))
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
                        LumenSettingsTile(painterResource(R.drawable.ic_kb_cards), hues[index % hues.size])
                        Column {
                            Text(title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                            Detail(deckLine(deck))
                            if (deck.deck in retention) {
                                val stat = retention[deck.deck]
                                Detail(when {
                                    stat == null -> stringResource(R.string.deck_retention_failed)
                                    stat.reviews == 0 -> stringResource(R.string.deck_no_reviews)
                                    stat.percent == null -> stringResource(R.string.deck_retention_failed)
                                    else -> stringResource(R.string.deck_retention_count, stat.percent, stat.reviews)
                                })
                            }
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
