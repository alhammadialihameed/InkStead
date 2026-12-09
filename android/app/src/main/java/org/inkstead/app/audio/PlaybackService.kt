// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import android.app.PendingIntent
import android.content.Intent
import android.content.SharedPreferences
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import org.inkstead.app.MainActivity
import org.inkstead.app.tasks.ReminderPrivacy

/**
 * The media session around [AudioPlayer] (AUD-05): play, pause and seeking from the
 * notification, the lock screen and headset buttons. Media3 keeps the service in the
 * foreground while it plays.
 *
 * Not exported. Another app could start it with a media button, which Media3 runs as Inkstead's own without asking
 * [TrustedControllers], or bind to it. The system's controls use the platform session, not this service.
 */
class PlaybackService : MediaSessionService() {
    private var session: MediaSession? = null

    /** Kept here: the preferences hold their listeners weakly. */
    private val lockChanged = SharedPreferences.OnSharedPreferenceChangeListener { _, _ -> followAppLock() }

    private fun followAppLock() {
        AudioPlayer.sessionPlayer(this).hidden = ReminderPrivacy.of(ReminderPrivacy.appLockOn(this)).hidesText
    }

    override fun onCreate() {
        super.onCreate()
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        // Before the session is there, so it never shows a title it shouldn't.
        followAppLock()
        ReminderPrivacy.preferences(this).registerOnSharedPreferenceChangeListener(lockChanged)
        session = MediaSession.Builder(this, AudioPlayer.sessionPlayer(this))
            .setSessionActivity(open)
            .setCallback(TrustedControllers)
            .build()
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = session

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Swiping the app away while nothing plays ends the session; while playing it keeps going.
        val p = session?.player
        if (p == null || !p.playWhenReady || p.mediaItemCount == 0) stopSelf()
    }

    override fun onDestroy() {
        ReminderPrivacy.preferences(this).unregisterOnSharedPreferenceChangeListener(lockChanged)
        // The player belongs to AudioPlayer and stays; only the session goes.
        session?.release()
        session = null
        super.onDestroy()
    }
}
