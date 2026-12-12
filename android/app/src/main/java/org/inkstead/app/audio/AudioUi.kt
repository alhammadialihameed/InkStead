// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.text.drawText
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.voice.*
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.setProgress
import java.text.DateFormat
import java.time.Instant
import java.time.ZoneId
import java.util.Date
import org.inkstead.inkdesign.AudioPlayerTokens
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkPlayButton
import org.inkstead.inkdesign.InkSwitch
import org.inkstead.inkdesign.InkToolbarButton
import org.inkstead.inkdesign.InkToolbarToggle

// Flow 5, recording A3: the capsule in the title bar that opens the recording card, and the
// audio capsule under the title bar for playback (design/app-frame.md, "Audio capsule").

private val popoverShape = RoundedCornerShape(18.dp)

@Composable
private fun popoverBorder() = BorderStroke(1.dp, LocalInkColors.current.outline)

/** The microphone button in the title bar; red while this notebook records. */
@Composable
fun MicButton(recordingHere: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    // Danger while this notebook records (recording-bar.json); a toolbar button otherwise.
    InkToolbarButton(painterResource(R.drawable.ic_mic), stringResource(R.string.audio_record), onClick, modifier = Modifier.testTag("record"), danger = recordingHere)
}

/** The red capsule in the title bar while recording: dot, time and level (A3). */
@Composable
fun RecordingCapsule(live: LiveRecording, level: Float, time: (Long) -> String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val elapsed = rememberElapsed(live)
    val label = if (voiceEnabled() && live.paused) stringResource(R.string.audio_paused) else stringResource(R.string.audio_capsule_label)
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(18.dp),
        color = if (live.paused) ink.outlineStrong else ink.danger,
        contentColor = ink.onDanger,
        modifier = Modifier
            .height(36.dp)
            .semantics { contentDescription = label }
            .testTag("recordingCapsule"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.padding(start = 10.dp, end = 12.dp),
        ) {
            if (voiceEnabled()) {
                Icon(painterResource(if (live.paused) R.drawable.ic_pause else R.drawable.ic_mic), null, Modifier.size(16.dp))
            } else PulseDot(color = ink.onDanger, pulse = !live.paused, size = 8.dp)
            Text(voiceTime(time(elapsed)), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            if (!voiceEnabled()) LevelBars(level = if (live.paused) 0f else level, color = ink.onDanger)
        }
    }
}

/** Elapsed recording time, counted on between the core's updates. */
@Composable
fun rememberElapsed(live: LiveRecording): Long {
    var now by remember { mutableStateOf(AudioRecorder.now()) }
    LaunchedEffect(live) {
        while (!live.paused) {
            now = AudioRecorder.now()
            delay(250)
        }
    }
    return live.elapsedAt(if (live.paused) live.sinceMs else now)
}

/**
 * The recording dot. It steps through a few brightness levels a few times a second instead of
 * animating every frame: a running recording is on screen for hours, and a 60 fps animation in
 * the title bar redraws the window all that time. It holds still when animations are off
 * ("Remove animations", e-ink mode), like the iPad's dot with Reduce Motion.
 */
@Composable
private fun PulseDot(color: Color, pulse: Boolean, size: androidx.compose.ui.unit.Dp) {
    @Suppress("NAME_SHADOWING")
    val pulse = pulse && !voiceStill() && org.inkstead.app.display.EinkMotion.scaleFactor > 0f
    var step by remember { mutableStateOf(0) }
    LaunchedEffect(pulse) {
        step = 0
        while (pulse) {
            delay(PULSE_STEP_MS)
            step = (step + 1) % PULSE.size
        }
    }
    val k = if (pulse) PULSE[step] else 1f
    Box(
        Modifier
            .size(size)
            .scale(0.82f + 0.18f * k)
            .clip(CircleShape)
            .alpha(k)
            .background(color),
    )
}

private val PULSE = floatArrayOf(1f, 0.82f, 0.6f, 0.45f, 0.6f, 0.82f)
private const val PULSE_STEP_MS = 230L

/** Eight small bars that follow the microphone level; they move only when the level changes. */
@Composable
private fun LevelBars(level: Float, color: Color) {
    val shape = remember { floatArrayOf(0.55f, 1f, 0.7f, 0.9f, 0.5f, 1f, 0.65f, 0.85f) }
    var turn by remember { mutableStateOf(0) }
    LaunchedEffect(level) { turn++ }
    Canvas(Modifier.width(30.dp).height(16.dp)) {
        val w = 2.dp.toPx()
        val gap = (size.width - 8 * w) / 7
        for (i in 0 until 8) {
            val wave = shape[(i + turn) % shape.size]
            val h = size.height * (0.3f + 0.7f * level.coerceIn(0f, 1f) * wave)
            drawRoundRect(color, Offset(i * (w + gap), size.height - h), Size(w, h), CornerRadius(w))
        }
    }
}

/** The card under the capsule: title, state, time, level, Mark, Pause, Stop and the marks so far. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun RecordingCard(
    live: LiveRecording,
    route: String,
    time: (Long) -> String,
    onMark: () -> Unit,
    onNameMark: () -> Unit,
    onPause: () -> Unit,
    onStop: () -> Unit,
    onClose: () -> Unit,
    stopping: Boolean,
    modifier: Modifier = Modifier,
    /** AUD-25: Ask about what was said so far; null while AI or its "Ask during a recording" switch is off. */
    onAsk: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val elapsed = rememberElapsed(live)
    val history = remember { mutableStateListOf<Float>() }
    LaunchedEffect(live.paused) {
        while (true) {
            history.add(if (live.paused) 0f else AudioRecorder.level.value)
            while (history.size > 40) history.removeAt(0)
            delay(120)
        }
    }
    Surface(
        shape = popoverShape,
        color = ink.surfaceRaised,
        border = popoverBorder(),
        shadowElevation = if (voiceEnabled()) voiceShadow() else 12.dp,
        modifier = modifier.width(380.dp).testTag("recordingCard"),
    ) {
        Column(Modifier.padding(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(start = 4.dp, end = 4.dp, top = 4.dp, bottom = 12.dp)) {
                PulseDot(ink.danger, pulse = !live.paused, size = 10.dp)
                Column(Modifier.weight(1f)) {
                    Text(live.title, style = MaterialTheme.typography.titleSmall, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(
                        when {
                            live.interrupted -> stringResource(R.string.audio_state_interrupted)
                            live.paused -> stringResource(R.string.audio_state_paused)
                            else -> stringResource(R.string.audio_state_recording, routeLabel(route), qualityLabel(live.bitrate))
                        },
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                    )
                }
                InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.audio_hide), onClose, modifier = Modifier, tint = ink.onSurfaceMuted)
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(ink.surface).padding(12.dp),
            ) {
                Text(voiceTime(time(elapsed)), fontSize = if (voiceEnabled()) 34.sp else 26.sp, fontWeight = if (voiceEnabled()) FontWeight.Light else FontWeight.SemiBold, color = ink.onSurface, modifier = Modifier.widthIn(min = 76.dp))
                val bar = if (voiceEnabled()) ink.accent else if (live.paused) ink.dangerContainer else ink.danger
                Canvas(Modifier.weight(1f).height(34.dp)) {
                    val w = 3.dp.toPx()
                    val step = w + 2.dp.toPx()
                    val n = (size.width / step).toInt()
                    val values = history.takeLast(n)
                    values.forEachIndexed { i, v ->
                        val h = (size.height * (0.15f + 0.85f * v)).coerceAtLeast(w)
                        // The newest level at the end of the line: the right, or the left in right-to-left.
                        val fromEnd = (values.size - i) * step
                        val x = if (layoutDirection == LayoutDirection.Rtl) fromEnd - w else size.width - fromEnd
                        drawRoundRect(bar, Offset(x, (size.height - h) / 2), Size(w, h), CornerRadius(w))
                    }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 12.dp, bottom = 10.dp)) {
                // f5-m12 "Recording: Ask": Ask before Mark moment.
                onAsk?.let { ask ->
                    CardButton(
                        label = stringResource(R.string.askrec_ask),
                        icon = R.drawable.ic_ai,
                        container = ink.surfaceSunken,
                        content = ink.onSurface,
                        onClick = ask,
                        enabled = !stopping,
                        tag = "recAsk",
                        modifier = Modifier.weight(1f),
                    )
                }
                CardButton(
                    label = stringResource(R.string.audio_mark),
                    icon = R.drawable.ic_flag,
                    container = ink.dangerContainer,
                    content = ink.danger,
                    onClick = onMark,
                    onLongClick = onNameMark,
                    enabled = !live.paused && !stopping,
                    tag = "recMark",
                    modifier = Modifier.weight(1f),
                )
                // Pause and Resume carry no icon, as in the prototype; Mark and Stop do.
                CardButton(
                    label = stringResource(if (live.paused) R.string.audio_resume else R.string.audio_pause),
                    icon = null,
                    container = ink.surfaceSunken,
                    content = ink.onSurface,
                    onClick = onPause,
                    enabled = !stopping,
                    tag = "recPause",
                    modifier = Modifier.weight(1f),
                )
                CardButton(
                    label = stringResource(R.string.audio_stop),
                    icon = R.drawable.ic_stop,
                    container = ink.danger,
                    content = ink.onDanger,
                    onClick = onStop,
                    enabled = !stopping,
                    tag = "recStop", paused = live.paused,
                    modifier = Modifier.weight(1f),
                )
            }
            HorizontalDivider(color = ink.outline)
            Text(
                stringResource(R.string.audio_timeline_so_far).uppercase(),
                style = MaterialTheme.typography.labelSmall.copy(letterSpacing = 0.6.sp, fontWeight = FontWeight.SemiBold),
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(start = 4.dp, top = 12.dp, bottom = 4.dp),
            )
            Column(Modifier.heightIn(max = 180.dp).padding(horizontal = 4.dp)) {
                TimelineRow(voiceTime(time(0)), stringResource(R.string.audio_started), ink.onSurface, bold = false)
                live.marks.forEachIndexed { i, m ->
                    TimelineRow(voiceTime(time(m.atMs)), m.label.ifEmpty { stringResource(R.string.audio_mark_default, i + 1) }, ink.danger, bold = true)
                }
                TimelineRow(voiceTime(time(elapsed)), stringResource(if (live.paused) R.string.audio_paused else R.string.audio_now), ink.danger, bold = true)
            }
        }
    }
}

@Composable
private fun TimelineRow(t: String, label: String, color: Color, bold: Boolean) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.heightIn(min = 32.dp)) {
        Text(t, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, modifier = Modifier.width(52.dp))
        Text(label, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = if (bold) FontWeight.SemiBold else FontWeight.Normal), color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@OptIn(ExperimentalFoundationApi::class)
/**
 * The recording on a phone (flow 5, Ali 2026-11-27 R1): a bar above the home bar and the pens with the dot, the time,
 * then Mark moment, Pause and Stop as 48 dp buttons. A long press on Mark names the moment. Tablets keep the card.
 */
@Composable
fun PhoneRecordingBar(
    live: LiveRecording,
    time: (Long) -> String,
    onMark: () -> Unit,
    onNameMark: () -> Unit,
    onPause: () -> Unit,
    onStop: () -> Unit,
    stopping: Boolean,
    modifier: Modifier = Modifier,
    /** AUD-25: Ask about what was said so far; null while AI or its switch is off. */
    onAsk: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val elapsed = rememberElapsed(live)
    val state = when {
        live.interrupted -> stringResource(R.string.audio_state_interrupted)
        live.paused -> stringResource(R.string.audio_paused)
        else -> stringResource(R.string.audio_recording)
    }
    Surface(
        shape = RoundedCornerShape(28.dp),
        color = ink.surfaceRaised,
        border = popoverBorder(),
        shadowElevation = if (voiceEnabled()) voiceShadow() else 8.dp,
        modifier = modifier.testTag("recordingBar"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
            modifier = Modifier.heightIn(min = 56.dp).padding(start = 18.dp, end = 4.dp),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.weight(1f).semantics(mergeDescendants = true) { contentDescription = "$state, ${time(elapsed)}" },
            ) {
                if (voiceEnabled()) {
                    Column {
                        Text(state, style = MaterialTheme.typography.labelMedium, color = ink.onSurface)
                        Text(voiceTime(time(elapsed)), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                    }
                } else {
                    PulseDot(if (live.paused) ink.warning else ink.danger, pulse = !live.paused, size = 10.dp)
                    Text(
                        time(elapsed),
                        style = MaterialTheme.typography.titleMedium.copy(fontFeatureSettings = "tnum", fontWeight = FontWeight.SemiBold),
                        color = ink.onSurface,
                        maxLines = 1,
                    )
                    if (live.paused || live.interrupted) {
                        Text(state, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            onAsk?.let { ask -> BarButton(R.drawable.ic_ai, stringResource(R.string.askrec_ask), ink.onSurface, ask, enabled = !stopping, tag = "recAsk") }
            BarButton(R.drawable.ic_flag, stringResource(R.string.audio_mark_moment), ink.danger, onMark, enabled = !live.paused && !stopping, tag = "recMark", onLongClick = onNameMark, longLabel = stringResource(R.string.audio_name_mark))
            BarButton(
                if (live.paused) R.drawable.ic_play else R.drawable.ic_pause,
                stringResource(if (live.paused) R.string.audio_resume else R.string.audio_pause),
                ink.onSurface,
                onPause,
                enabled = !stopping,
                tag = "recPause",
            )
            BarButton(R.drawable.ic_stop, stringResource(R.string.audio_stop), ink.onDanger, onStop, enabled = !stopping, tag = "recStop", container = ink.danger, paused = live.paused)
        }
    }
}

/** A 48 dp round button of the phone recording bar; off, it keeps its place in the muted color (no opacity). */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun BarButton(
    icon: Int,
    label: String,
    tint: Color,
    onClick: () -> Unit,
    enabled: Boolean,
    tag: String,
    container: Color? = null,
    onLongClick: (() -> Unit)? = null,
    longLabel: String? = null,
    paused: Boolean = false,
) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(48.dp)
            .recordingLight(voiceEnabled() && tag == "recStop", paused)
            .clip(CircleShape)
            .then(if (container != null) Modifier.background(if (enabled) container else ink.surfaceSunken) else Modifier)
            .combinedClickable(enabled = enabled, role = Role.Button, onClickLabel = null, onLongClickLabel = longLabel, onClick = onClick, onLongClick = onLongClick)
            .semantics { contentDescription = label }
            .testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = if (enabled) tint else ink.onSurfaceMuted, modifier = Modifier.size(22.dp))
    }
}

@Composable
private fun CardButton(
    label: String,
    icon: Int?,
    container: Color,
    content: Color,
    onClick: () -> Unit,
    enabled: Boolean,
    tag: String,
    modifier: Modifier = Modifier,
    onLongClick: (() -> Unit)? = null,
    paused: Boolean = false,
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
        modifier = modifier
            .then(if (voiceEnabled()) Modifier.heightIn(min = 48.dp) else Modifier.height(44.dp))
            .recordingLight(voiceEnabled() && tag == "recStop", paused)
            .clip(RoundedCornerShape(if (voiceEnabled()) 24.dp else 12.dp))
            .background(if (enabled) container else ink.surfaceSunken)
            .combinedClickable(enabled = enabled, role = Role.Button, onClick = onClick, onLongClick = onLongClick)
            .testTag(tag),
    ) {
        if (icon != null) {
            Icon(painterResource(icon), contentDescription = null, tint = content, modifier = Modifier.size(17.dp))
            Spacer(Modifier.width(6.dp))
        }
        Text(label, style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = content)
    }
}

@Composable
private fun routeLabel(route: String): String = stringResource(
    when (route) {
        "bluetooth" -> R.string.audio_mic_bluetooth
        "usb" -> R.string.audio_mic_usb
        "wired" -> R.string.audio_mic_wired
        else -> R.string.audio_mic_builtin
    },
)

@Composable
fun qualityLabel(bitrate: Int): String = stringResource(
    when (bitrate) {
        AudioQuality.Speech.bitrate -> R.string.audio_quality_speech
        AudioQuality.High.bitrate -> R.string.audio_quality_high
        else -> R.string.audio_quality_standard
    },
)

/** The audio capsule under the title bar (AUD-05): skip, play, title and time, timeline, speed, options, hide. */
@Composable
fun PlayerCapsule(
    rec: Recording,
    state: AudioPlayer.State?,
    speed: Float,
    skipS: Int,
    time: (Long) -> String,
    optionsOpen: Boolean,
    compact: Boolean,
    onBack: () -> Unit,
    onPlayPause: () -> Unit,
    onForward: () -> Unit,
    onTitle: () -> Unit,
    onSeek: (Float) -> Unit,
    onSpeed: () -> Unit,
    onOptions: () -> Unit,
    onHide: () -> Unit,
    modifier: Modifier = Modifier,
    /** M5: opens the transcript (AUD-11); null hides the button. */
    onTranscript: (() -> Unit)? = null,
    transcriptOpen: Boolean = false,
    /** Find with Ink and audio (flow 5): where the words were said, as yellow marks on the waveform. */
    hits: List<Long> = emptyList(),
) {
    val ink = LocalInkColors.current
    // Phase 5 (Ali 2026-11-27): media timelines run left to right in every language, as time does on players.
    val rtl = false
    val playing = state?.playing == true
    val duration = state?.durationMs?.takeIf { it > 0 } ?: rec.durationMs
    val position = state?.positionMs ?: 0
    if (voiceEnabled()) {
        LumenPlayer(
            rec.title, time(position), time(duration), PlaybackSpeeds.label(speed), playing,
            optionsOpen, transcriptOpen, onTitle, onPlayPause, onSpeed, onOptions, onHide,
            if (compact) onTranscript else null, modifier,
            skip = { back -> SkipButton(back, skipS, if (back) onBack else onForward) },
            timeline = { track -> Timeline(rec, position, duration, rtl, onSeek, track, time, hits) },
        )
        return
    }
    Surface(
        shape = RoundedCornerShape(if (compact) 22.dp else 26.dp),
        color = ink.surfaceRaised,
        border = popoverBorder(),
        shadowElevation = if (voiceEnabled()) voiceShadow() else 8.dp,
        modifier = modifier.widthIn(max = 680.dp).fillMaxWidth().then(if (compact) Modifier else Modifier.heightIn(min = 52.dp)).testTag("audioPlayer"),
    ) {
      // On a phone the timeline gets its own row under the buttons; there is no room beside them.
      Column {
        // 52 high, taller when the text is very large so the time stays under the title.
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.heightIn(min = 52.dp).padding(start = 6.dp, end = 8.dp)) {
            // In right-to-left the back and forward buttons swap places with the timeline (AUD-05).
            SkipButton(back = true, seconds = skipS, onClick = onBack)
            InkPlayButton(playing, stringResource(R.string.voice_play), stringResource(R.string.voice_pause), onPlayPause, modifier = Modifier.testTag("playPause"))
            SkipButton(back = false, seconds = skipS, onClick = onForward)
            Column(
                Modifier
                    .padding(start = 4.dp, end = 6.dp)
                    .then(if (compact) Modifier.weight(1f) else Modifier.widthIn(max = 200.dp))
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(role = Role.Button, onClick = onTitle)
                    .testTag("playerTitle"),
            ) {
                if (!compact) Text(rec.title, style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("${time(position)} / ${time(duration)}", style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            }
            if (!compact) Timeline(rec, position, duration, rtl, onSeek, Modifier.weight(1f), time, hits)
            Surface(onClick = onSpeed, shape = RoundedCornerShape(9.dp), color = ink.surfaceSunken, modifier = Modifier.heightIn(min = 48.dp).widthIn(min = 48.dp).testTag("speed")) {
                Box(contentAlignment = Alignment.Center, modifier = Modifier.padding(horizontal = 8.dp)) {
                    Text(PlaybackSpeeds.label(speed), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface)
                }
            }
            // On a tablet the transcript has its own button in the title bar (flow 5); a phone has
            // no room there, so it stays here.
            if (onTranscript != null && compact) {
                InkToolbarToggle(painterResource(R.drawable.ic_transcript), stringResource(R.string.transcript_title), transcriptOpen, { onTranscript() }, modifier = Modifier.testTag("transcriptButton"))
            }
            InkToolbarToggle(painterResource(R.drawable.ic_sliders), stringResource(R.string.audio_options), optionsOpen, { onOptions() }, modifier = Modifier.testTag("playbackOptions"))
            InkToolbarButton(painterResource(R.drawable.ic_chevron_up), stringResource(R.string.audio_hide_player), onHide, modifier = Modifier.testTag("hidePlayer"))
        }
        if (compact) Timeline(rec, position, duration, rtl, onSeek, Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, bottom = 8.dp), time, hits)
      }
    }
}

@Composable
private fun SkipButton(back: Boolean, seconds: Int, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val label = stringResource(if (back) R.string.audio_back_s else R.string.audio_forward_s, seconds)
    // The design's skip arrow without its drawn 15, with the chosen seconds on it; the full 48 dp target.
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(48.dp)
            .clip(CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label }
            .testTag(if (back) "back15" else "forward15"),
    ) {
        Box(contentAlignment = Alignment.Center) {
            Icon(painterResource(if (back) R.drawable.ic_skip_back_plain else R.drawable.ic_skip_forward_plain), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(24.dp))
            // Part of the icon: it keeps its size at every text size.
            val size = with(androidx.compose.ui.platform.LocalDensity.current) { 7.5.dp.toSp() }
            Text(seconds.toString(), fontSize = size, fontWeight = FontWeight.Bold, color = ink.onSurface, modifier = Modifier.padding(top = 2.dp))
        }
    }
}

/**
 * The position as a waveform (flow 5): bars in the accent up to the playhead and muted after it,
 * a red flag with its number above each mark, a short tick under each page turn, yellow marks
 * where a find heard the words, and a thin dark playhead. The bar heights come from the
 * recording's id, not the audio: the core keeps no levels. Tap or drag to seek.
 */
@Composable
private fun Timeline(
    rec: Recording,
    positionMs: Long,
    durationMs: Long,
    rtl: Boolean,
    onSeek: (Float) -> Unit,
    modifier: Modifier,
    time: (Long) -> String = { AudioTime.format(it) },
    hits: List<Long> = emptyList(),
) {
    val ink = LocalInkColors.current
    val markers = remember(rec, durationMs) { AudioTimeline.markers(rec, durationMs) }
    val lumen = voiceEnabled()
    val bars = if (lumen) emptyList() else remember(rec.id) { waveform(rec.id.hashCode(), 48) }
    val numbers = androidx.compose.ui.text.rememberTextMeasurer()
    val numberStyle = MaterialTheme.typography.labelSmall.copy(fontSize = 9.sp, fontWeight = FontWeight.Bold, color = ink.danger)
    // The marks are read out after "Position": "Marked moment 1 at 0:34".
    val marksSpoken = markers.filter { it.event.isMark }.map { stringResource(R.string.audio_mark_at, it.number, voiceTime(time(it.event.atMs))) }
    val label = (listOf(stringResource(R.string.audio_position)) + marksSpoken).joinToString(". ")
    val played = AudioTimeline.fraction(positionMs, durationMs)
    fun frac(x: Float, w: Int) = (x / w.coerceAtLeast(1)).coerceIn(0f, 1f).let { if (rtl) 1f - it else it }
    Canvas(
        modifier
            .height(if (lumen) 48.dp else 36.dp)
            .semantics {
                contentDescription = label
                if (lumen) {
                    progressBarRangeInfo = androidx.compose.ui.semantics.ProgressBarRangeInfo(played, 0f..1f)
                    setProgress { onSeek(it.coerceIn(0f, 1f)); true }
                }
            }
            .testTag("timeline")
            .pointerInput(rtl) { detectTapGestures { onSeek(frac(it.x, size.width)) } }
            .pointerInput(rtl) { detectHorizontalDragGestures { change, _ -> onSeek(frac(change.position.x, size.width)) } },
    ) {
        fun x(f: Float) = if (rtl) size.width * (1f - f) else size.width * f
        val cy = size.height / 2 + 3.dp.toPx()
        val maxH = 20.dp.toPx()
        val gap = 2.dp.toPx()
        val w = ((size.width - gap * (bars.size - 1)) / bars.size).coerceAtLeast(1f)
        val muted = AudioPlayerTokens.wave(ink)
        if (lumen) voiceTrack(played, muted, ink.accent)
        bars.forEachIndexed { i, b ->
            val f = (i + 0.5f) / bars.size
            val h = (maxH * b).coerceAtLeast(3.dp.toPx())
            val left = if (rtl) size.width - (i + 1) * w - i * gap else i * (w + gap)
            drawRoundRect(if (f < played) ink.accent else muted, Offset(left, cy - h / 2), Size(w, h), CornerRadius(w / 2))
        }
        for (m in markers) {
            val mx = x(m.fraction)
            if (m.event.isMark) {
                // A small flag above the bars.
                val top = 0f
                val pole = 8.dp.toPx()
                drawLine(ink.danger, Offset(mx, top), Offset(mx, top + pole), strokeWidth = 1.5.dp.toPx())
                val flag = Path().apply {
                    moveTo(mx, top)
                    lineTo(mx + (if (rtl) -6 else 6).dp.toPx(), top + 2.5.dp.toPx())
                    lineTo(mx, top + 5.dp.toPx())
                    close()
                }
                drawPath(flag, ink.danger)
                // Its number beside the flag, as the recording card counts them.
                val n = numbers.measure(m.number.toString(), numberStyle)
                val nx = if (rtl) mx - 7.dp.toPx() - n.size.width else mx + 7.dp.toPx()
                drawText(n, topLeft = Offset(nx, top - 2.dp.toPx()))
            } else {
                drawLine(ink.onSurfaceMuted, Offset(mx, cy + maxH / 2 + 1.dp.toPx()), Offset(mx, cy + maxH / 2 + 4.dp.toPx()), strokeWidth = 1.5.dp.toPx())
            }
        }
        for (h in hits) {
            val hx = x(AudioTimeline.fraction(h, durationMs))
            drawRoundRect(FIND_MARK, Offset(hx - 3.dp.toPx(), cy - maxH / 2 - 3.dp.toPx()), Size(6.dp.toPx(), maxH + 6.dp.toPx()), CornerRadius(3.dp.toPx()))
        }
        val px = x(played)
        drawRoundRect(ink.onSurface, Offset(px - 1.dp.toPx(), cy - maxH / 2 - 3.dp.toPx()), Size(2.dp.toPx(), maxH + 6.dp.toPx()), CornerRadius(1.dp.toPx()))
    }
}

/** The yellow of a find's marks on a waveform (Main), the highlighter's in every theme. */
internal val FIND_MARK = InkTokens.Ink.hlYellow

/** [n] bar heights between 0.2 and 1 from [seed]; the same recording always gets the same shape. */
internal fun waveform(seed: Int, n: Int): List<Float> {
    val r = java.util.Random(seed.toLong())
    return List(n) { 0.2f + r.nextFloat() * 0.8f }
}

/**
 * Where the find's words were said (flow 5, Main): with the player hidden, "Said 5 times" and
 * "Tap a mark to hear it" beside the recording's waveform, a yellow mark at each passage. A mark
 * plays from a little before it.
 */
@Composable
fun SaidStrip(rec: Recording, hits: List<Long>, time: (Long) -> String, onPlay: (Long) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    // Phase 5 (Ali 2026-11-27): media timelines run left to right in every language, as time does on players.
    val rtl = false
    val lumen = voiceEnabled()
    val bars = if (lumen) emptyList() else remember(rec.id) { waveform(rec.id.hashCode(), 48) }
    Surface(
        shape = RoundedCornerShape(26.dp),
        color = ink.surfaceRaised,
        border = popoverBorder(),
        shadowElevation = if (voiceEnabled()) voiceShadow() else 8.dp,
        modifier = modifier.widthIn(max = 680.dp).fillMaxWidth().heightIn(min = 52.dp).testTag("saidStrip"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(start = 8.dp, end = 16.dp, top = 6.dp, bottom = 6.dp)) {
            Box(Modifier.size(36.dp).clip(CircleShape).background(ink.accentContainer), contentAlignment = Alignment.Center) {
                Icon(painterResource(R.drawable.ic_waveform), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(18.dp))
            }
            Column(Modifier.widthIn(max = 220.dp)) {
                Text(
                    androidx.compose.ui.res.pluralStringResource(R.plurals.find_said_times, hits.size, hits.size),
                    style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                    color = ink.onSurface,
                    maxLines = 1,
                )
                Text(stringResource(R.string.find_tap_mark), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, maxLines = 2)
            }
            androidx.compose.foundation.layout.BoxWithConstraints(Modifier.weight(1f).height(40.dp)) {
                val w = maxWidth
                Canvas(Modifier.matchParentSize()) {
                    if (lumen) voiceTrack(0f, AudioPlayerTokens.wave(ink), ink.accent)
                    val gap = 2.dp.toPx()
                    val bw = ((size.width - gap * (bars.size - 1)) / bars.size).coerceAtLeast(1f)
                    val maxH = 20.dp.toPx()
                    val cy = size.height / 2
                    bars.forEachIndexed { i, b ->
                        val h = (maxH * b).coerceAtLeast(3.dp.toPx())
                        val left = if (rtl) size.width - (i + 1) * bw - i * gap else i * (bw + gap)
                        drawRoundRect(AudioPlayerTokens.wave(ink), Offset(left, cy - h / 2), Size(bw, h), CornerRadius(bw / 2))
                    }
                }
                for (h in hits) {
                    val f = AudioTimeline.fraction(h, rec.durationMs)
                    val x = w * (if (rtl) 1f - f else f) - 12.dp
                    val label = stringResource(R.string.find_play_match, voiceTime(time(h)))
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .padding(start = x.coerceAtLeast(0.dp))
                            .size(24.dp, 40.dp)
                            .clip(RoundedCornerShape(5.dp))
                            .clickable(role = Role.Button) { onPlay(h) }
                            .semantics { contentDescription = label }
                            .testTag("saidMark"),
                    ) {
                        Box(Modifier.width(6.dp).height(32.dp).clip(RoundedCornerShape(3.dp)).background(FIND_MARK))
                    }
                }
            }
        }
    }
}

/**
 * Flow 5 R3 (tablets): the title bar's one capsule while the player is tucked away, where the recording capsule sits
 * while recording: play or pause and the time; a tap brings the player back.
 */
@Composable
fun PlaybackCapsule(rec: Recording, state: AudioPlayer.State?, time: (Long) -> String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val duration = state?.durationMs?.takeIf { it > 0 } ?: rec.durationMs
    val shown = voiceTime("${time(state?.positionMs ?: 0)} / ${time(duration)}")
    val label = stringResource(R.string.audio_show_player) + ", " + rec.title + ", " + shown
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(18.dp),
        color = ink.accentContainer,
        contentColor = ink.onAccentContainer,
        modifier = Modifier
            .heightIn(min = 36.dp)
            .semantics(mergeDescendants = true) { contentDescription = label }
            .testTag("playbackCapsule"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.padding(start = 10.dp, end = 12.dp)) {
            Icon(
                painterResource(if (state?.playing == true) R.drawable.ic_pause else R.drawable.ic_play),
                contentDescription = null,
                tint = ink.accent,
                modifier = Modifier.size(16.dp),
            )
            Text(shown, style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), maxLines = 1)
        }
    }
}

/** The small pill when the player is hidden (phones; tablets have [PlaybackCapsule]): title and time; tap to show the player. */
@Composable
fun MiniPlayerPill(rec: Recording, state: AudioPlayer.State?, time: (Long) -> String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val duration = state?.durationMs?.takeIf { it > 0 } ?: rec.durationMs
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(18.dp),
        color = ink.surfaceRaised,
        border = popoverBorder(),
        shadowElevation = if (voiceEnabled()) voiceShadow() else 6.dp,
        modifier = Modifier.height(36.dp).testTag("showPlayer"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(start = 6.dp, end = 14.dp)) {
            Box(Modifier.size(26.dp).clip(CircleShape).background(ink.accentContainer), contentAlignment = Alignment.Center) {
                Icon(painterResource(if (state?.playing == true) R.drawable.ic_pause else R.drawable.ic_play), contentDescription = null, tint = ink.accent, modifier = Modifier.size(14.dp))
            }
            Text(
                "${rec.title} · ${voiceTime("${time(state?.positionMs ?: 0)} / ${time(duration)}")}",
                style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.widthIn(max = 360.dp),
            )
            Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = stringResource(R.string.audio_show_player), tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
        }
    }
}

/**
 * The library's mini player (flow 5, Ali 2026-11-27 R11): what keeps playing after leaving its notebook, with
 * Play/Pause and Close. A tap on the title opens the notebook, where the player picks it up.
 */
@Composable
fun LibraryMiniPlayer(modifier: Modifier = Modifier) {
    // Whole seconds are all it shows (Phase 5, late frames).
    val state by PlayerReaders.state(1000)
    val s = state ?: return
    if (s.notebookPath.isEmpty() || s.missing) return
    val ink = LocalInkColors.current
    val arabic = AudioTime.wantsArabicDigits(androidx.compose.ui.platform.LocalConfiguration.current.locales[0])
    val duration = s.durationMs.takeIf { it > 0 } ?: s.recording.durationMs
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = ink.surfaceRaised,
        border = popoverBorder(),
        shadowElevation = if (voiceEnabled()) voiceShadow() else 6.dp,
        modifier = modifier.testTag("libraryMiniPlayer"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
            modifier = Modifier.heightIn(min = 56.dp).padding(end = 4.dp),
        ) {
            Column(
                Modifier
                    .weight(1f)
                    .clickable(role = Role.Button, onClickLabel = stringResource(R.string.audio_open_notebook)) {
                        org.inkstead.app.knowledge.KnowledgeNav.openPath(s.notebookPath, null)
                    }
                    .padding(horizontal = 16.dp, vertical = 8.dp),
            ) {
                Text(s.recording.title, style = MaterialTheme.typography.titleSmall, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(
                    "${s.notebookTitle} · ${voiceTime("${AudioTime.format(s.positionMs, arabic)} / ${AudioTime.format(duration, arabic)}")}",
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            BarButton(
                if (s.playing) R.drawable.ic_pause else R.drawable.ic_play,
                stringResource(if (s.playing) R.string.audio_pause else R.string.audio_play),
                ink.accent,
                { AudioPlayer.playPause() },
                enabled = true,
                tag = "miniPlayPause",
            )
            BarButton(R.drawable.ic_close, stringResource(R.string.audio_close_player), ink.onSurfaceMuted, { AudioPlayer.close() }, enabled = true, tag = "miniClose")
        }
    }
}

/** The ⚙ popover: how ink shows while playing (AUD-03), Follow page and the lead-in (AUD-02). */
@Composable
fun PlaybackOptions(
    settings: ReplaySettings,
    leadInS: Int,
    onMode: (ReplayMode) -> Unit,
    onFollowPage: (Boolean) -> Unit,
    onLeadIn: (Int) -> Unit,
    modifier: Modifier = Modifier,
    /** Skip silence (flow 5, Main), right under the hint; null leaves the switch out. */
    skipSilence: Boolean = false,
    onSkipSilence: ((Boolean) -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    Surface(shape = popoverShape, color = ink.surfaceRaised, border = popoverBorder(), shadowElevation = if (voiceEnabled()) voiceShadow() else 12.dp, modifier = modifier.width(360.dp).testTag("playbackOptionsPanel")) {
        Column(Modifier.padding(16.dp)) {
            Text(stringResource(R.string.audio_show_ink), style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurfaceMuted, modifier = Modifier.padding(bottom = 8.dp))
            Segmented(
                // R4 (Ali 2026-11-27): Follow, the spec's default, first; then the design's Build up, Dim future, Off.
                options = listOf(ReplayMode.Follow, ReplayMode.BuildUp, ReplayMode.DimFuture, ReplayMode.Off).map { it to modeLabel(it) },
                selected = settings.mode,
                onPick = onMode,
            )
            Text(modeHint(settings.mode), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.padding(start = 2.dp, end = 2.dp, top = 8.dp, bottom = 8.dp))
            onSkipSilence?.let { set -> OptionSwitch(stringResource(R.string.audio_skip_silence), skipSilence, "skipSilence") { set(!skipSilence) } }
            OptionSwitch(stringResource(R.string.audio_follow_page), settings.followPage, "followPage") { onFollowPage(!settings.followPage) }
            Text(stringResource(R.string.audio_lead_in), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.padding(start = 2.dp, top = 8.dp, bottom = 6.dp))
            @OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
            androidx.compose.foundation.layout.FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                AudioChoices.leadIns.forEach { s ->
                    val on = s == leadInS
                    Surface(
                        onClick = { onLeadIn(s) },
                        shape = RoundedCornerShape(8.dp),
                        color = if (on) ink.accentContainer else ink.surfaceSunken,
                        contentColor = if (on) ink.onAccentContainer else ink.onSurface,
                        // Phase 5 (M3 sizes, 5.7): the accent edge carries the choice.
                        border = if (on) androidx.compose.foundation.BorderStroke(1.5.dp, org.inkstead.inkdesign.TagChipTokens.selectedEdge(ink)) else null,
                        modifier = Modifier.heightIn(min = 32.dp).widthIn(min = 50.dp).testTag("leadIn-$s"),
                    ) {
                        Box(contentAlignment = Alignment.Center, modifier = Modifier.padding(horizontal = 6.dp, vertical = 4.dp)) {
                            Text(stringResource(R.string.audio_seconds_short, s), style = MaterialTheme.typography.labelLarge, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                        }
                    }
                }
            }
        }
    }
}

/** A row with a label and a switch, the whole row toggles it. */
@Composable
private fun OptionSwitch(label: String, checked: Boolean, tag: String, onToggle: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .toggleable(value = checked, role = Role.Switch, onValueChange = { onToggle() })
            .padding(vertical = 6.dp, horizontal = 2.dp)
            .testTag(tag),
    ) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.weight(1f))
        InkSwitch(checked = checked, onCheckedChange = null)
    }
}

@Composable
fun modeLabel(mode: ReplayMode): String = stringResource(
    when (mode) {
        ReplayMode.Follow -> R.string.audio_mode_follow
        ReplayMode.DimFuture -> R.string.audio_mode_dim
        ReplayMode.BuildUp -> R.string.audio_mode_build
        ReplayMode.Off -> R.string.audio_mode_off
    },
)

@Composable
private fun modeHint(mode: ReplayMode): String = stringResource(
    when (mode) {
        ReplayMode.Follow -> R.string.audio_hint_follow
        ReplayMode.DimFuture -> R.string.audio_hint_dim
        ReplayMode.BuildUp -> R.string.audio_hint_build
        ReplayMode.Off -> R.string.audio_hint_off
    },
)

/** A choice as an M3 segmented button (InkSegmented); each segment keeps its tag `mode-<value>`. */
@Composable
private fun <T> Segmented(options: List<Pair<T, String>>, selected: T, onPick: (T) -> Unit) {
    org.inkstead.inkdesign.InkSegmented(
        options = options.map { it.second },
        selected = options.indexOfFirst { it.first == selected }.coerceAtLeast(0),
        onSelect = { onPick(options[it].first) },
        modifier = Modifier.fillMaxWidth(),
        tags = options.map { "mode-${it.first}" },
    )
}

/** The notebook's recordings (AUD-01 point 9, AUD-06): name, date and length, Import, and a menu per row. */
@Composable
fun RecordingsPanel(
    recordings: List<Recording>,
    selectedId: String?,
    sizes: Map<String, RecordingSize>,
    writeAlong: String?,
    time: (Long) -> String,
    onPick: (Recording) -> Unit,
    onImport: () -> Unit,
    onRename: (Recording) -> Unit,
    onExport: (Recording) -> Unit,
    onExportWithTranscript: ((Recording) -> Unit)? = null,
    onWriteAlong: (Recording) -> Unit,
    onDelete: (Recording) -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    Surface(shape = popoverShape, color = ink.surfaceRaised, border = popoverBorder(), shadowElevation = if (voiceEnabled()) voiceShadow() else 12.dp, modifier = modifier.width(340.dp).testTag("recordingsPanel")) {
        Column {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(start = 18.dp, end = 10.dp, top = 6.dp, bottom = 6.dp)) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.audio_recordings_title), style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                    Text(
                        androidx.compose.ui.res.pluralStringResource(R.plurals.audio_count, recordings.size, recordings.size),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                    )
                }
                InkIconButton(painterResource(R.drawable.ic_import), stringResource(R.string.audio_import), onImport, modifier = Modifier.testTag("importAudio"), tint = ink.onSurface)
                InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose, modifier = Modifier, tint = ink.onSurface)
            }
            HorizontalDivider(color = ink.outline)
            LazyColumn(Modifier.heightIn(max = 380.dp).padding(10.dp)) {
                items(recordings.asReversed(), key = { it.id }) { rec ->
                    RecordingRow(
                        rec = rec,
                        selected = rec.id == selectedId,
                        bytes = sizes[rec.id]?.bytes,
                        writingAlong = writeAlong == rec.id,
                        time = time,
                        onPick = { onPick(rec) },
                        onRename = { onRename(rec) },
                        onExport = { onExport(rec) },
                        onExportWithTranscript = onExportWithTranscript?.let { exportBundle -> { exportBundle(rec) } },
                        onWriteAlong = { onWriteAlong(rec) },
                        onDelete = { onDelete(rec) },
                    )
                }
            }
        }
    }
}

@Composable
private fun RecordingRow(
    rec: Recording,
    selected: Boolean,
    bytes: Long?,
    writingAlong: Boolean,
    time: (Long) -> String,
    onPick: () -> Unit,
    onRename: () -> Unit,
    onExport: () -> Unit,
    onExportWithTranscript: (() -> Unit)? = null,
    onWriteAlong: () -> Unit,
    onDelete: () -> Unit,
) {
    val ink = LocalInkColors.current
    var menu by remember { mutableStateOf(false) }
    Surface(
        onClick = onPick,
        shape = RoundedCornerShape(12.dp),
        color = if (selected) ink.surfaceRaised else Color.Transparent,
        shadowElevation = if (selected && voiceEnabled()) voiceShadow() else if (selected) 2.dp else 0.dp,
        // Phase 5 (M3 sizes, 5.6): the chosen recording has the list's accent edge (raised on raised is 1.0:1).
        border = if (selected) androidx.compose.foundation.BorderStroke(1.5.dp, org.inkstead.inkdesign.ListRowTokens.selectedEdge(ink)) else null,
        modifier = Modifier.fillMaxWidth().padding(vertical = 1.dp).testTag("recording-${rec.id}"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(start = 10.dp, top = 8.dp, bottom = 8.dp, end = 2.dp)) {
            Box(Modifier.size(34.dp).clip(RoundedCornerShape(10.dp)).background(if (selected) ink.accentContainer else ink.surfaceSunken), contentAlignment = Alignment.Center) {
                Icon(painterResource(if (voiceEnabled()) R.drawable.ic_mic else R.drawable.ic_waveform), contentDescription = null, tint = if (selected) ink.accent else ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
            }
            Column(Modifier.weight(1f)) {
                Text(
                    rec.title,
                    style = MaterialTheme.typography.bodyMedium.copy(fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal),
                    color = ink.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                val first = if (rec.isImported) stringResource(R.string.audio_imported_label) else startedLabel(rec.started)
                val size = bytes?.takeIf { it > 0 }?.let { " · " + android.text.format.Formatter.formatShortFileSize(androidx.compose.ui.platform.LocalContext.current, it) }.orEmpty()
                Text(
                    "$first · ${voiceTime(time(rec.durationMs))}$size" + if (writingAlong) " · " + stringResource(R.string.audio_writing_along) else "",
                    style = MaterialTheme.typography.bodySmall,
                    color = if (writingAlong) ink.accent else ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Box {
                InkIconButton(painterResource(R.drawable.ic_more), stringResource(R.string.audio_more_for, rec.title), { menu = true }, modifier = Modifier.size(48.dp).testTag("recordingMenu-${rec.id}"), tint = ink.onSurfaceMuted)
                InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.audio_rename)) }, onClick = { menu = false; onRename() })
                    DropdownMenuItem(text = { Text(stringResource(R.string.audio_export)) }, onClick = { menu = false; onExport() })
                    if (onExportWithTranscript != null && rec.transcript != null) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.audio_export_with_transcript)) },
                            onClick = { menu = false; onExportWithTranscript() },
                            modifier = Modifier.testTag("recordingExportWithTranscript-${rec.id}"),
                        )
                    }
                    if (rec.isImported) {
                        DropdownMenuItem(
                            text = { Text(stringResource(if (writingAlong) R.string.audio_write_along_stop else R.string.audio_write_along)) },
                            onClick = { menu = false; onWriteAlong() },
                        )
                    }
                    DropdownMenuItem(text = { Text(stringResource(R.string.delete), color = ink.danger) }, onClick = { menu = false; onDelete() })
                }
            }
        }
    }
}

/** "Today, 09:14" or "Oct 18" style start of a recording, in the device's time zone. */
@Composable
private fun startedLabel(started: String): String {
    val instant = runCatching { Instant.parse(started) }.getOrNull() ?: return ""
    val date = Date.from(instant)
    val today = java.time.LocalDate.now(ZoneId.systemDefault())
    val day = instant.atZone(ZoneId.systemDefault()).toLocalDate()
    val ctx = androidx.compose.ui.platform.LocalContext.current
    val t = android.text.format.DateFormat.getTimeFormat(ctx).format(date)
    return when (day) {
        today -> stringResource(R.string.audio_today_at, t)
        else -> DateFormat.getDateInstance(DateFormat.MEDIUM).format(date)
    }
}

/**
 * The long-press menu on stamped ink (AUD-02, flow 5): when it was written, Play from here, Copy
 * time link, Show in transcript, Select strokes and Make flashcard. The last three are left out
 * where the notebook has no transcript, lasso or cards.
 */
@Composable
fun StrokeMenuCard(
    menu: StrokeMenu,
    recTitle: String,
    time: (Long) -> String,
    onPlay: () -> Unit,
    onCopyLink: () -> Unit,
    modifier: Modifier = Modifier,
    onShowTranscript: (() -> Unit)? = null,
    onSelect: (() -> Unit)? = null,
    onMakeCard: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(16.dp), color = ink.surfaceRaised, border = popoverBorder(), shadowElevation = if (voiceEnabled()) voiceShadow() else 12.dp, modifier = modifier.width(280.dp).testTag("strokeMenu")) {
        Column(Modifier.padding(6.dp)) {
            Text(
                stringResource(R.string.audio_written_at, voiceTime(time(menu.hit.atMs)), recTitle),
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                color = ink.onSurfaceMuted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(start = 10.dp, end = 10.dp, top = 6.dp, bottom = 8.dp),
            )
            MenuRow(R.drawable.ic_play, stringResource(R.string.audio_play_from_here), voiceTime(time(menu.hit.playFromMs)), onPlay, "menuPlay")
            // `f5_stroke_menu`: Play from here, Show in transcript, Copy time link, Select strokes, Make flashcard.
            onShowTranscript?.let { MenuRow(R.drawable.ic_transcript, stringResource(R.string.audio_show_in_transcript), null, it, "menuTranscript") }
            MenuRow(R.drawable.ic_link, stringResource(R.string.audio_copy_time_link), null, onCopyLink, "menuLink")
            onSelect?.let { MenuRow(R.drawable.ic_lasso, stringResource(R.string.audio_select_strokes), null, it, "menuSelect") }
            onMakeCard?.let { MenuRow(R.drawable.ic_kb_cards, stringResource(R.string.audio_make_flashcard), null, it, "menuCard") }
        }
    }
}

/** How many rows the stroke menu shows, to place it above or below the ink. */
fun strokeMenuRows(transcript: Boolean, select: Boolean, card: Boolean): Int = 2 + listOf(transcript, select, card).count { it }

@Composable
private fun MenuRow(icon: Int, label: String, trailing: String?, onClick: () -> Unit, tag: String) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(10.dp)).clickable(role = Role.Button, onClick = onClick).padding(horizontal = 10.dp).testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
        Text(label, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        trailing?.let { Text(it, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted) }
    }
}

/**
 * Over lassoed ink that has a recording (flow 5, Main): "Said at 0:12, 0:37" when the transcript
 * has passages from while it was written, else "Written at 0:37", on the accent container; then
 * Play this part, Show in transcript, Make flashcard and Clear selection.
 */
@Composable
fun SelectionAudioBar(
    label: String,
    onPlay: () -> Unit,
    onTranscript: (() -> Unit)?,
    transcriptOpen: Boolean,
    onClear: () -> Unit,
    onMakeCard: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(14.dp), color = ink.surfaceRaised, border = popoverBorder(), shadowElevation = if (voiceEnabled()) voiceShadow() else 10.dp, modifier = Modifier.testTag("selectionAudio")) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp), modifier = Modifier.padding(5.dp)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier
                    .padding(end = 4.dp)
                    .heightIn(min = 32.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(ink.accentContainer)
                    .padding(horizontal = 10.dp),
            ) {
                Icon(painterResource(R.drawable.ic_waveform), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(15.dp))
                Text(label, style = MaterialTheme.typography.labelLarge, color = ink.onAccentContainer, maxLines = 2, modifier = Modifier.widthIn(max = 280.dp).testTag("selectionSaid"))
            }
            InkIconButton(painterResource(R.drawable.ic_play), stringResource(R.string.audio_play_part), onPlay, modifier = Modifier.testTag("selectionPlay"), tint = ink.onSurface)
            if (onTranscript != null) {
                InkToolbarToggle(painterResource(R.drawable.ic_transcript), stringResource(R.string.audio_show_in_transcript), transcriptOpen, { onTranscript() }, modifier = Modifier.testTag("selectionTranscript"))
            }
            if (onMakeCard != null) {
                InkIconButton(painterResource(R.drawable.ic_kb_cards), stringResource(R.string.audio_make_flashcard), onMakeCard, modifier = Modifier.testTag("selectionCard"), tint = ink.onSurface)
            }
            InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.audio_clear_selection), onClear, tint = ink.onSurface)
        }
    }
}
