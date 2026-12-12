// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.voice

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkPlayButton
import org.inkstead.inkdesign.LocalReduceMotion
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.inkdesign.LumenMotion
import org.inkstead.inkdesign.LumenWaveform
import org.inkstead.inkdesign.rememberLumenBreathe

/** Real decoded waveforms for voice messages, keyed by library-relative audio path. */
internal val LocalVoiceWaveforms = compositionLocalOf<Map<String, List<Float>>> { emptyMap() }

@Composable
internal fun voiceShadow() = LumenSurfaces.cardShadow(LocalInkColors.current, LocalEink.current)

@Composable
internal fun voiceStill() = voiceEnabled() && (LocalEink.current || LocalReduceMotion.current)

/** Only the control that ends a recording carries the recording light. */
@Composable
internal fun Modifier.recordingLight(active: Boolean, paused: Boolean = false): Modifier {
    val light = LocalInkColors.current.glow
    if (!active || LocalEink.current || light.alpha == 0f) return this
    val level = rememberLumenBreathe(!paused)
    return drawBehind {
        val radius = (size.minDimension / 2 + 28.dp.toPx()) * LumenMotion.breatheScale(level())
        drawCircle(Brush.radialGradient(listOf(light, light, Color.Transparent), center, radius), radius)
    }
}

@Composable
internal fun LumenRecordingBar(elapsed: String, levels: List<Float>, locked: Boolean, onCancel: () -> Unit) {
    val ink = LocalInkColors.current
    Column(Modifier.fillMaxWidth().testTag("voiceRecordingBar")) {
        Text(stringResource(R.string.audio_recording), style = MaterialTheme.typography.labelLarge, color = ink.onSurface)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(voiceTime(elapsed), style = MaterialTheme.typography.headlineMedium.copy(fontFeatureSettings = "tnum"), color = ink.onSurface)
            Canvas(Modifier.weight(1f).height(36.dp)) {
                val step = 5.dp.toPx()
                val count = minOf(levels.size, (size.width / step).toInt())
                for (i in 0 until count) {
                    val x = (i + 0.5f) * step
                    val at = if (layoutDirection == LayoutDirection.Rtl) size.width - x else x
                    val h = levels[levels.size - count + i].coerceIn(0f, 1f) * (center.y - 2.dp.toPx())
                    drawLine(ink.accent, Offset(at, center.y - h), Offset(at, center.y + h), 3.dp.toPx(), StrokeCap.Round)
                }
            }
        }
        if (locked) {
            InkButton(stringResource(R.string.cancel), onCancel, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("voiceCancel"))
        } else {
            Text(stringResource(R.string.voice_release_cancel), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
        }
    }
}

/** Voice messages follow reading direction. The notebook seek control always runs left to right. */
internal fun DrawScope.voiceTrack(progress: Float, track: Color, fill: Color, rtl: Boolean = false) {
    val inset = minOf(3.dp.toPx(), center.x)
    val start = if (rtl) size.width - inset else inset
    val end = size.width - start
    val width = inset * 2
    drawLine(track, Offset(start, center.y), Offset(end, center.y), width, StrokeCap.Round)
    if (progress > 0f) {
        drawLine(fill, Offset(start, center.y), Offset(start + (end - start) * progress.coerceAtMost(1f), center.y), width, StrokeCap.Round)
    }
}

@Composable
internal fun LumenVoicePlayback(
    playing: Boolean,
    enabled: Boolean,
    progress: Float,
    time: String,
    onToggle: () -> Unit,
    onMore: () -> Unit,
    levels: List<Float>? = null,
) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        InkPlayButton(playing, stringResource(R.string.voice_play), stringResource(R.string.voice_pause),
            onToggle, Modifier.testTag("voicePlay"), enabled = enabled)
        if (!levels.isNullOrEmpty()) {
            LumenWaveform(levels, progress, Modifier.weight(1f).testTag("voiceWave"))
        } else {
            Canvas(Modifier.weight(1f).height(24.dp)) {
                voiceTrack(progress, ink.outline, ink.accent, rtl = layoutDirection == LayoutDirection.Rtl)
            }
        }
        Text(voiceTime(time), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        InkIconButton(painterResource(R.drawable.ic_more), stringResource(R.string.voice_more), onMore,
            modifier = Modifier.testTag("voiceMore"), tint = ink.onSurfaceMuted)
    }
}

internal fun SemanticsPropertyReceiver.cueSelection(current: Boolean) {
    // The active cue changes at a boundary. Playback ticks must not trigger announcements.
    selected = current
}

@Composable
internal fun LumenCue(time: String, current: Boolean, onSeek: () -> Unit, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    val timestamp = voiceTime(time)
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
        .background(if (current) ink.accentContainer else Color.Transparent)
        .semantics { cueSelection(current) }
        .clickable(role = Role.Button, onClickLabel = stringResource(R.string.voice_seek_to, timestamp), onClick = onSeek)
        .padding(8.dp)) {
        Text(timestamp, style = MaterialTheme.typography.labelMedium,
            fontWeight = if (current) FontWeight.Bold else FontWeight.Normal, color = ink.onSurface)
        content()
    }
}
