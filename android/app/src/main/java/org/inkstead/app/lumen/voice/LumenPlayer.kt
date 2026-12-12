// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.voice

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkToolbarButton
import org.inkstead.inkdesign.InkToolbarToggle
import org.inkstead.inkdesign.LumenCard

@Composable
internal fun LumenPlayer(
    title: String, position: String, duration: String, speed: String, playing: Boolean,
    optionsOpen: Boolean, transcriptOpen: Boolean, onTitle: () -> Unit, onPlayPause: () -> Unit,
    onSpeed: () -> Unit, onOptions: () -> Unit, onHide: () -> Unit, onTranscript: (() -> Unit)?,
    modifier: Modifier, skip: @Composable (Boolean) -> Unit, timeline: @Composable (Modifier) -> Unit,
) {
    val ink = LocalInkColors.current
    LumenCard(modifier.widthIn(max = 680.dp).fillMaxWidth().testTag("audioPlayer")) {
        Row(Modifier.padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f).heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onTitle)
                .testTag("playerTitle").padding(start = 8.dp), contentAlignment = Alignment.CenterStart) {
                Text(title, style = MaterialTheme.typography.titleSmall, color = ink.onSurface,
                    maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            if (onTranscript != null) {
                InkToolbarToggle(painterResource(R.drawable.ic_transcript), stringResource(R.string.transcript_title),
                    transcriptOpen, { onTranscript() }, modifier = Modifier.testTag("transcriptButton"))
            }
            InkToolbarToggle(painterResource(R.drawable.ic_sliders), stringResource(R.string.audio_options),
                optionsOpen, { onOptions() }, modifier = Modifier.testTag("playbackOptions"))
            InkToolbarButton(painterResource(R.drawable.ic_chevron_up), stringResource(R.string.audio_hide_player),
                onHide, modifier = Modifier.testTag("hidePlayer"))
        }
        // Keep both clocks on their physical ends, even when the controls above mirror.
        Row(Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            val rtl = androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl
            Text(voiceTime(if (rtl) duration else position), style = MaterialTheme.typography.labelMedium, color = ink.onSurface)
            timeline(Modifier.weight(1f))
            Text(voiceTime(if (rtl) position else duration), style = MaterialTheme.typography.labelMedium, color = ink.onSurface)
        }
        Row(Modifier.fillMaxWidth().padding(bottom = 10.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center) {
            Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                Box(Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp).clickable(role = Role.Button, onClick = onSpeed)
                    .testTag("speed"), contentAlignment = Alignment.Center) {
                    Text(speed, color = ink.accent, style = MaterialTheme.typography.labelLarge)
                }
            }
            skip(true)
            Box(Modifier.size(64.dp).clip(RoundedCornerShape(22.dp)).background(ink.accent)
                .clickable(role = Role.Button, onClick = onPlayPause).testTag("playPause"), contentAlignment = Alignment.Center) {
                Icon(painterResource(if (playing) R.drawable.ic_pause else R.drawable.ic_play),
                    stringResource(if (playing) R.string.voice_pause else R.string.voice_play), Modifier.size(32.dp), tint = ink.onAccent)
            }
            skip(false)
            Spacer(Modifier.weight(1f))
        }
    }
}
