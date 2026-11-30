// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ElevatedCard
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.PlainTooltip
import androidx.compose.material3.RichTooltip
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TooltipBox
import androidx.compose.material3.TooltipDefaults
import androidx.compose.material3.TooltipState
import androidx.compose.material3.Button
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * Tip (group 3, `design/elements/tip.json`): a short tip anchored to what it explains ([anchor]): [title], [text], and
 * [actionLabel] (Got it). Android ladder step: native, the Material 3 RichTooltip in a TooltipBox, persistent, with
 * its caret; [state] shows and hides it.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkTip(
    title: String,
    text: String,
    state: TooltipState,
    actionLabel: String,
    onAction: () -> Unit,
    modifier: Modifier = Modifier,
    anchor: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    TooltipBox(
        positionProvider = TooltipDefaults.rememberTooltipPositionProvider(androidx.compose.material3.TooltipAnchorPosition.Below),
        tooltip = {
            RichTooltip(
                title = { Text(title) },
                action = { TextButton(onClick = onAction, colors = ButtonDefaults.textButtonColors(contentColor = TipTokens.action(ink))) { Text(actionLabel) } },
                caretShape = TooltipDefaults.caretShape(),
                colors = TooltipDefaults.richTooltipColors(
                    containerColor = TipTokens.container(ink),
                    contentColor = TipTokens.text(ink),
                    titleContentColor = TipTokens.label(ink),
                    actionContentColor = TipTokens.action(ink),
                ),
                modifier = Modifier.border(1.dp, TipTokens.edge(ink), RoundedCornerShape(12.dp)),
            ) { Text(text) }
        },
        state = state,
        modifier = modifier,
    ) { anchor() }
}

/**
 * Context bar (group 3, `design/elements/context-bar.json`): a slim bar under the title that says the note is in a
 * special mode or has one thing to offer ([words], "This looks like a scan. Recognize text?"), with at most three
 * short actions: quiet ones ([quiet]) and one main one ([mainLabel]). Android ladder step: none, so our own bar; a
 * polite live region.
 */
@Composable
fun InkContextBar(
    words: String,
    modifier: Modifier = Modifier,
    quiet: List<Pair<String, () -> Unit>> = emptyList(),
    mainLabel: String? = null,
    onMain: () -> Unit = {},
) {
    val ink = LocalInkColors.current
    Surface(color = ContextBarTokens.fill(ink), border = BorderStroke(1.dp, ContextBarTokens.edge(ink)), modifier = modifier.fillMaxWidth().semantics { liveRegion = LiveRegionMode.Polite }) {
        SideOrUnder(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp)) {
            Text(words, style = MaterialTheme.typography.bodyMedium, color = ContextBarTokens.words(ink), modifier = Modifier.padding(vertical = 8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                quiet.take(if (mainLabel != null) 2 else 3).forEach { (label, act) ->
                    TextButton(onClick = act, colors = ButtonDefaults.textButtonColors(contentColor = ContextBarTokens.action(ink))) { Text(label) }
                }
                if (mainLabel != null) {
                    Button(onClick = onMain, colors = ButtonDefaults.buttonColors(containerColor = ContextBarTokens.mainFill(ink), contentColor = ContextBarTokens.mainText(ink))) { Text(mainLabel) }
                }
            }
        }
    }
}

/** What a badge says. */
enum class InkBadgeKind { Count, Neutral, New, Warning }

/**
 * Badge (group 3, `design/elements/badge.json`): a small label that adds one fact to a tile, row or tab: a count or
 * words (Pinned, Sample, New, Leaves this device). Always words or a number. Android ladder step: native, a Material 3
 * Badge for a count; the word badges are a Surface in the same shape. Its row reads it as part of its description.
 */
@Composable
fun InkBadge(text: String, modifier: Modifier = Modifier, kind: InkBadgeKind = InkBadgeKind.Neutral) {
    val ink = LocalInkColors.current
    val (fill, label) = when (kind) {
        InkBadgeKind.Count -> BadgeTokens.countFill(ink) to BadgeTokens.countText(ink)
        InkBadgeKind.Neutral -> BadgeTokens.neutralFill(ink) to BadgeTokens.neutralText(ink)
        InkBadgeKind.New -> BadgeTokens.newFill(ink) to BadgeTokens.newText(ink)
        InkBadgeKind.Warning -> BadgeTokens.warningFill(ink) to BadgeTokens.warningText(ink)
    }
    if (kind == InkBadgeKind.Count) {
        androidx.compose.material3.Badge(containerColor = fill, contentColor = label, modifier = modifier) { Text(text) }
    } else {
        Surface(shape = RoundedCornerShape(50), color = fill, modifier = modifier) {
            Text(text, style = MaterialTheme.typography.labelSmall, color = label, modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp))
        }
    }
}

/**
 * Reminder card (group 3, `design/elements/reminder-card.json`): while the app is open a reminder comes as a card from
 * the top: when it rang ([whenText]), the [task], where it lives ([source]), Later ([laterLabel]) and Done
 * ([doneLabel]). A tap on the card opens the task. Android ladder step: none, so our own ElevatedCard; an assertive
 * live region.
 */
@Composable
fun InkReminderCard(
    whenText: String,
    task: String,
    source: String,
    doneLabel: String,
    onDone: () -> Unit,
    laterLabel: String,
    onLater: () -> Unit,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    ElevatedCard(
        onClick = onOpen,
        colors = CardDefaults.elevatedCardColors(containerColor = ReminderCardTokens.container(ink)),
        modifier = modifier.fillMaxWidth().border(1.dp, ReminderCardTokens.edge(ink), RoundedCornerShape(16.dp)).semantics { liveRegion = LiveRegionMode.Assertive },
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(whenText, style = MaterialTheme.typography.labelMedium, color = ReminderCardTokens.`when`(ink))
            Text(task, style = MaterialTheme.typography.titleMedium, color = ReminderCardTokens.task(ink))
            Text(source, style = MaterialTheme.typography.bodySmall, color = ReminderCardTokens.source(ink))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End), modifier = Modifier.fillMaxWidth().padding(top = 8.dp)) {
                TextButton(onClick = onLater, colors = ButtonDefaults.textButtonColors(containerColor = ReminderCardTokens.laterFill(ink), contentColor = ReminderCardTokens.laterText(ink))) { Text(laterLabel) }
                Button(onClick = onDone, colors = ButtonDefaults.buttonColors(containerColor = ReminderCardTokens.doneFill(ink), contentColor = ReminderCardTokens.doneText(ink))) { Text(doneLabel) }
            }
        }
    }
}

/**
 * Stat tile (group 3, `design/elements/stat-tile.json`): one [number] with its [label] in a small tile, set two or four
 * in a row (streak, reviews, space free). [spoken] is what TalkBack reads ("Streak, 12 days"); [warning] colors the
 * number. Android ladder step: none, so our own Card, read as one.
 */
@Composable
fun InkStatTile(number: String, label: String, spoken: String, modifier: Modifier = Modifier, warning: Boolean = false, inSheet: Boolean = false) {
    val ink = LocalInkColors.current
    Card(
        colors = CardDefaults.cardColors(containerColor = if (inSheet) StatTileTokens.fillInSheet(ink) else StatTileTokens.fill(ink)),
        border = BorderStroke(1.dp, StatTileTokens.edge(ink)),
        modifier = modifier.semantics(mergeDescendants = true) { contentDescription = spoken },
    ) {
        Column(Modifier.padding(12.dp)) {
            Text(number, style = MaterialTheme.typography.headlineSmall, color = if (warning) StatTileTokens.warning(ink) else StatTileTokens.number(ink))
            Text(label, style = MaterialTheme.typography.labelMedium, color = StatTileTokens.label(ink))
        }
    }
}

/** A step's state. */
enum class InkStepState { Todo, Current, Done }

/**
 * Numbered steps (group 3, `design/elements/numbered-steps.json`): two to five short steps in order, each with its
 * number in a circle (a check when done), for something done partly outside Inkstead. [spoken] gives TalkBack's words
 * for each step ("Step 1 of 3, done"). Android ladder step: none, so our own column, a list of its steps.
 */
@Composable
fun InkNumberedSteps(steps: List<String>, states: List<InkStepState>, spoken: (Int) -> String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth().semantics { collectionInfo = CollectionInfo(rowCount = steps.size, columnCount = 1) }, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        steps.forEachIndexed { i, step ->
            val state = states[i]
            Row(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.semantics(mergeDescendants = true) {
                    stateDescription = spoken(i)
                    if (state == InkStepState.Done) liveRegion = LiveRegionMode.Polite
                },
            ) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(28.dp)
                        .let {
                            when (state) {
                                InkStepState.Done -> it.background(NumberedStepsTokens.doneFill(ink), CircleShape)
                                InkStepState.Current -> it.border(2.dp, NumberedStepsTokens.currentEdge(ink), CircleShape)
                                InkStepState.Todo -> it.border(1.dp, NumberedStepsTokens.todoEdge(ink), CircleShape)
                            }
                        },
                ) {
                    if (state == InkStepState.Done) {
                        Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = NumberedStepsTokens.doneCheck(ink), modifier = Modifier.size(16.dp))
                    } else {
                        Text(
                            "${i + 1}",
                            style = MaterialTheme.typography.labelLarge,
                            color = if (state == InkStepState.Current) NumberedStepsTokens.currentNumber(ink) else NumberedStepsTokens.todoNumber(ink),
                        )
                    }
                }
                Text(step, style = MaterialTheme.typography.bodyMedium, color = if (state == InkStepState.Done) NumberedStepsTokens.textDone(ink) else NumberedStepsTokens.text(ink), modifier = Modifier.weight(1f).padding(top = 4.dp))
            }
        }
    }
}

/**
 * Consent sheet (group 3, `design/elements/consent-sheet.json`): asks once, before something starts for the first time
 * or leaves the device: [title], two or three plain [points], an optional tick ([tickLabel]), then Not now
 * ([notNowLabel]) and the action named with a verb ([actionLabel]; [danger] for one that removes). Android ladder step:
 * native, the Material 3 ModalBottomSheet with our content. Back is Not now.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkConsentSheet(
    title: String,
    points: List<String>,
    notNowLabel: String,
    onNotNow: () -> Unit,
    actionLabel: String,
    onAction: () -> Unit,
    modifier: Modifier = Modifier,
    danger: Boolean = false,
    tickLabel: String? = null,
    ticked: Boolean = false,
    onTick: (Boolean) -> Unit = {},
) {
    if (!mayOpenWindow()) return
    val ink = LocalInkColors.current
    ModalBottomSheet(
        onDismissRequest = onNotNow,
        containerColor = ConsentSheetTokens.container(ink),
        dragHandle = { BottomSheetDefaults.DragHandle(color = ConsentSheetTokens.grabber(ink)) },
    ) {
        Column(modifier.padding(horizontal = 24.dp, vertical = 8.dp).semantics { paneTitle = title }, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(title, style = MaterialTheme.typography.titleLarge, color = ConsentSheetTokens.title(ink))
            points.forEach { point ->
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = ConsentSheetTokens.pointIcon(ink), modifier = Modifier.size(20.dp))
                    Text(point, style = MaterialTheme.typography.bodyMedium, color = ConsentSheetTokens.text(ink))
                }
            }
            if (tickLabel != null) InkCheckboxRow(tickLabel, ticked, onTick)
            InkButtonRow(Modifier.fillMaxWidth().padding(bottom = 16.dp)) {
                InkButton(notNowLabel, onNotNow, style = InkButtonStyle.Quiet)
                InkButton(actionLabel, onAction, style = if (danger) InkButtonStyle.Danger else InkButtonStyle.Primary)
            }
        }
    }
}
