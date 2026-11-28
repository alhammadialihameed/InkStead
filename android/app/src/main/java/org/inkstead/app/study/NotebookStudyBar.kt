// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.FlashcardTokens

/*
 * Flow 6 in the notebook's title bar and beside the page: "Lasso picks cards" (Make A1) and the
 * tape card (Tape A2) with the strips on the page, "Make N occlusion cards" and "Peel all".
 */

/** "Lasso picks cards": a pill in the title bar, tinted while the lasso picks cards. */
@Composable
fun LassoPicksButton(on: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(10.dp)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier
            .heightIn(min = 40.dp)
            .clip(shape)
            .background(if (on) ink.accentContainer else Color.Transparent, shape)
            // Phase 5 (M3 sizes, 5.7): the accent edge carries "on".
            .then(if (on) Modifier.border(1.5.dp, org.inkstead.inkdesign.FormatBarTokens.onEdge(ink), shape) else Modifier)
            .clickable(role = Role.Switch, onClick = onClick)
            .semantics { toggleableState = ToggleableState(on) }
            .padding(horizontal = 12.dp)
            .testTag("lassoPicksCards"),
    ) {
        val color = if (on) ink.onAccentContainer else ink.onSurface
        Icon(painterResource(R.drawable.ic_lasso), contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
        Text(stringResource(R.string.study_lasso_picks), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = color, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
    }
}

/**
 * The card beside the page while the tape tool is out (flow 6 "Tape" A2): how many strips the
 * page has, what they are for, and the two things to do with them.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TapeCard(
    cards: NotebookCards,
    /** The page's strips, counted again by the editor after each save of the page. */
    strips: Int,
    scope: CoroutineScope,
    /** Peels every strip, or covers them all again when they are all peeled, as in the prototype. */
    onPeelAll: () -> Unit,
    onToast: (String) -> Unit,
    /** "Study them now" (Tape A3): a session of just the cards the tape made. */
    onStudy: ((MadeCards) -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val made = cards.tapeMade
    if (made != null) {
        TapeMadeCard(made, onStudy, onClose = { cards.tapeMade = null }, modifier)
        return
    }
    val ink = LocalInkColors.current
    val resources = LocalContext.current.resources
    val failed = stringResource(R.string.study_card_failed)
    val shape = RoundedCornerShape(Radius.l)
    Row(
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        modifier = modifier
            .shadow(10.dp, shape)
            .background(ink.surfaceRaised, shape)
            .border(1.dp, ink.outline, shape)
            .padding(Spacing.s4)
            .testTag("tapeCard"),
    ) {
        Box(contentAlignment = Alignment.Center, modifier = Modifier.size(36.dp).background(ink.warningContainer, RoundedCornerShape(10.dp))) {
            Icon(painterResource(R.drawable.ic_kb_cards), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(18.dp))
        }
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.weight(1f)) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    pluralStringResource(R.plurals.study_tape_strips, strips, strips),
                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                    color = ink.onSurface,
                    modifier = Modifier.semantics { heading() },
                )
                Text(stringResource(R.string.study_tape_line), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                val pill = RoundedCornerShape(11.dp)
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(7.dp),
                    modifier = Modifier
                        .heightIn(min = 40.dp)
                        .clip(pill)
                        .background(ink.accent, pill)
                        .clickable(role = Role.Button) {
                            scope.launch {
                                cards.occlusionFromTape()
                                    .onSuccess { n -> onToast(resources.getQuantityString(R.plurals.study_occlusion_saved, n, n)) }
                                    .onFailure { onToast("$failed: ${it.message}") }
                            }
                        }
                        .padding(horizontal = 14.dp)
                        .testTag("tapeMakeCards"),
                ) {
                    Icon(painterResource(R.drawable.ic_kb_cards), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(16.dp))
                    Text(
                        pluralStringResource(R.plurals.study_make_occlusion, strips, strips),
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                        color = ink.onAccent,
                        maxLines = 1,
                    )
                }
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .heightIn(min = 40.dp)
                        .clip(pill)
                        .background(ink.surfaceRaised, pill)
                        .border(1.dp, ink.outline, pill)
                        .clickable(role = Role.Button, onClick = onPeelAll)
                        .padding(horizontal = 14.dp)
                        .testTag("tapePeelAll"),
                ) {
                    Text(
                        stringResource(R.string.study_peel_all),
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                        color = ink.onSurface,
                        maxLines = 1,
                    )
                }
            }
        }
    }
}

/** Tape A3 after the cards are made: how many, where, and "Study them now". */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TapeMadeCard(made: MadeCards, onStudy: ((MadeCards) -> Unit)?, onClose: () -> Unit, modifier: Modifier) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(Radius.l)
    Row(
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        modifier = modifier
            .shadow(10.dp, shape)
            .background(ink.surfaceRaised, shape)
            .border(1.dp, ink.outline, shape)
            .padding(Spacing.s4)
            .testTag("tapeMade"),
    ) {
        Box(contentAlignment = Alignment.Center, modifier = Modifier.size(36.dp).background(ink.accentContainer, RoundedCornerShape(10.dp))) {
            Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(18.dp))
        }
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.weight(1f)) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                val deck = OnlyMade.deckName(made.deckFile).ifEmpty { stringResource(R.string.study_notebook_deck) }
                Text(
                    pluralStringResource(R.plurals.r2_tape_made, made.count, made.count, deck),
                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                    color = ink.onSurface,
                    modifier = Modifier.semantics { heading() },
                )
                Text(stringResource(R.string.r2_tape_made_line), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                val pill = RoundedCornerShape(11.dp)
                if (onStudy != null) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(7.dp),
                        modifier = Modifier
                            .heightIn(min = 48.dp)
                            .clip(pill)
                            .background(ink.accent, pill)
                            .clickable(role = Role.Button) {
                                onClose()
                                onStudy(made)
                            }
                            .padding(horizontal = 14.dp)
                            .testTag("tapeStudyNow"),
                    ) {
                        Icon(painterResource(R.drawable.ic_play), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(16.dp))
                        Text(stringResource(R.string.r2_study_them_now), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = ink.onAccent, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                    }
                }
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .clip(pill)
                        .background(ink.surfaceRaised, pill)
                        .border(1.dp, ink.outline, pill)
                        .clickable(role = Role.Button, onClick = onClose)
                        .padding(horizontal = 14.dp)
                        .testTag("tapeNotNow"),
                ) {
                    Text(stringResource(R.string.r2_not_now), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                }
            }
        }
    }
}

/**
 * The Tape pill in the title bar (flow 6, Main): takes the tape out, and while it is out shows
 * on the warning tint and puts it away again.
 */
@Composable
fun TapePill(on: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(11.dp)
    val label = stringResource(if (on) R.string.r2_tape_pill_on else R.string.r2_tape_pill_off)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier
            .heightIn(min = 48.dp)
            .clip(shape)
            .clickable(role = Role.Switch, onClick = onClick)
            .semantics(mergeDescendants = true) {
                toggleableState = ToggleableState(on)
                contentDescription = label
            }
            .padding(vertical = 6.dp)
            .background(if (on) ink.warningContainer else Color.Transparent, shape)
            .heightIn(min = 36.dp)
            .padding(horizontal = 12.dp)
            .testTag("tapePill"),
    ) {
        val color = ink.onSurface
        Icon(painterResource(R.drawable.ic_tape), contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
        Text(stringResource(R.string.r2_tape_pill), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = color, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
    }
}

/**
 * Quick mode over the page (flow 6, Make A2): the cards made here in a strip, then the pill with
 * what to lasso next, the count and Done. The side panel is not opened in quick mode.
 */
@Composable
fun QuickModeBar(cards: NotebookCards, notebook: String, onDone: () -> Unit, modifier: Modifier = Modifier) {
    val draft = cards.draft ?: return
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = modifier.testTag("quickModeBar")) {
        val made = cards.madeHere
        if (made.isNotEmpty()) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).testTag("madeHere"),
            ) {
                Column(Modifier.widthIn(max = 140.dp)) {
                    Text(
                        stringResource(R.string.r2_made_here),
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                        color = ink.onSurface,
                        modifier = Modifier.semantics { heading() },
                    )
                    Text(stringResource(R.string.r2_made_here_from, notebook), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted, maxLines = 2)
                }
                val q = stringResource(R.string.r2_card_question)
                val a = stringResource(R.string.r2_card_answer)
                for (card in made) {
                    val shape = RoundedCornerShape(14.dp)
                    Column(
                        modifier = Modifier
                            .width(196.dp)
                            .shadow(2.dp, shape)
                            .background(FlashcardTokens.face(ink), shape)
                            .border(1.dp, ink.outline, shape)
                            .padding(horizontal = 14.dp, vertical = 12.dp)
                            .semantics(mergeDescendants = true) { contentDescription = "$q, $a" },
                    ) {
                        card.question?.let { Image(it, contentDescription = null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxWidth().height(40.dp)) }
                        DashedRule(ink.outline)
                        card.answer?.let { Image(it, contentDescription = null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxWidth().height(28.dp)) }
                    }
                }
            }
        }
        val pill = RoundedCornerShape(24.dp)
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier
                .align(Alignment.CenterHorizontally)
                .shadow(10.dp, pill)
                .background(ink.surfaceRaised, pill)
                .border(1.dp, ink.outline, pill)
                .padding(start = 18.dp, end = 8.dp, top = 6.dp, bottom = 6.dp)
                .testTag("quickPill"),
        ) {
            Icon(painterResource(R.drawable.ic_lasso), contentDescription = null, tint = ink.accent, modifier = Modifier.size(20.dp))
            Text(stringResource(R.string.study_quick_mode), style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            val line = if (QuickSteps.step(draft) == QuickSteps.Step.Question) R.string.r2_quick_line else R.string.study_now_answer
            Text(
                stringResource(line),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                maxLines = 2,
                modifier = Modifier.weight(1f, fill = false).semantics { liveRegion = LiveRegionMode.Polite },
            )
            val n = cards.quickMade
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier.heightIn(min = 32.dp).background(ink.accentContainer, RoundedCornerShape(16.dp)).padding(horizontal = 12.dp),
            ) {
                Text(pluralStringResource(R.plurals.r2_cards, n, n), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = ink.onAccentContainer, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, modifier = Modifier.testTag("quickCount"))
            }
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .heightIn(min = 48.dp)
                    .clip(RoundedCornerShape(18.dp))
                    .clickable(role = Role.Button, onClick = onDone)
                    .padding(vertical = 6.dp)
                    .background(ink.accent, RoundedCornerShape(18.dp))
                    .heightIn(min = 36.dp)
                    .padding(horizontal = 16.dp)
                    .testTag("quickDone"),
            ) {
                Text(stringResource(R.string.study_done), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = ink.onAccent, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
private fun DashedRule(color: Color) {
    androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().padding(vertical = 8.dp).height(1.dp)) {
        drawLine(
            color,
            androidx.compose.ui.geometry.Offset(0f, 0f),
            androidx.compose.ui.geometry.Offset(size.width, 0f),
            strokeWidth = 1.dp.toPx(),
            pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx())),
        )
    }
}
