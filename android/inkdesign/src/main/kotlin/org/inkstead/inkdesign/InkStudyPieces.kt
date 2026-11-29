// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

// Study and tasks (group 7). The same names and scope as HarmonyOS's InkStudyPieces.

/** The cards of a session as segments: [done] of [total] filled; read as "Card 4 of 7" ([spoken]). */
@Composable
fun InkSessionSegments(done: Int, total: Int, spoken: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        horizontalArrangement = Arrangement.spacedBy(3.dp),
        modifier = modifier.fillMaxWidth().semantics {
            contentDescription = spoken
            progressBarRangeInfo = ProgressBarRangeInfo(done.toFloat(), 0f..total.toFloat())
        },
    ) {
        repeat(total) { i ->
            Box(Modifier.weight(1f).height(4.dp).background(if (i < done) FlashcardTokens.segmentDone(ink) else FlashcardTokens.segment(ink), RoundedCornerShape(2.dp)))
        }
    }
}

/**
 * Flashcard (`flashcard.json`): one face of a card ([label]: Question, Answer) with its [content]; a tap turns it
 * ([onTurn]). [spoken] reads it ("Question: What does a pendulum's period depend on? Double-tap to show the answer").
 */
@Composable
fun InkFlashcard(label: String, spoken: String, onTurn: () -> Unit, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        onClick = onTurn,
        shape = RoundedCornerShape(20.dp),
        color = FlashcardTokens.face(ink),
        border = BorderStroke(1.dp, FlashcardTokens.edge(ink)),
        modifier = modifier.fillMaxWidth().heightIn(min = 200.dp).semantics(mergeDescendants = true) { contentDescription = spoken },
    ) {
        Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(label, style = MaterialTheme.typography.labelLarge, color = FlashcardTokens.label(ink))
            content()
        }
    }
}

/** A kind of card to make (Basic, Cloze, Type in): its [title] and [line], one chosen, a radio button. */
@Composable
fun InkCardTypeTile(title: String, line: String, chosen: Boolean, onChoose: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = if (chosen) FlashcardTokens.typeChosenFill(ink) else FlashcardTokens.typeFill(ink),
        border = BorderStroke(if (chosen) 2.dp else 1.dp, if (chosen) FlashcardTokens.typeChosenEdge(ink) else FlashcardTokens.typeEdge(ink)),
        modifier = modifier.heightIn(min = 72.dp).selectable(selected = chosen, role = Role.RadioButton, onClick = onChoose),
    ) {
        Column(Modifier.padding(12.dp)) {
            Text(title, style = MaterialTheme.typography.titleSmall, color = if (chosen) FlashcardTokens.typeChosenText(ink) else FlashcardTokens.typeTitle(ink))
            Text(line, style = MaterialTheme.typography.bodySmall, color = FlashcardTokens.typeLine(ink))
        }
    }
}

/**
 * Review buttons (`review-buttons.json`), one: the grade ([label]: Again, Hard, Good, Easy) over its [interval] ("1
 * day"); [main] for Good, the suggested one. Read as "Good, again in 1 day, button" ([spoken]).
 */
@Composable
fun InkReviewButton(label: String, interval: String, spoken: String, onClick: () -> Unit, modifier: Modifier = Modifier, main: Boolean = false, enabled: Boolean = true) {
    val ink = LocalInkColors.current
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(14.dp),
        color = when { !enabled -> ReviewButtonsTokens.disabledFill(ink); main -> ReviewButtonsTokens.mainFill(ink); else -> ReviewButtonsTokens.fill(ink) },
        border = if (main && enabled) null else BorderStroke(1.dp, if (enabled) ReviewButtonsTokens.edge(ink) else ReviewButtonsTokens.disabledEdge(ink)),
        modifier = modifier.heightIn(min = 56.dp).semantics(mergeDescendants = true) { contentDescription = spoken },
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp)) {
            val c = when { !enabled -> ReviewButtonsTokens.disabledLabel(ink); main -> ReviewButtonsTokens.mainLabel(ink); else -> ReviewButtonsTokens.label(ink) }
            Text(label, style = MaterialTheme.typography.labelLarge, color = c)
            Text(interval, style = MaterialTheme.typography.labelSmall, color = if (main && enabled) c else ReviewButtonsTokens.interval(ink))
        }
    }
}

/** One day in the statistics: how many were right, again, hard, good, easy. */
class InkStatsDay(val right: Int, val again: Int)

/**
 * Study statistics (`study-statistics.json`): a card with its [title] and [summary] ("212 this week, 86 percent right")
 * and the reviews a day as bars (right and again), today marked. [dayWords] reads each day for TalkBack.
 */
@Composable
fun InkStatsCard(title: String, summary: String, days: List<InkStatsDay>, today: Int, dayWords: (Int) -> String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    OutlinedCard(colors = CardDefaults.outlinedCardColors(containerColor = StudyStatisticsTokens.card(ink)), border = BorderStroke(1.dp, StudyStatisticsTokens.cardEdge(ink)), modifier = modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(title, style = MaterialTheme.typography.titleSmall, color = StudyStatisticsTokens.title(ink))
            Text(summary, style = MaterialTheme.typography.bodyMedium, color = StudyStatisticsTokens.summary(ink))
            Row(Modifier.fillMaxWidth().height(120.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.Bottom) {
                val most = (days.maxOfOrNull { it.right + it.again } ?: 1).coerceAtLeast(1)
                days.forEachIndexed { i, d ->
                    Canvas(Modifier.weight(1f).height(120.dp).semantics { contentDescription = dayWords(i) }) {
                        val hRight = size.height * d.right / most
                        val hAgain = size.height * d.again / most
                        if (i == today) drawRect(StudyStatisticsTokens.todayBand(ink), Offset.Zero, size)
                        drawRect(StudyStatisticsTokens.right(ink), Offset(0f, size.height - hRight), Size(size.width, hRight))
                        drawRect(StudyStatisticsTokens.again(ink), Offset(0f, size.height - hRight - hAgain), Size(size.width, hAgain))
                    }
                }
            }
        }
    }
}

/** Streak (`streak.json`): the days in a row ([count]), a [note] (goal), and the week's days, each studied or not. */
@Composable
fun InkStreak(count: String, note: String, days: List<Pair<String, Boolean>>, today: Int, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(count, style = MaterialTheme.typography.titleLarge, color = StreakTokens.count(ink))
        Text(note, style = MaterialTheme.typography.bodyMedium, color = StreakTokens.note(ink))
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            days.forEachIndexed { i, (letter, studied) ->
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .size(32.dp)
                            .background(if (studied) StreakTokens.dayFill(ink) else Color.Transparent, CircleShape)
                            .border(if (i == today) 2.dp else 1.dp, if (i == today) StreakTokens.todayRing(ink) else StreakTokens.dayEdge(ink), CircleShape),
                    ) { if (studied) Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = StreakTokens.check(ink), modifier = Modifier.size(16.dp)) }
                    Text(letter, style = MaterialTheme.typography.labelSmall, color = if (i == today) StreakTokens.todayLetter(ink) else StreakTokens.dayLetter(ink))
                }
            }
        }
    }
}

/** The streak as a small pill (on the Study tab): "12 days". */
@Composable
fun InkStreakPill(text: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(50), color = StreakTokens.pillFill(ink), modifier = modifier) {
        Text(text, style = MaterialTheme.typography.labelMedium, color = StreakTokens.pillText(ink), modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp))
    }
}

/**
 * Study timer (`study-timer.json`): the time left ([time]) on a ring ([progress], 0 to 1; [onBreak] colors it as a
 * break), its [label] ("block 2 of 4"); a tap opens its controls. Read as "Study timer, 18 minutes left, block 2 of 4,
 * button" ([spoken]); [announce] is said once, politely (the break).
 */
@Composable
fun InkStudyTimer(time: String, label: String, progress: Float, spoken: String, onClick: () -> Unit, modifier: Modifier = Modifier, onBreak: Boolean = false, announce: String? = null) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(160.dp)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) { contentDescription = spoken; if (announce != null) liveRegion = LiveRegionMode.Polite },
    ) {
        Canvas(Modifier.size(160.dp)) {
            val w = 10.dp.toPx()
            drawArc(StudyTimerTokens.track(ink), 0f, 360f, false, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), style = Stroke(w))
            drawArc(if (onBreak) StudyTimerTokens.`break`(ink) else StudyTimerTokens.progress(ink), -90f, 360f * progress.coerceIn(0f, 1f), false, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), style = Stroke(w))
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clearAndSetSemantics {}) {
            Text(time, style = MaterialTheme.typography.headlineMedium, color = StudyTimerTokens.time(ink))
            Text(label, style = MaterialTheme.typography.labelMedium, color = StudyTimerTokens.label(ink))
        }
    }
}

/** A timer preset to choose ("25 / 5"), one chosen, a radio button. */
@Composable
fun InkTimerPreset(text: String, chosen: Boolean, onChoose: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(
        shape = RoundedCornerShape(50),
        color = if (chosen) StudyTimerTokens.chosenFill(ink) else Color.Transparent,
        border = BorderStroke(if (chosen) 1.5.dp else 1.dp, if (chosen) StudyTimerTokens.chosenEdge(ink) else StudyTimerTokens.chipEdge(ink)),
        modifier = modifier.heightIn(min = 48.dp).selectable(selected = chosen, role = Role.RadioButton, onClick = onChoose),
    ) {
        Box(contentAlignment = Alignment.Center, modifier = Modifier.padding(horizontal = 16.dp)) {
            Text(text, style = MaterialTheme.typography.labelLarge, color = if (chosen) StudyTimerTokens.chosenText(ink) else StudyTimerTokens.chipText(ink))
        }
    }
}

/**
 * Deck tile (`deck-tile.json`): a deck with its [name], [meta] (48 cards) and the new, learning and due counts; a tap
 * studies it, a long press opens more. Read as [spoken].
 */
@Composable
fun InkDeckTile(name: String, meta: String, newCount: String, learning: String, due: String, spoken: String, onStudy: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(
        onClick = onStudy,
        shape = RoundedCornerShape(16.dp),
        color = DeckTileTokens.card(ink),
        border = BorderStroke(1.dp, DeckTileTokens.edge(ink)),
        modifier = modifier.widthIn(min = 140.dp).semantics(mergeDescendants = true) { contentDescription = spoken },
    ) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(name, style = MaterialTheme.typography.titleSmall, color = DeckTileTokens.name(ink))
            Text(meta, style = MaterialTheme.typography.bodySmall, color = DeckTileTokens.meta(ink))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(newCount, style = MaterialTheme.typography.labelLarge, color = DeckTileTokens.new(ink))
                Text(learning, style = MaterialTheme.typography.labelLarge, color = DeckTileTokens.learning(ink))
                Text(due, style = MaterialTheme.typography.labelLarge, color = DeckTileTokens.due(ink))
            }
        }
    }
}

/** A quiz option's state. */
enum class InkQuizState { Open, Right, Wrong, Almost }

/**
 * Quiz (`quiz.json`), one option: its [key] (A, B) and [text]; after answering it shows Right or Wrong with its mark.
 * Read as "B, The mass of the bob, button".
 */
@Composable
fun InkQuizOption(key: String, text: String, state: InkQuizState, onPick: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val (fill, edge) = when (state) {
        InkQuizState.Open -> QuizTokens.optionFill(ink) to QuizTokens.optionEdge(ink)
        InkQuizState.Right -> QuizTokens.rightFill(ink) to QuizTokens.rightEdge(ink)
        InkQuizState.Wrong -> QuizTokens.wrongFill(ink) to QuizTokens.wrongEdge(ink)
        InkQuizState.Almost -> QuizTokens.almostFill(ink) to QuizTokens.almostMark(ink)
    }
    Surface(
        onClick = onPick,
        enabled = state == InkQuizState.Open,
        shape = RoundedCornerShape(14.dp),
        color = fill,
        border = BorderStroke(if (state == InkQuizState.Open) 1.dp else 2.dp, edge),
        modifier = modifier.fillMaxWidth().heightIn(min = 56.dp).semantics(mergeDescendants = true) { role = Role.Button },
    ) {
        Row(Modifier.padding(horizontal = 14.dp, vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(key, style = MaterialTheme.typography.titleSmall, color = QuizTokens.optionKey(ink))
            Text(text, style = MaterialTheme.typography.bodyLarge, color = QuizTokens.optionText(ink), modifier = Modifier.weight(1f))
            when (state) {
                InkQuizState.Right -> Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = QuizTokens.rightMark(ink))
                InkQuizState.Wrong -> Icon(painterResource(InkIcon.Close.res), contentDescription = null, tint = QuizTokens.wrongMark(ink))
                else -> {}
            }
        }
    }
}

/** The quiz's score: [score] ("8 / 10") on a ring filled to [share], read with it. */
@Composable
fun InkQuizScore(score: String, share: Float, spoken: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Box(contentAlignment = Alignment.Center, modifier = modifier.size(120.dp).semantics(mergeDescendants = true) { contentDescription = spoken }) {
        Canvas(Modifier.size(120.dp)) {
            val w = 8.dp.toPx()
            drawArc(QuizTokens.scoreTrack(ink), 0f, 360f, false, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), style = Stroke(w))
            drawArc(QuizTokens.scoreRing(ink), -90f, 360f * share.coerceIn(0f, 1f), false, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), style = Stroke(w))
        }
        Text(score, style = MaterialTheme.typography.titleLarge, color = QuizTokens.scoreText(ink), modifier = Modifier.clearAndSetSemantics {})
    }
}

/** Card mark (`card-mark.json`): the mark in the margin beside a line that is a flashcard; a tap shows its details. */
@Composable
fun InkCardMark(spoken: String, onClick: () -> Unit, modifier: Modifier = Modifier, tinted: Boolean = true) {
    val ink = LocalInkColors.current
    Box(contentAlignment = Alignment.Center, modifier = modifier.size(48.dp).clickable(role = Role.Button, onClick = onClick).semantics { contentDescription = spoken }) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.size(24.dp).background(if (tinted) CardMarkTokens.fill(ink) else CardMarkTokens.fillUntinted(ink), RoundedCornerShape(6.dp)).border(1.dp, if (tinted) CardMarkTokens.ring(ink) else CardMarkTokens.ringUntinted(ink), RoundedCornerShape(6.dp)),
        ) { Icon(painterResource(InkIcon.Note.res), contentDescription = null, tint = if (tinted) CardMarkTokens.icon(ink) else CardMarkTokens.iconUntinted(ink), modifier = Modifier.size(14.dp)) }
    }
}

/**
 * Writing pad (`writing-pad.json`): a scratch area to write with the pen while studying ([name], "Scratch area, not
 * saved"), its lines, and Clear ([clearLabel]). [content] is the app's canvas.
 */
@Composable
fun InkWritingPad(name: String, clearLabel: String, onClear: () -> Unit, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit = {}) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(name, style = MaterialTheme.typography.labelLarge, color = WritingPadTokens.title(ink), modifier = Modifier.weight(1f))
            InkButton(clearLabel, onClear, style = InkButtonStyle.Quiet)
        }
        Box(
            Modifier
                .fillMaxWidth()
                .aspectRatio(2f)
                .background(WritingPadTokens.paper(ink), RoundedCornerShape(12.dp))
                .border(1.dp, WritingPadTokens.edge(ink), RoundedCornerShape(12.dp))
                .semantics { contentDescription = name },
            content = content,
        )
    }
}
