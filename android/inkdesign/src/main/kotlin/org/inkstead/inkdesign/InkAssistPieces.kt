// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SuggestionChip
import androidx.compose.material3.SuggestionChipDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin

// Recording and assistant (group 8): Recording bar, Audio player, Transcript, Assistant messages, Recognition result,
// Ask card and Note views panel. Each takes its words ready-made (times as text too), so no number formatting here.

/** A named action, for buttons and for a row's TalkBack custom actions. */
class InkAssistAction(val label: String, val enabled: Boolean = true, val onClick: () -> Unit)

/** A numbered source in an answer or a view: "1"; [spoken] is "Source 1, Lab 4, page 2". */
class InkSource(val number: String, val spoken: String, val onOpen: () -> Unit)

/** A marked moment on a timeline: its number and where it is (0 to 1). */
class InkMoment(val number: String, val at: Float, val spoken: String)

/** Waveform bars, the same every time for the same [seed]; [played] of them (0 to 1) in the played color. */
private fun DrawScope.waveform(seed: Int, played: Float, playedColor: Color, waveColor: Color, bars: Int = 48) {
    val gap = 2.dp.toPx()
    val w = (size.width - gap * (bars - 1)) / bars
    for (i in 0 until bars) {
        val h = size.height * (0.25f + 0.75f * abs(sin((i + seed) * 1.7f) * sin((i + seed) * 0.37f + 1f)))
        val x = i * (w + gap)
        drawRoundRect(if ((i + 0.5f) / bars <= played) playedColor else waveColor, Offset(x, (size.height - h) / 2), Size(w, h), CornerRadius(w / 2))
    }
}

/**
 * A waveform (HarmonyOS `InkWaveform`): bars with [share] (0 to 1) of them in the [played] color, the rest in [wave],
 * and a playhead in [head] when given. Decoration: the time beside it and the seek bar carry it.
 */
@Composable
fun InkWaveform(share: Float, played: Color, wave: Color, modifier: Modifier = Modifier, head: Color? = null, seed: Int = 3, bars: Int = 48) {
    Canvas(modifier.clearAndSetSemantics {}) {
        waveform(seed, share, played, wave, bars)
        if (head != null) {
            val x = size.width * share.coerceIn(0f, 1f)
            drawLine(head, Offset(x, 0f), Offset(x, size.height), 2.dp.toPx())
        }
    }
}

/** A timeline with numbered moments: [share] of it recorded or played, flags for [moments]. */
@Composable
private fun InkMomentTrack(share: Float, moments: List<InkMoment>, track: Color, done: Color, mark: Color, markNumber: Color, modifier: Modifier = Modifier) {
    BoxWithConstraints(modifier.fillMaxWidth().height(28.dp)) {
        val width = maxWidth
        Canvas(Modifier.fillMaxWidth().height(28.dp)) {
            val y = size.height - 4.dp.toPx()
            drawRoundRect(track, Offset(0f, y - 2.dp.toPx()), Size(size.width, 4.dp.toPx()), CornerRadius(2.dp.toPx()))
            drawRoundRect(done, Offset(0f, y - 2.dp.toPx()), Size(size.width * share.coerceIn(0f, 1f), 4.dp.toPx()), CornerRadius(2.dp.toPx()))
            moments.forEach { m -> drawLine(mark, Offset(size.width * m.at, 14.dp.toPx()), Offset(size.width * m.at, y), 1.5.dp.toPx()) }
        }
        moments.forEach { m ->
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .offset(x = width * m.at.coerceIn(0f, 1f) - 7.dp)
                    .size(14.dp)
                    .background(mark, RoundedCornerShape(3.dp))
                    .semantics { contentDescription = m.spoken },
            ) { Text(m.number, style = MaterialTheme.typography.labelSmall, color = markNumber, modifier = Modifier.clearAndSetSemantics {}) }
        }
    }
}

// Recording bar (`recording-bar.json`).

/**
 * The capsule in the title bar while recording: a dot and the [time] ("12:48"). Paused, it turns to the warning colors
 * with two bars. [open] thickens the edge while the card is open. TalkBack: "Recording, 12:48. Button." ([spoken]);
 * only Paused is a live region (the time is never read every second).
 */
@Composable
fun InkRecordingCapsule(time: String, spoken: String, onClick: () -> Unit, modifier: Modifier = Modifier, paused: Boolean = false, open: Boolean = false, stateLabel: String? = null) {
    val ink = LocalInkColors.current
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(50),
        color = if (paused) RecordingBarTokens.paused(ink) else RecordingBarTokens.capsule(ink),
        border = BorderStroke(if (open) 2.5.dp else 1.5.dp, if (paused) RecordingBarTokens.pausedEdge(ink) else RecordingBarTokens.capsuleEdge(ink)),
        modifier = modifier.heightIn(min = 48.dp).semantics(mergeDescendants = true) {
            contentDescription = spoken
            if (stateLabel != null) stateDescription = stateLabel
            if (paused) liveRegion = LiveRegionMode.Polite
        },
    ) {
        Row(Modifier.padding(horizontal = 14.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            if (paused) {
                Icon(painterResource(InkIcon.Pause.res), contentDescription = null, tint = RecordingBarTokens.pausedIcon(ink), modifier = Modifier.size(14.dp))
            } else {
                Box(Modifier.size(10.dp).background(RecordingBarTokens.dot(ink), CircleShape))
            }
            Text(time, style = MaterialTheme.typography.labelLarge, color = RecordingBarTokens.time(ink), modifier = Modifier.clearAndSetSemantics {})
        }
    }
}

/**
 * The recording card that grows from the capsule: [title] (the time), the timeline so far with its moments, Mark
 * moment, Pause or Resume and Stop, and the live transcript ([live], [tentative] for words still being heard).
 */
@Composable
fun InkRecordingCard(
    title: String,
    recorded: Float,
    moments: List<InkMoment>,
    mark: InkAssistAction,
    pause: InkAssistAction,
    stop: InkAssistAction,
    modifier: Modifier = Modifier,
    label: String? = null,
    live: String? = null,
    tentative: String? = null,
) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(20.dp), color = RecordingBarTokens.card(ink), border = BorderStroke(1.dp, RecordingBarTokens.cardEdge(ink)), shadowElevation = 6.dp, modifier = modifier.widthIn(max = 420.dp).semantics { paneTitle = title }) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(title, style = MaterialTheme.typography.titleLarge, color = RecordingBarTokens.title(ink))
            if (label != null) Text(label, style = MaterialTheme.typography.labelMedium, color = RecordingBarTokens.label(ink))
            InkMomentTrack(recorded, moments, RecordingBarTokens.track(ink), RecordingBarTokens.recorded(ink), RecordingBarTokens.mark(ink), RecordingBarTokens.markNumber(ink))
            if (live != null || tentative != null) {
                Text(
                    buildAnnotatedString {
                        if (live != null) withStyle(SpanStyle(color = RecordingBarTokens.live(ink))) { append(live) }
                        if (tentative != null) withStyle(SpanStyle(color = RecordingBarTokens.tentative(ink))) { append(" "); append(tentative) }
                    },
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                InkRecordingButton(mark.label, mark.onClick, enabled = mark.enabled)
                InkRecordingButton(pause.label, pause.onClick, enabled = pause.enabled)
                InkRecordingButton(stop.label, stop.onClick, stop = true, enabled = stop.enabled, icon = InkIcon.Stop)
            }
        }
    }
}

/** A tonal button of the recording card (Mark moment, Pause, Resume) or, with [stop], Stop in the stop colors. */
@Composable
fun InkRecordingButton(label: String, onClick: () -> Unit, modifier: Modifier = Modifier, stop: Boolean = false, enabled: Boolean = true, icon: InkIcon? = null) {
    val ink = LocalInkColors.current
    val colors = if (stop) {
        ButtonDefaults.buttonColors(containerColor = RecordingBarTokens.stop(ink), contentColor = RecordingBarTokens.stopIcon(ink), disabledContainerColor = RecordingBarTokens.button(ink), disabledContentColor = RecordingBarTokens.disabled(ink))
    } else {
        ButtonDefaults.filledTonalButtonColors(containerColor = RecordingBarTokens.button(ink), contentColor = RecordingBarTokens.buttonLabel(ink), disabledContainerColor = RecordingBarTokens.button(ink), disabledContentColor = RecordingBarTokens.disabled(ink))
    }
    FilledTonalButton(onClick = onClick, enabled = enabled, colors = colors, modifier = modifier.heightIn(min = 48.dp)) {
        if (icon != null) Icon(painterResource(icon.res), contentDescription = null, modifier = Modifier.size(18.dp))
        Text(label, modifier = Modifier.padding(start = if (icon != null) 6.dp else 0.dp))
    }
}

// Audio player (`audio-player.json`).

/**
 * The player: Play or Pause, 15 s back and forward, the waveform with the played part and the moments, the [time]
 * ("14:02 / 48:00"), the speed and More. The waveform is a seek bar: [positionSpoken] ("Position, 14:02 of 48:00")
 * and [onSeek] (0 to 1). [fetching] (0 to 1) shows a progress bar and turns the controls off.
 */
@Composable
fun InkAudioPlayer(
    title: String,
    time: String,
    position: Float,
    positionSpoken: String,
    onSeek: (Float) -> Unit,
    playing: Boolean,
    playLabel: String,
    pauseLabel: String,
    onPlayPause: () -> Unit,
    back: InkAssistAction,
    forward: InkAssistAction,
    speed: InkAssistAction,
    modifier: Modifier = Modifier,
    moments: List<InkMoment> = emptyList(),
    more: InkAssistAction? = null,
    fetching: Float? = null,
    fetchingSpoken: String? = null,
    seed: Int = 3,
) {
    val ink = LocalInkColors.current
    val on = fetching == null
    Surface(shape = RoundedCornerShape(20.dp), color = AudioPlayerTokens.bar(ink), border = BorderStroke(1.dp, AudioPlayerTokens.edge(ink)), shadowElevation = 6.dp, modifier = modifier.fillMaxWidth()) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = MaterialTheme.typography.titleSmall, color = AudioPlayerTokens.title(ink), modifier = Modifier.weight(1f))
                if (more != null) InkIconButton(InkIcon.More, more.label, more.onClick, enabled = more.enabled)
            }
            if (fetching != null) {
                LinearProgressIndicator(progress = { fetching }, color = AudioPlayerTokens.progress(ink), trackColor = AudioPlayerTokens.progressTrack(ink), modifier = Modifier.fillMaxWidth().semantics { if (fetchingSpoken != null) contentDescription = fetchingSpoken })
            }
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(40.dp)
                    .semantics {
                        contentDescription = positionSpoken
                        progressBarRangeInfo = ProgressBarRangeInfo(position, 0f..1f)
                        if (on) setProgress { onSeek(it.coerceIn(0f, 1f)); true } else disabled()
                    },
            ) {
                InkWaveform(position, AudioPlayerTokens.played(ink), if (on) AudioPlayerTokens.wave(ink) else AudioPlayerTokens.disabled(ink), Modifier.fillMaxWidth().height(40.dp), head = AudioPlayerTokens.head(ink), seed = seed)
                Canvas(Modifier.fillMaxWidth().height(40.dp)) {
                    moments.forEach { m -> drawCircle(AudioPlayerTokens.mark(ink), 4.dp.toPx(), Offset(size.width * m.at, 4.dp.toPx())) }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                InkPlayerButton(InkIcon.SkipBack, back.label, back.onClick, on && back.enabled)
                InkPlayButton(playing, playLabel, pauseLabel, onPlayPause, enabled = on, modifier = Modifier.size(56.dp))
                InkPlayerButton(InkIcon.SkipForward, forward.label, forward.onClick, on && forward.enabled)
                Text(time, style = MaterialTheme.typography.labelLarge, color = AudioPlayerTokens.time(ink), modifier = Modifier.weight(1f).padding(horizontal = 8.dp))
                Surface(
                    onClick = speed.onClick,
                    enabled = on && speed.enabled,
                    shape = RoundedCornerShape(50),
                    color = Color.Transparent,
                    border = BorderStroke(1.dp, AudioPlayerTokens.speedEdge(ink)),
                    modifier = Modifier.heightIn(min = 48.dp),
                ) {
                    Box(contentAlignment = Alignment.Center, modifier = Modifier.padding(horizontal = 12.dp).heightIn(min = 48.dp)) {
                        Text(speed.label, style = MaterialTheme.typography.labelLarge, color = AudioPlayerTokens.time(ink))
                    }
                }
            }
        }
    }
}

/**
 * The Audio player's play button on its own (HarmonyOS `InkPlayButton`), for players a screen lays out itself (the
 * note's player capsule): the accent circle with Play or Pause, at least 48 dp, read as the action it does now.
 */
@Composable
fun InkPlayButton(playing: Boolean, playLabel: String, pauseLabel: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val ink = LocalInkColors.current
    FilledIconButton(
        onClick = onClick,
        enabled = enabled,
        colors = IconButtonDefaults.filledIconButtonColors(
            containerColor = AudioPlayerTokens.play(ink),
            contentColor = AudioPlayerTokens.playIcon(ink),
            disabledContainerColor = AudioPlayerTokens.progressTrack(ink),
            disabledContentColor = AudioPlayerTokens.disabled(ink),
        ),
        modifier = modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp).semantics { contentDescription = if (playing) pauseLabel else playLabel },
    ) {
        Icon(painterResource(if (playing) InkIcon.Pause.res else InkIcon.Play.res), contentDescription = null, modifier = Modifier.size(24.dp))
    }
}

/** A 48 dp player button with its design icon and a [label] for TalkBack. */
@Composable
private fun InkPlayerButton(icon: InkIcon, label: String, onClick: () -> Unit, enabled: Boolean) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier.size(48.dp).clickable(enabled = enabled, role = Role.Button, onClick = onClick).semantics { contentDescription = label },
    ) { Icon(painterResource(icon.res), contentDescription = null, tint = if (enabled) AudioPlayerTokens.icon(ink) else AudioPlayerTokens.disabled(ink), modifier = Modifier.size(24.dp)) }
}

/** Listen as a conversation: one line of the read-aloud, the one being read [current]. */
@Composable
fun InkListenLine(speaker: String, text: String, current: Boolean, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = modifier.fillMaxWidth().background(if (current) AudioPlayerTokens.line(ink) else Color.Transparent, RoundedCornerShape(10.dp)).padding(8.dp).semantics(mergeDescendants = true) { selected = current },
    ) {
        Text(speaker, style = MaterialTheme.typography.labelLarge, color = if (current) AudioPlayerTokens.lineMark(ink) else AudioPlayerTokens.otherLine(ink))
        Text(text, style = MaterialTheme.typography.bodyMedium, color = if (current) AudioPlayerTokens.lineText(ink) else AudioPlayerTokens.otherLine(ink))
    }
}

// Transcript (`transcript.json`).

/** A search match in a passage: where it starts and ends in the text. */
class InkTextRange(val start: Int, val end: Int)

/**
 * A passage of a transcript: [speaker], [time] ("4:10") and [text]. [playing] selects it, with [word] on the accent;
 * [matches] are search matches, [currentMatch] ringed. A tap plays from here; [actions] are its long-press menu and
 * TalkBack custom actions. TalkBack: "Sam, 4:10, The period does not depend on the mass, playing" ([spoken]).
 */
@Composable
fun InkTranscriptPassage(
    speaker: String,
    time: String,
    text: String,
    spoken: String,
    onPlay: () -> Unit,
    modifier: Modifier = Modifier,
    playing: Boolean = false,
    word: InkTextRange? = null,
    matches: List<InkTextRange> = emptyList(),
    currentMatch: Int = -1,
    mark: String? = null,
    actions: List<InkAssistAction> = emptyList(),
) {
    val ink = LocalInkColors.current
    var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
    val styled = buildAnnotatedString {
        append(text)
        matches.forEach { addStyle(SpanStyle(background = TranscriptTokens.match(ink)), it.start, it.end) }
        if (playing && word != null) addStyle(SpanStyle(background = TranscriptTokens.word(ink), color = TranscriptTokens.wordText(ink)), word.start, word.end)
    }
    val textColor = if (playing) TranscriptTokens.currentText(ink) else TranscriptTokens.text(ink)
    Column(
        verticalArrangement = Arrangement.spacedBy(4.dp),
        modifier = modifier
            .fillMaxWidth()
            .background(if (playing) TranscriptTokens.current(ink) else Color.Transparent, RoundedCornerShape(12.dp))
            .border(if (playing) 1.5.dp else 0.dp, if (playing) TranscriptTokens.currentEdge(ink) else Color.Transparent, RoundedCornerShape(12.dp))
            .clickable(onClick = onPlay)
            .padding(12.dp)
            .semantics(mergeDescendants = true) {
                contentDescription = spoken
                selected = playing
                if (actions.isNotEmpty()) customActions = actions.filter { it.enabled }.map { a -> CustomAccessibilityAction(a.label) { a.onClick(); true } }
            },
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.clearAndSetSemantics {}) {
            if (mark != null) {
                Box(Modifier.size(18.dp).background(TranscriptTokens.mark(ink), RoundedCornerShape(4.dp)), contentAlignment = Alignment.Center) {
                    Text(mark, style = MaterialTheme.typography.labelSmall, color = TranscriptTokens.markNumber(ink))
                }
            }
            Text(speaker, style = MaterialTheme.typography.labelLarge, color = if (playing) TranscriptTokens.currentText(ink) else TranscriptTokens.speaker(ink))
            Text(time, style = MaterialTheme.typography.labelMedium, color = if (playing) TranscriptTokens.currentText(ink) else TranscriptTokens.time(ink))
        }
        Text(
            styled,
            style = MaterialTheme.typography.bodyLarge,
            color = textColor,
            onTextLayout = { layout = it },
            modifier = Modifier.clearAndSetSemantics {}.drawBehind {
                val l = layout ?: return@drawBehind
                matches.forEachIndexed { i, m ->
                    if (m.end > m.start && m.end <= text.length) {
                        val a = l.getBoundingBox(m.start)
                        val b = l.getBoundingBox(m.end - 1)
                        drawLine(TranscriptTokens.matchLine(ink), Offset(a.left, a.bottom), Offset(b.right, b.bottom), 2.dp.toPx())
                        if (i == currentMatch) drawRect(TranscriptTokens.matchRing(ink), Offset(a.left - 2.dp.toPx(), a.top - 1.dp.toPx()), Size(b.right - a.left + 4.dp.toPx(), b.bottom - a.top + 2.dp.toPx()), style = Stroke(2.dp.toPx()))
                    }
                }
            },
        )
    }
}

/** The card while a transcript is made (HarmonyOS `InkTranscribingCard`): [text] ("Making the transcript"), [detail] and its [progress]. */
@Composable
fun InkTranscribingCard(text: String, detail: String, progress: Float, modifier: Modifier = Modifier, cancel: InkAssistAction? = null) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(16.dp), color = TranscriptTokens.card(ink), modifier = modifier.fillMaxWidth()) {
        Column(Modifier.padding(14.dp).semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(text, style = MaterialTheme.typography.titleSmall, color = TranscriptTokens.cardText(ink))
            Text(detail, style = MaterialTheme.typography.bodySmall, color = TranscriptTokens.cardDetail(ink))
            LinearProgressIndicator(progress = { progress }, color = TranscriptTokens.progress(ink), trackColor = TranscriptTokens.field(ink), modifier = Modifier.fillMaxWidth())
            if (cancel != null) TextButton(onClick = cancel.onClick, colors = ButtonDefaults.textButtonColors(contentColor = TranscriptTokens.cardAction(ink))) { Text(cancel.label) }
        }
    }
}

// Assistant messages (`assistant-messages.json`).

/**
 * A message (HarmonyOS `InkMessageBubble`). [mine]: your question or typed note on the accent tint at the trailing
 * side. Otherwise an answer or voice note: a raised bubble with an edge at the leading side, with its numbered
 * [sources] that open the page or play the moment, [meta] ("Answered on this device"), a [badge] when it left the
 * device, [actions] (Copy, Insert, Save as note) as buttons and TalkBack custom actions, and [extra] (a voice note's
 * player). [spoken] is what TalkBack reads ("You: …", "Answer: …"); [newest] makes an answer a polite live region.
 */
@Composable
fun InkMessageBubble(
    text: String,
    spoken: String,
    modifier: Modifier = Modifier,
    mine: Boolean = false,
    sources: List<InkSource> = emptyList(),
    meta: String? = null,
    badge: String? = null,
    actions: List<InkAssistAction> = emptyList(),
    newest: Boolean = false,
    extra: (@Composable ColumnScope.() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    if (mine) {
        Column(horizontalAlignment = Alignment.End, modifier = modifier.fillMaxWidth()) {
            Surface(shape = RoundedCornerShape(18.dp, 18.dp, 4.dp, 18.dp), color = AssistantMessagesTokens.mine(ink), modifier = Modifier.widthIn(max = 520.dp).semantics(mergeDescendants = true) { contentDescription = spoken }) {
                Text(text, style = MaterialTheme.typography.bodyLarge, color = AssistantMessagesTokens.mineText(ink), modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp))
            }
            if (meta != null) Text(meta, style = MaterialTheme.typography.labelSmall, color = AssistantMessagesTokens.meta(ink), modifier = Modifier.padding(top = 2.dp))
        }
        return
    }
    Surface(
        shape = RoundedCornerShape(18.dp, 18.dp, 18.dp, 4.dp),
        color = AssistantMessagesTokens.answer(ink),
        border = BorderStroke(1.dp, AssistantMessagesTokens.answerEdge(ink)),
        modifier = modifier.widthIn(max = 560.dp),
    ) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Column(
                Modifier.semantics(mergeDescendants = true) {
                    contentDescription = spoken
                    if (newest) liveRegion = LiveRegionMode.Polite
                    if (actions.isNotEmpty()) customActions = actions.filter { it.enabled }.map { a -> CustomAccessibilityAction(a.label) { a.onClick(); true } }
                },
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (badge != null) {
                    Row(Modifier.background(AssistantMessagesTokens.badgeFill(ink), RoundedCornerShape(8.dp)).padding(horizontal = 8.dp, vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(painterResource(InkIcon.Alert.res), contentDescription = null, tint = AssistantMessagesTokens.badge(ink), modifier = Modifier.size(14.dp))
                        Text(badge, style = MaterialTheme.typography.labelSmall, color = AssistantMessagesTokens.badge(ink))
                    }
                }
                Text(text, style = MaterialTheme.typography.bodyLarge, color = AssistantMessagesTokens.text(ink))
                extra?.invoke(this)
                if (meta != null) Text(meta, style = MaterialTheme.typography.labelSmall, color = AssistantMessagesTokens.meta(ink))
            }
            if (sources.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) { sources.forEach { InkSourceNumber(it) } }
            }
            if (actions.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    actions.forEach { a -> InkTextActionButton(a.label, a.onClick, AssistantMessagesTokens.action(ink), AssistantMessagesTokens.disabled(ink), enabled = a.enabled) }
                }
            }
        }
    }
}

/** An accent text action under a card or message (HarmonyOS `InkTextActionButton`): Copy, Insert, Continue in Ask, Update. */
@Composable
fun InkTextActionButton(label: String, onClick: () -> Unit, color: Color, disabledColor: Color, modifier: Modifier = Modifier, enabled: Boolean = true) {
    TextButton(onClick = onClick, enabled = enabled, colors = ButtonDefaults.textButtonColors(contentColor = color, disabledContentColor = disabledColor), modifier = modifier.heightIn(min = 48.dp)) { Text(label) }
}

/** A filled action (HarmonyOS `InkPrimaryAction`): Insert into note, Put on page, Copy to notes; off on its disabled fill. */
@Composable
fun InkPrimaryAction(label: String, onClick: () -> Unit, fill: Color, labelColor: Color, disabledFill: Color, disabledLabel: Color, modifier: Modifier = Modifier, enabled: Boolean = true) {
    Button(onClick = onClick, enabled = enabled, colors = ButtonDefaults.buttonColors(containerColor = fill, contentColor = labelColor, disabledContainerColor = disabledFill, disabledContentColor = disabledLabel), modifier = modifier.heightIn(min = 48.dp)) { Text(label) }
}

/** A numbered source in an answer or, with [views], in a note view (HarmonyOS `InkSourceNumber`): a link at touch size. */
@Composable
fun InkSourceNumber(source: InkSource, modifier: Modifier = Modifier, views: Boolean = false) {
    val ink = LocalInkColors.current
    if (views) InkSourceChip(source, NoteViewsPanelTokens.source(ink), NoteViewsPanelTokens.sourceFill(ink), modifier)
    else InkSourceChip(source, AssistantMessagesTokens.source(ink), AssistantMessagesTokens.sourceFill(ink), modifier)
}

/** A numbered source: the number in [color] on a [fill] tint, a link, at touch size. */
@Composable
private fun InkSourceChip(source: InkSource, color: Color, fill: Color, modifier: Modifier = Modifier) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier.size(48.dp).clickable(onClick = source.onOpen).semantics { contentDescription = source.spoken; role = Role.Button },
    ) {
        Box(Modifier.size(24.dp).background(fill, RoundedCornerShape(6.dp)), contentAlignment = Alignment.Center) {
            Text(source.number, style = MaterialTheme.typography.labelMedium, color = color, modifier = Modifier.clearAndSetSemantics {})
        }
    }
}

/** A voice note in Voice notes: Play, the waveform ([played] 0 to 1), its [length] and the transcript below. */
@Composable
fun InkVoiceNote(length: String, transcript: String, spoken: String, playLabel: String, onPlay: () -> Unit, modifier: Modifier = Modifier, played: Float = 0f, meta: String? = null, actions: List<InkAssistAction> = emptyList()) {
    val ink = LocalInkColors.current
    InkMessageBubble(transcript, spoken, modifier, meta = meta, actions = actions) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            FilledIconButton(onClick = onPlay, colors = IconButtonDefaults.filledIconButtonColors(containerColor = AssistantMessagesTokens.play(ink), contentColor = AssistantMessagesTokens.playIcon(ink)), modifier = Modifier.size(48.dp).semantics { contentDescription = playLabel }) {
                Icon(painterResource(InkIcon.Play.res), contentDescription = null, tint = AssistantMessagesTokens.playIcon(ink), modifier = Modifier.size(20.dp))
            }
            InkWaveform(played, AssistantMessagesTokens.played(ink), AssistantMessagesTokens.wave(ink), Modifier.weight(1f).height(28.dp), seed = 7, bars = 32)
            Text(length, style = MaterialTheme.typography.labelMedium, color = AssistantMessagesTokens.meta(ink))
        }
    }
}

// Recognition result (`recognition-result.json`).

/**
 * The text recognized from handwriting: [text] with the [unsure] word underlined in a wave, its [alternatives] as
 * filter chips ([picked] one chosen), a [hint], and the actions: [insert] filled, the rest ([actions]) quiet. With no
 * text found, pass [text] empty and the hint says how to fix it; [insert] and the actions come in turned off.
 */
@Composable
fun InkRecognitionCard(
    title: String,
    text: String,
    spoken: String,
    insert: InkAssistAction,
    modifier: Modifier = Modifier,
    unsure: InkTextRange? = null,
    alternatives: List<String> = emptyList(),
    picked: Int = -1,
    onPick: (Int) -> Unit = {},
    hint: String? = null,
    actions: List<InkAssistAction> = emptyList(),
) {
    val ink = LocalInkColors.current
    var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
    Surface(shape = RoundedCornerShape(20.dp), color = RecognitionResultTokens.card(ink), border = BorderStroke(1.dp, RecognitionResultTokens.edge(ink)), shadowElevation = 6.dp, modifier = modifier.widthIn(max = 480.dp).semantics { paneTitle = title }) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(title, style = MaterialTheme.typography.titleSmall, color = RecognitionResultTokens.title(ink))
            if (text.isNotEmpty()) {
                Text(
                    text,
                    style = MaterialTheme.typography.bodyLarge,
                    color = RecognitionResultTokens.text(ink),
                    onTextLayout = { layout = it },
                    modifier = Modifier.semantics { contentDescription = spoken }.drawBehind {
                        val l = layout ?: return@drawBehind
                        val u = unsure ?: return@drawBehind
                        if (u.end <= u.start || u.end > text.length) return@drawBehind
                        val a = l.getBoundingBox(u.start)
                        val b = l.getBoundingBox(u.end - 1)
                        val amp = 1.5.dp.toPx()
                        val step = 4.dp.toPx()
                        val y = a.bottom - amp
                        val wave = Path().apply {
                            moveTo(a.left, y)
                            var x = a.left
                            while (x < b.right) { x += 1f; lineTo(x, y + amp * sin((x - a.left) / step * PI).toFloat()) }
                        }
                        drawPath(wave, RecognitionResultTokens.unsure(ink), style = Stroke(2.dp.toPx()))
                    },
                )
            }
            if (hint != null) Text(hint, style = MaterialTheme.typography.bodySmall, color = RecognitionResultTokens.hint(ink))
            if (alternatives.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    alternatives.forEachIndexed { i, alt ->
                        val on = i == picked
                        FilterChip(
                            selected = on,
                            onClick = { onPick(i) },
                            label = { Text(alt) },
                            leadingIcon = if (on) { { Icon(painterResource(InkIcon.Check.res), contentDescription = null, modifier = Modifier.size(16.dp)) } } else null,
                            colors = FilterChipDefaults.filterChipColors(
                                labelColor = RecognitionResultTokens.altLabel(ink),
                                selectedContainerColor = RecognitionResultTokens.picked(ink),
                                selectedLabelColor = RecognitionResultTokens.pickedLabel(ink),
                                selectedLeadingIconColor = RecognitionResultTokens.pickedEdge(ink),
                            ),
                            border = if (on && !needsSelectedEdge(ink, org.inkstead.app.design.LocalEink.current, LocalLumenSelection.current)) null else FilterChipDefaults.filterChipBorder(enabled = true, selected = on, borderColor = RecognitionResultTokens.altEdge(ink), selectedBorderColor = RecognitionResultTokens.pickedEdge(ink), selectedBorderWidth = 1.5.dp),
                            modifier = Modifier.heightIn(min = 48.dp),
                        )
                    }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                Button(
                    onClick = insert.onClick,
                    enabled = insert.enabled,
                    colors = ButtonDefaults.buttonColors(containerColor = RecognitionResultTokens.insert(ink), contentColor = RecognitionResultTokens.insertLabel(ink), disabledContainerColor = RecognitionResultTokens.disabledFill(ink), disabledContentColor = RecognitionResultTokens.disabled(ink)),
                    modifier = Modifier.heightIn(min = 48.dp),
                ) { Text(insert.label) }
                actions.forEach { a ->
                    TextButton(onClick = a.onClick, enabled = a.enabled, colors = ButtonDefaults.textButtonColors(contentColor = RecognitionResultTokens.action(ink), disabledContentColor = RecognitionResultTokens.disabled(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(a.label) }
                }
            }
        }
    }
}

// Ask card (`ask-card.json`).

/**
 * Ask about what is selected: [title] ("Ask about this"), three [suggestions], the question field and Send, and the
 * [reads] line ("Reads the recognized text and maths · On this device"). With an [answer] it shows the question asked
 * as the title, the words as they stream in ([streaming] adds the caret), its [sources], and Put on page ([primary]) and
 * Continue in Ask ([secondary]). The finished answer is a polite live region; while streaming it is not read word by word.
 */
@Composable
fun InkAskCard(
    title: String,
    reads: String,
    question: String,
    onQuestion: (String) -> Unit,
    fieldLabel: String,
    send: InkAssistAction,
    modifier: Modifier = Modifier,
    suggestions: List<InkAssistAction> = emptyList(),
    answer: String? = null,
    streaming: Boolean = false,
    sources: List<InkSource> = emptyList(),
    primary: InkAssistAction? = null,
    secondary: InkAssistAction? = null,
    /** Close in the header (both states, `f14_ask_about_the_selection`). */
    close: InkAssistAction? = null,
    /** While [streaming]: Stop ends the answer and nothing is kept (ask-card.json). */
    stop: InkAssistAction? = null,
) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(20.dp), color = AskCardTokens.card(ink), border = BorderStroke(1.dp, AskCardTokens.edge(ink)), shadowElevation = 6.dp, modifier = modifier.widthIn(max = 420.dp).semantics { paneTitle = title }) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = MaterialTheme.typography.titleSmall, color = AskCardTokens.title(ink), modifier = Modifier.weight(1f).semantics { heading() })
                if (close != null) InkIconButton(painterResource(InkIcon.Close.res), close.label, close.onClick, tint = AskCardTokens.action(ink))
            }
            if (answer != null) {
                Text(
                    buildAnnotatedString {
                        append(answer)
                        if (streaming) withStyle(SpanStyle(color = AskCardTokens.caret(ink))) { append(" ▍") }
                    },
                    style = MaterialTheme.typography.bodyLarge,
                    color = AskCardTokens.answer(ink),
                    modifier = Modifier.semantics { if (!streaming) liveRegion = LiveRegionMode.Polite },
                )
                if (sources.isNotEmpty()) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) { sources.forEach { InkSourceChip(it, AskCardTokens.source(ink), AskCardTokens.highlight(ink)) } }
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    if (streaming && stop != null) {
                        TextButton(onClick = stop.onClick, colors = ButtonDefaults.textButtonColors(contentColor = AskCardTokens.action(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(stop.label) }
                    } else if (primary != null) {
                        Button(onClick = primary.onClick, enabled = primary.enabled && !streaming, colors = ButtonDefaults.buttonColors(containerColor = AskCardTokens.primary(ink), contentColor = AskCardTokens.primaryLabel(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(primary.label) }
                    }
                    if (secondary != null) {
                        TextButton(onClick = secondary.onClick, enabled = secondary.enabled, colors = ButtonDefaults.textButtonColors(contentColor = AskCardTokens.action(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(secondary.label) }
                    }
                }
            } else {
                // One row that wraps, then stacks at large text (ask-card.json).
                androidx.compose.foundation.layout.FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    suggestions.forEach { s ->
                        SuggestionChip(
                            onClick = s.onClick,
                            label = { Text(s.label) },
                            colors = SuggestionChipDefaults.suggestionChipColors(labelColor = AskCardTokens.chipLabel(ink)),
                            border = SuggestionChipDefaults.suggestionChipBorder(enabled = true, borderColor = AskCardTokens.chipEdge(ink)),
                            modifier = Modifier.heightIn(min = 48.dp),
                        )
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    TextField(
                        value = question,
                        onValueChange = onQuestion,
                        placeholder = { Text(fieldLabel) },
                        singleLine = true,
                        colors = TextFieldDefaults.colors(
                            focusedContainerColor = AskCardTokens.field(ink),
                            unfocusedContainerColor = AskCardTokens.field(ink),
                            focusedIndicatorColor = AskCardTokens.focus(ink),
                            unfocusedIndicatorColor = AskCardTokens.fieldEdge(ink),
                            focusedTextColor = AskCardTokens.value(ink),
                            unfocusedTextColor = AskCardTokens.value(ink),
                            focusedPlaceholderColor = AskCardTokens.placeholder(ink),
                            unfocusedPlaceholderColor = AskCardTokens.placeholder(ink),
                        ),
                        modifier = Modifier.weight(1f).semantics { contentDescription = fieldLabel },
                    )
                    val on = send.enabled && question.isNotBlank()
                    FilledIconButton(
                        onClick = send.onClick,
                        enabled = on,
                        colors = IconButtonDefaults.filledIconButtonColors(containerColor = AskCardTokens.send(ink), contentColor = AskCardTokens.sendIcon(ink), disabledContainerColor = AskCardTokens.sendDisabled(ink), disabledContentColor = AskCardTokens.sendDisabledIcon(ink)),
                        modifier = Modifier.size(48.dp).semantics { contentDescription = send.label },
                    ) {
                        Icon(painterResource(InkIcon.Send.res), contentDescription = null, tint = if (on) AskCardTokens.sendIcon(ink) else AskCardTokens.sendDisabledIcon(ink), modifier = Modifier.size(20.dp))
                    }
                }
            }
            Text(reads, style = MaterialTheme.typography.labelSmall, color = AskCardTokens.meta(ink))
        }
    }
}

// Note views panel (`note-views-panel.json`).

/**
 * The views of a note beside the page: [title] ("Views") with Close, the view [tabs] as filter chips ([selected] one
 * open), a [stale] notice with Update, the view itself ([content]), the [meta] footer and Copy to notes ([copy]).
 */
@Composable
fun InkNoteViewsPanel(
    title: String,
    tabs: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    meta: String,
    /** Copy to notes, a text button in the footer; null leaves it out (an out-of-date view, or before the core has it). */
    copy: InkAssistAction?,
    close: InkAssistAction,
    modifier: Modifier = Modifier,
    stale: String? = null,
    update: InkAssistAction? = null,
    add: InkAssistAction? = null,
    /** The panel's More (Sources); left out when [more] is empty. */
    moreLabel: String = "",
    more: List<InkMenuItem> = emptyList(),
    content: @Composable ColumnScope.() -> Unit,
) {
    val ink = LocalInkColors.current
    Surface(color = NoteViewsPanelTokens.pane(ink), border = BorderStroke(1.dp, NoteViewsPanelTokens.edge(ink)), modifier = modifier.semantics { paneTitle = title }) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = MaterialTheme.typography.titleMedium, color = NoteViewsPanelTokens.title(ink), modifier = Modifier.weight(1f))
                if (more.isNotEmpty()) {
                    var open by remember { mutableStateOf(false) }
                    Box {
                        InkIconButton(InkIcon.More, moreLabel, { open = true }, modifier = Modifier.testTag("noteViewsMore"))
                        InkListMenu(open, { open = false }, more.map { item ->
                            if (item is InkMenuItem.Action) InkMenuItem.Action(item.label, { open = false; item.onClick() }, item.icon, item.danger, item.enabled) else item
                        })
                    }
                }
                InkIconButton(InkIcon.Close, close.label, close.onClick)
            }
            // The tabs scroll; Add view stays beside them (`m12add`, `f14_note_views_key_points`).
            Row(verticalAlignment = Alignment.CenterVertically) {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.weight(1f)) {
                    itemsIndexed(tabs) { i, t -> InkViewTab(t, i == selected, { onSelect(i) }) }
                }
                if (add != null) InkIconButton(InkIcon.Plus, add.label, add.onClick)
            }
            if (stale != null) InkViewStaleNotice(stale, update)
            Column(
                verticalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()),
                content = content,
            )
            // One footer row: where it was made, then Copy to notes as a text button.
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(meta, style = MaterialTheme.typography.labelSmall, color = NoteViewsPanelTokens.meta(ink), modifier = Modifier.weight(1f))
                if (copy != null) InkTextActionButton(copy.label, copy.onClick, NoteViewsPanelTokens.action(ink), NoteViewsPanelTokens.disabled(ink))
            }
        }
    }
}

/** A view's tab (HarmonyOS `InkViewTab`): its name; the open view has its fill and accent edge, read as selected. */
@Composable
fun InkViewTab(label: String, selected: Boolean, onOpen: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    FilterChip(
        selected = selected,
        onClick = onOpen,
        label = { Text(label) },
        colors = FilterChipDefaults.filterChipColors(labelColor = NoteViewsPanelTokens.tab(ink), selectedContainerColor = NoteViewsPanelTokens.tabSelected(ink), selectedLabelColor = NoteViewsPanelTokens.tabSelectedLabel(ink)),
        border = if (selected && !needsSelectedEdge(ink, org.inkstead.app.design.LocalEink.current, LocalLumenSelection.current)) null else FilterChipDefaults.filterChipBorder(enabled = true, selected = selected, borderColor = NoteViewsPanelTokens.rule(ink), selectedBorderColor = NoteViewsPanelTokens.tabMark(ink), selectedBorderWidth = 1.5.dp),
        // Read as "Key points, tab, selected" (note-views-panel.json), not as a checkbox.
        modifier = modifier.heightIn(min = 48.dp).semantics { role = Role.Tab; this.selected = selected },
    )
}

/** The notice when the notes changed (HarmonyOS `InkViewStaleNotice`): the warning icon and [text], with [update]. A polite live region. */
@Composable
fun InkViewStaleNotice(text: String, update: InkAssistAction?, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = modifier.fillMaxWidth().background(NoteViewsPanelTokens.stale(ink), RoundedCornerShape(10.dp)).padding(horizontal = 10.dp).semantics { liveRegion = LiveRegionMode.Polite },
    ) {
        Icon(painterResource(InkIcon.Alert.res), contentDescription = null, tint = NoteViewsPanelTokens.staleIcon(ink), modifier = Modifier.size(18.dp))
        Text(text, style = MaterialTheme.typography.bodyMedium, color = NoteViewsPanelTokens.staleText(ink), modifier = Modifier.weight(1f))
        if (update != null) InkTextActionButton(update.label, update.onClick, NoteViewsPanelTokens.action(ink), NoteViewsPanelTokens.disabled(ink))
    }
}

/** A key point in a view, with its [source] at the end of the line. */
@Composable
fun InkKeyPoint(text: String, modifier: Modifier = Modifier, source: InkSource? = null) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, modifier = modifier.fillMaxWidth()) {
        Box(Modifier.size(6.dp).background(NoteViewsPanelTokens.text(ink), CircleShape))
        Text(text, style = MaterialTheme.typography.bodyMedium, color = NoteViewsPanelTokens.text(ink), modifier = Modifier.weight(1f).padding(start = 10.dp))
        if (source != null) InkSourceNumber(source, views = true)
    }
}

/** An action item in a view (HarmonyOS `InkViewActionItem`): a checkbox and Make task. */
@Composable
fun InkViewActionItem(text: String, done: Boolean, onDone: (Boolean) -> Unit, modifier: Modifier = Modifier, makeTask: InkAssistAction? = null) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, modifier = modifier.fillMaxWidth()) {
        androidx.compose.material3.Checkbox(
            checked = done,
            onCheckedChange = onDone,
            colors = androidx.compose.material3.CheckboxDefaults.colors(checkedColor = NoteViewsPanelTokens.check(ink), uncheckedColor = NoteViewsPanelTokens.checkEdge(ink), checkmarkColor = NoteViewsPanelTokens.checkIcon(ink)),
            modifier = Modifier.semantics { contentDescription = text },
        )
        Text(text, style = MaterialTheme.typography.bodyMedium, color = NoteViewsPanelTokens.text(ink), modifier = Modifier.weight(1f).clearAndSetSemantics {})
        if (makeTask != null) TextButton(onClick = makeTask.onClick, colors = ButtonDefaults.textButtonColors(contentColor = NoteViewsPanelTokens.action(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(makeTask.label) }
    }
}

/** A Cornell row: the [cue] on the left, the [answer] beside it, a rule between rows. */
@Composable
fun InkCornellRow(cue: String, answer: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(modifier.fillMaxWidth().drawBehind { drawLine(NoteViewsPanelTokens.rule(ink), Offset(0f, size.height), Offset(size.width, size.height), 1.dp.toPx()) }.padding(vertical = 6.dp).semantics(mergeDescendants = true) {}) {
        Text(cue, style = MaterialTheme.typography.labelLarge, color = NoteViewsPanelTokens.title(ink), modifier = Modifier.weight(0.35f))
        Text(answer, style = MaterialTheme.typography.bodyMedium, color = NoteViewsPanelTokens.text(ink), modifier = Modifier.weight(0.65f))
    }
}

/** A mind map node: a rounded box with an edge; [chosen] fills it. */
@Composable
fun InkMindNode(text: String, modifier: Modifier = Modifier, chosen: Boolean = false) {
    val ink = LocalInkColors.current
    Text(
        text,
        style = MaterialTheme.typography.labelLarge,
        color = NoteViewsPanelTokens.text(ink),
        modifier = modifier.background(if (chosen) NoteViewsPanelTokens.chosen(ink) else NoteViewsPanelTokens.node(ink), RoundedCornerShape(10.dp)).border(1.dp, NoteViewsPanelTokens.nodeEdge(ink), RoundedCornerShape(10.dp)).padding(horizontal = 12.dp, vertical = 8.dp),
    )
}
