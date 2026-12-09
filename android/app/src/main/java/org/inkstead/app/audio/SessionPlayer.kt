// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import android.content.Context
import androidx.annotation.OptIn
import androidx.media3.common.ForwardingSimpleBasePlayer
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Metadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.common.text.CueGroup
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.MediaSession
import org.inkstead.app.R

/**
 * The player as the media session shows it: in the notification, on the lock screen, on a watch and to every other
 * controller. With the app lock on ([hidden]) it says only "Recording", as reminders say "Reminder". That replaces the
 * whole item, not just its title: a file can carry a title, an artist and artwork of its own, and an error can name
 * the file, which is in the notebook's folder. Playing and seeking stay the same. Main thread.
 */
@OptIn(UnstableApi::class)
internal class SessionPlayer(context: Context, player: Player) : ForwardingSimpleBasePlayer(player) {
    private val app = context.applicationContext

    /** The app lock is on. */
    var hidden = false
        set(value) {
            if (field == value) return
            field = value
            invalidateState()
        }

    /** The last error and what stands for it. Kept, so the same error is not told as a new one each time. */
    private var lastError: Pair<PlaybackException, PlaybackException>? = null

    private fun hide(error: PlaybackException): PlaybackException {
        val last = lastError?.takeIf { it.first === error } ?: (error to PlaybackException(null, null, error.errorCode))
        lastError = last
        return last.second
    }

    override fun getState(): State {
        val state = super.getState()
        return if (hidden) hide(state) else state
    }

    private fun hide(state: State): State {
        val metadata = MediaMetadata.Builder().setTitle(app.getString(R.string.home_new_recording)).build()
        val item = MediaItem.Builder().setMediaId(HIDDEN_ID).setMediaMetadata(metadata).build()
        val playlist = state.playlist.map { shown ->
            MediaItemData.Builder(shown.uid)
                .setMediaItem(item)
                .setMediaMetadata(metadata)
                .setTracks(Tracks.EMPTY)
                .setIsSeekable(shown.isSeekable)
                .setIsDynamic(shown.isDynamic)
                .setDefaultPositionUs(shown.defaultPositionUs)
                .setDurationUs(shown.durationUs)
                .setPositionInFirstPeriodUs(shown.positionInFirstPeriodUs)
                .setIsPlaceholder(shown.isPlaceholder)
                .setPeriods(shown.periods)
                .build()
        }
        return state.buildUpon()
            .setPlaylist(playlist)
            .setPlaylistMetadata(MediaMetadata.EMPTY)
            .setTimedMetadata(Metadata())
            .setCurrentCues(CueGroup.EMPTY_TIME_ZERO)
            .setPlayerError(state.playerError?.let { hide(it) })
            .build()
    }

    companion object {
        const val HIDDEN_ID = "recording"
    }
}

/**
 * Who may use the media session: Inkstead itself, and the controllers Media3 trusts. Those are the system, apps that
 * may control media (MEDIA_CONTENT_CONTROL, STATUS_BAR_SERVICE) and the notification listeners the person turned on.
 *
 * Only connecting is checked here, not [onMediaButtonEvent]: Media3 1.10 marks every media button, so a headset's too,
 * as not trusted, then runs it as Inkstead's own notification controller or as a controller that connects here.
 * PlaybackService is not exported, so no other app can send it a media button.
 */
@OptIn(UnstableApi::class)
internal object TrustedControllers : MediaSession.Callback {
    override fun onConnect(session: MediaSession, controller: MediaSession.ControllerInfo): MediaSession.ConnectionResult =
        if (controller.isTrusted) {
            MediaSession.ConnectionResult.AcceptedResultBuilder(session).build()
        } else {
            MediaSession.ConnectionResult.reject()
        }
}
