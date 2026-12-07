// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.style.ResolvedTextDirection
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.NoteSession
import kotlin.math.roundToInt

/*
 * The editor's flashcard icons (LRN-03): a small card icon after the first line of each card
 * block. Its menu tells the deck, how many cards the block makes and any problem with it.
 */

/** The note's card blocks, read again after each save. */
@Composable
fun rememberCardMarks(repository: InkRepository, path: String, text: String): List<CardMarkInfo> {
    var marks by remember(path) { mutableStateOf<List<CardMarkInfo>>(emptyList()) }
    LaunchedEffect(path, text, repository.settingsRevision) {
        // Cards come from the saved note, so wait for the save after typing.
        if (marks.isNotEmpty() || text.contains("::") || text.contains("#flashcards")) delay(NoteSession.SAVE_DELAY_MS + 300)
        marks = runCatching { repository.studying { cardMarks(path) } }.getOrDefault(emptyList())
    }
    return marks
}

/** The room kept at the end of a note with cards, so an icon fits after a full line. */
val CardMarkGutter = 24.dp

/** Builds a single-card review session request for [mark] in [path]. */
fun reviewRequestFor(path: String, mark: CardMarkInfo): StudySessionRequest =
    StudySessionRequest(
        deck = mark.deck,
        title = StudyFormat.deckTitle(mark.deck),
        only = MadeCards(path, mark.id, mark.sides),
    )

/**
 * Draws the icons over a text field's [layout]; goes in the field's decoration box, whose inner
 * field leaves [CardMarkGutter] free at its end.
 */
@Composable
fun BoxScope.CardMarkIcons(
    marks: List<CardMarkInfo>,
    layout: TextLayoutResult?,
    onReviewNow: ((CardMarkInfo) -> Unit)? = null,
) {
    if (marks.isEmpty() || layout == null) return
    val text = layout.layoutInput.text.text
    val density = LocalDensity.current
    val icon = with(density) { 20.dp.toPx() }
    val gap = with(density) { Spacing.s1.toPx() }
    val gutter = with(density) { CardMarkGutter.toPx() }
    // In a right-to-left frame the gutter is on the left, before the text.
    val inset = if (LocalLayoutDirection.current == LayoutDirection.Rtl) gutter else 0f
    val starts = remember(text) { lineStarts(text) }
    for (mark in marks) {
        val offset = starts.getOrNull(mark.line) ?: continue
        val line = layout.getLineForOffset(offset)
        val top = layout.getLineTop(line)
        val height = layout.getLineBottom(line) - top
        val rtl = layout.getParagraphDirection(offset) == ResolvedTextDirection.Rtl
        val width = layout.size.width.toFloat()
        // The edges of the last glyph: styled runs (a cloze highlight) can reach past getLineRight.
        val last = (layout.getLineEnd(line, visibleEnd = true) - 1).coerceAtLeast(layout.getLineStart(line))
        val glyph = layout.getBoundingBox(last)
        val x = inset + if (rtl) {
            (minOf(layout.getLineLeft(line), glyph.left) - gap - icon).coerceAtLeast(-inset)
        } else {
            (maxOf(layout.getLineRight(line), glyph.right) + gap).coerceAtMost(width + gutter - inset - icon)
        }
        val y = top + (height - icon) / 2
        CardMarkIcon(
            mark = mark,
            onReviewNow = onReviewNow,
            modifier = Modifier.align(AbsoluteAlignment.TopLeft).absoluteOffset { IntOffset(x.roundToInt(), y.roundToInt()) },
        )
    }
}

@Composable
private fun CardMarkIcon(mark: CardMarkInfo, onReviewNow: ((CardMarkInfo) -> Unit)?, modifier: Modifier) {
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    val lines = listOfNotNull(
        stringResource(R.string.study_deck_of, StudyFormat.deckTitle(mark.deck)),
        pluralStringResource(R.plurals.study_card_count, mark.sides, mark.sides),
        when (mark.warning) {
            "no-answer" -> stringResource(R.string.study_no_answer)
            "duplicate" -> stringResource(R.string.study_duplicate)
            else -> null
        },
    )
    val label = stringResource(R.string.study_flashcard) + ", " + lines.joinToString(", ")
    Box(modifier) {
        Icon(
            painterResource(if (mark.warning != null) R.drawable.ic_alert else R.drawable.ic_kb_cards),
            contentDescription = null,
            tint = if (mark.warning != null) ink.warning else ink.onSurfaceMuted,
            modifier = Modifier
                .size(20.dp)
                .clickable(role = Role.Button) { open = true }
                .semantics { contentDescription = label }
                .testTag("cardMark:${mark.line}"),
        )
        InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            for (line in lines) {
                Text(
                    line,
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurface,
                    modifier = Modifier.widthIn(max = 320.dp).padding(horizontal = Spacing.s4, vertical = Spacing.s1),
                )
            }
            if (onReviewNow != null && mark.warning != "no-answer") {
                HorizontalDivider(color = ink.outline)
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.study_review_now)) },
                    leadingIcon = { Icon(painterResource(R.drawable.ic_play), contentDescription = null, modifier = Modifier.size(18.dp)) },
                    onClick = {
                        open = false
                        onReviewNow(mark)
                    },
                    modifier = Modifier.testTag("cardMarkReview:${mark.line}"),
                )
            }
        }
    }
}

/** The offset where each line of [text] starts. */
internal fun lineStarts(text: String): List<Int> {
    val out = mutableListOf(0)
    text.forEachIndexed { i, c -> if (c == '\n') out += i + 1 }
    return out
}
