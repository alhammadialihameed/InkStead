// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import org.inkstead.app.design.InkTokens.Spacing

/**
 * Flow 5 R3: the player in the transcript panel's foot, while that panel lies over the page (windows of 600–839 dp).
 * The same player as at the bottom of the page, with its options above it; the panel's header picks the recording, so
 * the title opens no list here. Nothing while a recording runs or while the player is tucked away (the title bar's
 * capsule brings it back).
 */
@Composable
fun AudioPlayerFoot(audio: NotebookAudio, modifier: Modifier = Modifier) {
    val live by AudioRecorder.live.collectAsState()
    // The timeline needs every position, as the player at the bottom of the page reads it (Phase 5 late frames).
    val player by PlayerReaders.state(1)
    if (live != null || !audio.panelOpen) return
    val own = audio.ownPlayer(player)
    val rec = own?.recording ?: audio.selected ?: return
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = modifier.fillMaxWidth().padding(Spacing.s2).testTag("playerFoot"),
    ) {
        if (audio.optionsOpen) {
            PlaybackOptions(
                settings = audio.replaySettings,
                leadInS = audio.settings.leadInS,
                onMode = { audio.setMode(it) },
                onFollowPage = { audio.setReplay(audio.replaySettings.copy(followPage = it)) },
                onLeadIn = { audio.setLeadIn(it) },
                skipSilence = audio.settings.skipSilence,
                onSkipSilence = { audio.setSkipSilence(it) },
            )
        }
        PlayerCapsule(
            rec = rec,
            state = own,
            speed = own?.speed ?: audio.settings.defaultSpeed,
            skipS = audio.settings.skipS,
            time = audio::time,
            optionsOpen = audio.optionsOpen,
            // About 420 dp wide: the phone layout of the player fits it.
            compact = true,
            onBack = { audio.skip(back = true) },
            onPlayPause = { audio.playPause() },
            onForward = { audio.skip(back = false) },
            onTitle = {},
            onSeek = { audio.seek(it) },
            onSpeed = { audio.cycleSpeed() },
            onOptions = { audio.optionsOpen = !audio.optionsOpen; audio.listOpen = false },
            onHide = { audio.panelOpen = false; audio.optionsOpen = false; audio.listOpen = false },
            onTranscript = { audio.transcriptOpen = !audio.transcriptOpen },
            transcriptOpen = audio.transcriptOpen,
        )
    }
}
