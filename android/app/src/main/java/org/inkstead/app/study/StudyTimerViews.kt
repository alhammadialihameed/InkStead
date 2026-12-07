// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkPopIn
import org.inkstead.app.design.inkPopOut
import kotlin.math.abs
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/**
 * The small floating timer (flow 6 "Review" A4) in a corner of [this] box. Drag it to another
 * corner; the button pauses and resumes; a long press offers skip, stop and focus mode.
 */
@Composable
fun BoxScope.StudyTimerOverlay() {
    val context = LocalContext.current
    val s = StudyTimer.state
    var corner by remember { mutableIntStateOf(TimerPrefs.corner(context)) }
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val alignment = when (corner) {
        0 -> Alignment.TopStart
        1 -> Alignment.TopEnd
        2 -> Alignment.BottomStart
        else -> Alignment.BottomEnd
    }
    AnimatedVisibility(
        visible = s.visible,
        enter = inkPopIn(),
        exit = inkPopOut(),
        modifier = Modifier
            .align(alignment)
            // Clear of the title bars at the top and the pen tray at the bottom.
            .padding(start = Spacing.s4, end = Spacing.s4, top = if (corner < 2) 72.dp else 0.dp, bottom = if (corner >= 2) 96.dp else 0.dp)
            .pointerInput(rtl) {
                var total = Offset.Zero
                detectDragGestures(
                    onDragStart = { total = Offset.Zero },
                    onDragEnd = {
                        var c = corner
                        // Start and end follow the layout direction.
                        val towardsEnd = if (rtl) total.x < 0 else total.x > 0
                        if (abs(total.x) > 40.dp.toPx()) c = (c and 2) or (if (towardsEnd) 1 else 0)
                        if (abs(total.y) > 40.dp.toPx()) c = (c and 1) or (if (total.y > 0) 2 else 0)
                        corner = c
                        TimerPrefs.setCorner(context, c)
                    },
                ) { change, drag ->
                    change.consume()
                    total += drag
                }
            },
    ) {
        TimerPill(s)
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun TimerPill(s: TimerStateInfo) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var menu by remember { mutableStateOf(false) }
    LaunchedEffect(s) {
        while (true) {
            now = System.currentTimeMillis()
            val left = StudyTimer.seconds(s, now)
            // A phase that reached 0 is settled (the next phase, or the start button).
            if (s.running && !s.paused && s.phase != "stopwatch" && left == 0L) {
                StudyTimer.refresh()
                break
            }
            delay(1000 - now % 1000)
        }
    }
    val seconds = StudyTimer.seconds(s, now)
    val shape = RoundedCornerShape(50)
    val pause = stringResource(R.string.timer_pause)
    val resume = stringResource(R.string.timer_resume)
    val skip = stringResource(R.string.timer_skip)
    val stop = stringResource(R.string.timer_stop)
    val focusLabel = stringResource(if (FocusMode.active) R.string.focus_leave else R.string.focus_mode)
    Box {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier
                .shadow(8.dp, shape)
                .background(ink.surfaceRaised, shape)
                .border(1.dp, ink.outline, shape)
                .combinedClickable(onClick = {}, onLongClick = { menu = true })
                .heightIn(min = 52.dp)
                .padding(start = Spacing.s3, end = Spacing.s1, top = Spacing.s1, bottom = Spacing.s1)
                .semantics {
                    customActions = listOf(
                        CustomAccessibilityAction(skip) { StudyTimer.skip(); true },
                        CustomAccessibilityAction(stop) { StudyTimer.stop(); true },
                        CustomAccessibilityAction(focusLabel) { FocusMode.toggle(); true },
                    )
                }
                .testTag("timerPill"),
        ) {
            if (s.running) {
                Box(contentAlignment = Alignment.Center, modifier = Modifier.size(28.dp)) {
                    val progress = if (s.phase == "stopwatch" || s.durationMs <= 0) 1f else (seconds * 1000f / s.durationMs).coerceIn(0f, 1f)
                    CircularProgressIndicator(
                        progress = { progress },
                        color = if (s.phase == "focus") ink.accent else StudyColors.good,
                        trackColor = ink.outline,
                        strokeWidth = 3.dp,
                        modifier = Modifier.size(26.dp),
                    )
                }
                Column(Modifier.widthIn(max = 220.dp)) {
                    Text(
                        "%d:%02d".format(seconds / 60, seconds % 60),
                        style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"),
                        color = ink.onSurface,
                        modifier = Modifier.testTag("timerTime"),
                    )
                    Text(
                        if (s.paused) stringResource(R.string.timer_paused) else StudyTimer.subtitle(context, s),
                        style = MaterialTheme.typography.labelSmall,
                        color = ink.onSurfaceMuted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                androidx.compose.material3.IconButton(
                    onClick = { if (s.paused) StudyTimer.resume() else StudyTimer.pause() },
                    modifier = Modifier.testTag("timerPause"),
                ) {
                    Icon(
                        painterResource(if (s.paused) R.drawable.ic_play else R.drawable.ic_pause),
                        contentDescription = if (s.paused) resume else pause,
                        tint = ink.onSurface,
                        modifier = Modifier.size(20.dp),
                    )
                }
            } else {
                Icon(painterResource(R.drawable.ic_kb_timer), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
                Text(
                    stringResource(R.string.timer_next, StudyTimer.phaseTitle(context, s.next)),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurface,
                )
                InkButton(stringResource(R.string.timer_start), { StudyTimer.start(s.next, s.subject) }, modifier = Modifier.padding(end = Spacing.s1).testTag("timerStartNext"))
            }
        }
        InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            if (s.running) {
                DropdownMenuItem(text = { Text(skip) }, onClick = { menu = false; StudyTimer.skip() })
            }
            DropdownMenuItem(text = { Text(stop) }, modifier = Modifier.testTag("timerStop"), onClick = { menu = false; StudyTimer.stop() })
            DropdownMenuItem(text = { Text(focusLabel) }, onClick = { menu = false; FocusMode.toggle() })
        }
    }
}

/** The small button to leave focus mode, in a corner (LRN-10 step 6). */
@Composable
fun LeaveFocusButton(modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.focus_leave)
    val showToolbar = stringResource(R.string.focus_show_toolbar)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = modifier
            .background(ink.surfaceRaised, CircleShape)
            .clickable(role = Role.Button) { FocusMode.request(false) }
            .heightIn(min = 40.dp)
            .padding(horizontal = Spacing.s3)
            .semantics { customActions = listOf(CustomAccessibilityAction(showToolbar) { FocusMode.request(false); true }) }
            .testTag("focusLeave"),
    ) {
        Icon(painterResource(R.drawable.ic_focus), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
        Text(label, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
    }
}

/**
 * The one-line bar under the title while focus mode is on (`focus`): "Focus · Other tabs and notifications wait …"
 * with Leave focus at its end (F3).
 */
@Composable
fun FocusBanner(modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = modifier
            .fillMaxWidth()
            .background(ink.surface)
            .heightIn(min = 60.dp)
            .padding(horizontal = Spacing.s3)
            .semantics(mergeDescendants = false) { liveRegion = LiveRegionMode.Polite }
            .testTag("focusBanner"),
    ) {
        Icon(painterResource(R.drawable.ic_focus), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
        Text(
            buildAnnotatedString {
                withStyle(SpanStyle(fontWeight = FontWeight.SemiBold, color = ink.onSurface)) { append(stringResource(R.string.timer_focus)) }
                append(" · ")
                append(stringResource(R.string.focus_banner))
            },
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        LeaveFocusButton()
    }
}

/** The four study timer presets (`6:timer`): Focus 25, Break 5, Long 15, Stopwatch. */
enum class StudyTimerPreset(val phase: String) {
    Focus("focus"),
    ShortBreak("short-break"),
    LongBreak("long-break"),
    Stopwatch("stopwatch");

    fun label(context: android.content.Context, settings: TimerSettingsInfo = currentTimerSettings()): String = when (this) {
        Focus -> context.getString(R.string.timer_preset_focus, settings.focusMin)
        ShortBreak -> context.getString(R.string.timer_preset_break, settings.shortMin)
        LongBreak -> context.getString(R.string.timer_preset_long, settings.longMin)
        Stopwatch -> context.getString(R.string.timer_stopwatch)
    }

    fun label(settings: TimerSettingsInfo = currentTimerSettings()): String = when (this) {
        Focus -> "Focus ${settings.focusMin}"
        ShortBreak -> "Break ${settings.shortMin}"
        LongBreak -> "Long ${settings.longMin}"
        Stopwatch -> "Stopwatch"
    }
}

internal fun currentTimerSettings(): TimerSettingsInfo = TimerSettingsInfo(
    focusMin = TimerPrefs.minutes(TimerPrefs.FOCUS_MIN, 25),
    shortMin = TimerPrefs.minutes(TimerPrefs.SHORT_MIN, 5),
    longMin = TimerPrefs.minutes(TimerPrefs.LONG_MIN, 15),
    longEvery = TimerPrefs.minutes(TimerPrefs.LONG_EVERY, 4),
)

/** Preset picker dialog for starting a study timer (`6:timer`). */
@Composable
fun StudyTimerPresetDialog(
    subject: String,
    settings: TimerSettingsInfo = currentTimerSettings(),
    onDismiss: () -> Unit,
    onStart: (StudyTimerPreset) -> Unit = { preset -> StudyTimer.start(preset.phase, subject) },
) {
    val context = LocalContext.current
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.timer_study_timer)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth().testTag("timerPresetDialog")) {
                for (preset in StudyTimerPreset.entries) {
                    InkButton(
                        preset.label(context, settings),
                        onClick = {
                            onDismiss()
                            onStart(preset)
                        },
                        style = if (preset == StudyTimerPreset.Focus) InkButtonStyle.Primary else InkButtonStyle.Secondary,
                        modifier = Modifier.fillMaxWidth().testTag("timerPreset:${preset.phase}"),
                    )
                }
            }
        },
        confirmButton = {},
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
        },
    )
}

/** Study timer presets for [subject] and "Focus mode", for the editors' menus. */
@Composable
fun TimerMenuItems(subject: String, close: () -> Unit) {
    val context = LocalContext.current
    val settings = currentTimerSettings()
    for (preset in StudyTimerPreset.entries) {
        DropdownMenuItem(
            text = { Text(preset.label(context, settings)) },
            leadingIcon = if (preset == StudyTimerPreset.Focus) {
                { Icon(painterResource(R.drawable.ic_kb_timer), contentDescription = null, modifier = Modifier.size(20.dp)) }
            } else {
                null
            },
            modifier = Modifier.testTag(if (preset == StudyTimerPreset.Focus) "editorStudyTimer" else "editorStudyTimer:${preset.phase}"),
            onClick = {
                close()
                StudyTimer.start(preset.phase, subject)
            },
        )
    }
    DropdownMenuItem(
        text = { Text(stringResource(R.string.focus_mode)) },
        leadingIcon = { Icon(painterResource(R.drawable.ic_focus), contentDescription = null, modifier = Modifier.size(20.dp)) },
        modifier = Modifier.testTag("editorFocus"),
        onClick = {
            close()
            FocusMode.request(true)
        },
    )
}
