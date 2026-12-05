// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.ServiceInfo
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import org.inkstead.app.MainActivity
import org.inkstead.app.R
import org.inkstead.app.tasks.ReminderPrivacy
import org.inkstead.inkdesign.InkSystemColors

/**
 * Keeps the recording going in the background (AUD-04): a foreground service of type
 * microphone, started while the editor is on screen, with an ongoing notification that shows
 * the time and has Pause and Stop. The recording itself lives in [AudioRecorder].
 */
class RecordingService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var foreground = false

    /** Kept here: the preferences hold their listeners weakly. */
    private val lockChanged = SharedPreferences.OnSharedPreferenceChangeListener { _, _ -> AudioRecorder.live.value?.let(::show) }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, getString(R.string.audio_channel_recording), NotificationManager.IMPORTANCE_LOW).apply {
                setShowBadge(false)
                setSound(null, null)
            },
        )
        ReminderPrivacy.preferences(this).registerOnSharedPreferenceChangeListener(lockChanged)
        scope.launch {
            AudioRecorder.live.combine(AudioRecorder.stopping) { live, stopping -> live to stopping }.collect { (live, stopping) ->
                when {
                    live != null -> show(live)
                    !stopping && foreground -> stopSelf()
                }
            }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // startForeground comes first, whatever the intent: the system expects it within seconds.
        val live = AudioRecorder.live.value
        if (!foreground) {
            val n = notification(live)
            ServiceCompat.startForeground(this, ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
            foreground = true
        }
        when (intent?.action) {
            ACTION_PAUSE -> AudioRecorder.togglePause()
            ACTION_STOP -> AudioRecorder.stop()
        }
        if (live == null && !AudioRecorder.isRecording) stopSelf()
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        ReminderPrivacy.preferences(this).unregisterOnSharedPreferenceChangeListener(lockChanged)
        scope.cancel()
        super.onDestroy()
    }

    private fun show(live: LiveRecording) {
        if (!foreground) return
        getSystemService(NotificationManager::class.java).notify(ID, notification(live))
    }

    private fun notification(live: LiveRecording?): Notification {
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val paused = live?.paused == true
        val elapsed = live?.elapsedAt(AudioRecorder.now()) ?: 0
        val b = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_mic)
            .setColor(InkSystemColors.liveUpdate(InkSystemColors.isDark(this)).accentArgb)
            // With the app lock on it names nothing from the library, like reminders and playback.
            .setContentTitle(shownTitle(live?.title, ReminderPrivacy.appLockOn(this)) ?: getString(R.string.audio_recording))
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .addAction(0, getString(if (paused) R.string.audio_resume else R.string.audio_pause), action(ACTION_PAUSE))
            .addAction(0, getString(R.string.audio_stop), action(ACTION_STOP))
        if (paused) {
            b.setContentText(getString(R.string.audio_paused_at, AudioTime.format(elapsed)))
            b.setShowWhen(false)
        } else {
            // The system counts the time on; the notification is only rebuilt on changes.
            b.setContentText(getString(R.string.audio_recording))
            b.setUsesChronometer(true)
            b.setWhen(System.currentTimeMillis() - elapsed)
            b.setShowWhen(true)
        }
        return b.build()
    }

    private fun action(name: String): PendingIntent = PendingIntent.getService(
        this, name.hashCode(), Intent(this, RecordingService::class.java).setAction(name),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    companion object {
        /** The title the notification may show; null means it only says that it's recording. */
        internal fun shownTitle(title: String?, appLockOn: Boolean): String? = title.takeUnless { ReminderPrivacy.of(appLockOn).hidesText }

        private const val CHANNEL = "recording"
        private const val ID = 5101
        const val ACTION_PAUSE = "org.inkstead.app.audio.PAUSE"
        const val ACTION_STOP = "org.inkstead.app.audio.STOP"
    }
}
