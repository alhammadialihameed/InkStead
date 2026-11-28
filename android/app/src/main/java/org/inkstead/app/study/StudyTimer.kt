// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.inkstead.app.MainActivity
import org.inkstead.app.R
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.tasks.Reminders
import org.inkstead.inkdesign.InkSystemColors

/*
 * The study timer (LRN-09) on Android. The timer itself lives in the core, as times in the synced
 * study state, so it runs on with the app closed and a timer started on another device shows
 * here too. This side keeps the state for the screens, shows the countdown as an ongoing
 * notification, sets an exact alarm for the end, and settles phases that ended while the app
 * was away.
 */

/**
 * The timer's and focus mode's settings. They are the library's synced settings, under the keys
 * the core uses (`study.timer.*`, `study.focus.*`); only the timer's corner is this device's.
 */
object TimerPrefs {
    const val FOCUS_MIN = "study.timer.focus"
    const val SHORT_MIN = "study.timer.shortBreak"
    const val LONG_MIN = "study.timer.longBreak"
    const val LONG_EVERY = "study.timer.longEvery"
    const val AUTO_CONTINUE = "study.timer.autoContinue"
    const val DAILY_LINE = "study.timer.dailyNote"
    const val END_SOUND = "study.timer.sound"
    const val FOCUS_WITH_TIMER = "study.focus.withTimer"
    const val FOCUS_DND = "study.focus.doNotDisturb"
    const val FOCUS_PIN = "study.focus.pinning"
    private const val FILE = "study"
    private const val CORNER = "timerCorner"

    private val defaults = mapOf(END_SOUND to true)

    private fun repository(): InkRepository? = InkRepository.sharedOrNull()

    /** Booleans are JSON `true`/`false`; the sound is `"on"` or `"off"`. */
    fun get(context: Context, key: String): Boolean {
        val raw = repository()?.setting(key)?.trim() ?: return defaults[key] ?: false
        return when (raw) {
            "true", "\"on\"" -> true
            "false", "\"off\"" -> false
            else -> defaults[key] ?: false
        }
    }

    fun set(context: Context, key: String, value: Boolean) {
        val json = if (key == END_SOUND) (if (value) "\"on\"" else "\"off\"") else value.toString()
        repository()?.setSetting(key, json)
    }

    fun minutes(key: String, default: Int): Int = repository()?.setting(key)?.trim()?.toIntOrNull() ?: default

    fun setMinutes(key: String, value: Int) {
        repository()?.setSetting(key, value.toString())
    }

    /** 0 top start, 1 top end, 2 bottom start, 3 bottom end (the default: clear of the title bars). */
    fun corner(context: Context): Int = context.getSharedPreferences(FILE, Context.MODE_PRIVATE).getInt(CORNER, 3)

    fun setCorner(context: Context, corner: Int) =
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit { putInt(CORNER, corner) }
}

object StudyTimer {
    var state by mutableStateOf(TimerStateInfo())
        private set

    private var app: Context? = null
    private var repository: InkRepository? = null
    private val scope by lazy { CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate) }
    private val lock = Mutex()

    /** The library's timer from now on; also ends a focus mode a crash left behind. */
    fun attach(context: Context, repository: InkRepository) {
        app = context.applicationContext
        if (this.repository === repository) {
            refresh()
            return
        }
        this.repository = repository
        FocusMode.attach(context.applicationContext, repository)
        refresh()
    }

    /** Reads the timer again and settles a phase that ended (another device may have changed it). */
    fun refresh() {
        val context = app ?: return
        // Whoever settles a phase first (the app or the alarm) gives the end signal.
        run { now ->
            val (next, ended) = timerTick(now)
            if (ended != null) TimerSignals.showEnd(context, ended)
            next
        }
    }

    /** Starts `focus`, a break or the stopwatch for [subject]. */
    fun start(phase: String, subject: String) {
        app?.let { TimerSignals.askPermissionsOnce(it) }
        start(phase, subject, focus = app?.let { TimerPrefs.get(it, TimerPrefs.FOCUS_WITH_TIMER) } == true && phase == "focus")
    }

    private fun start(phase: String, subject: String, focus: Boolean) = run { now ->
        val started = timerStart(phase, subject, now)
        if (focus) FocusMode.request(true)
        started
    }

    fun pause() = run { timerPause(it) }

    fun resume() = run { timerResume(it) }

    fun stop() = run { now ->
        timerStop(now)
        timer(now)
    }

    fun skip() = run { timerSkip(it) }

    private fun run(action: StudyLibrary.(Long) -> TimerStateInfo?) {
        val r = repository ?: return
        val context = app ?: return
        scope.launch {
            lock.withLock {
                val next = runCatching { r.studying { action(System.currentTimeMillis()) } }.getOrNull() ?: return@withLock
                state = next
                TimerSignals.update(context, next)
            }
        }
    }

    /** A phase ended while the app was closed; the receiver settled it. */
    internal fun settled(next: TimerStateInfo) {
        scope.launch { state = next }
    }

    /** Seconds left now, or elapsed for the stopwatch. */
    fun seconds(s: TimerStateInfo, nowMs: Long): Long = when {
        s.phase == "stopwatch" -> (if (s.paused) s.elapsedMs else s.elapsedMs + (nowMs - readAtMs(s))) / 1000
        s.paused -> s.remainingMs / 1000
        else -> ((s.endsAtMs - nowMs).coerceAtLeast(0) + 999) / 1000
    }

    // When the stopwatch was last read, so it counts up between reads.
    private var readAt = 0L
    private var readFor: TimerStateInfo? = null

    private fun readAtMs(s: TimerStateInfo): Long {
        if (readFor !== s) {
            readFor = s
            readAt = System.currentTimeMillis()
        }
        return readAt
    }

    /** "Biology" for `Courses/Biology.ink`. */
    fun subjectName(subject: String): String {
        val name = subject.substringAfterLast('/')
        for (ext in listOf(".ink", ".md", ".pdf", ".epub")) if (name.endsWith(ext)) return name.dropLast(ext.length)
        return name
    }

    fun phaseTitle(context: Context, phase: String): String = when (phase) {
        "focus" -> context.getString(R.string.timer_focus)
        "short-break" -> context.getString(R.string.timer_short_break)
        "long-break" -> context.getString(R.string.timer_long_break)
        "stopwatch" -> context.getString(R.string.timer_stopwatch)
        else -> ""
    }

    /** The line under the time: "Block 2 of 4 · Biology", or the break. */
    fun subtitle(context: Context, s: TimerStateInfo): String {
        if (s.phase != "focus") return phaseTitle(context, s.phase)
        val block = context.getString(R.string.timer_block_of, s.block, s.longEvery)
        val subject = subjectName(s.subject)
        return if (subject.isEmpty()) block else "$block · $subject"
    }
}

/**
 * The countdown notification and the end signal. The countdown is an ongoing notification with a
 * chronometer counting down to the end; the end is an exact alarm that settles the phase and
 * shows a notification with the alarm's sound, which Do Not Disturb lets through.
 */
object TimerSignals {
    const val CHANNEL_COUNTDOWN = "inkstead.timer"
    const val CHANNEL_END = "inkstead.timer.end"
    const val ACTION_END = "org.inkstead.app.timer.END"
    private const val ID_COUNTDOWN = 0x7100
    private const val ID_END = 0x7101

    fun update(context: Context, s: TimerStateInfo) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val end = endPending(context)
        alarms?.cancel(end)
        val manager = NotificationManagerCompat.from(context)
        if (!s.running) {
            manager.cancel(ID_COUNTDOWN)
            return
        }
        manager.cancel(ID_END)
        if (!s.paused && s.phase != "stopwatch" && s.endsAtMs > System.currentTimeMillis()) {
            val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms?.canScheduleExactAlarms() == true
            if (exact) {
                alarms?.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, s.endsAtMs, end)
            } else {
                // Without exact alarms Android may be up to a minute late (LRN-09 asks for exact ones).
                alarms?.setWindow(AlarmManager.RTC_WAKEUP, s.endsAtMs, 60_000L, end)
            }
        }
        if (!canNotify(context)) return
        ensureChannels(context)
        val builder = NotificationCompat.Builder(context, CHANNEL_COUNTDOWN)
            .setSmallIcon(R.drawable.ic_kb_timer)
            .setColor(InkSystemColors.liveUpdate(InkSystemColors.isDark(context)).accentArgb)
            .setContentTitle(StudyTimer.phaseTitle(context, s.phase))
            .setContentText(if (s.paused) context.getString(R.string.timer_paused) else StudyTimer.subtitle(context, s))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_STOPWATCH)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(openApp(context))
        when {
            s.paused -> builder.setShowWhen(false)
            s.phase == "stopwatch" -> builder.setUsesChronometer(true).setWhen(System.currentTimeMillis() - s.elapsedMs)
            // Gone at the end, so it never counts on below zero while the end signal waits.
            else -> builder.setUsesChronometer(true).setChronometerCountDown(true).setWhen(s.endsAtMs)
                .setTimeoutAfter((s.endsAtMs - System.currentTimeMillis()).coerceAtLeast(1000))
        }
        if (s.phase != "stopwatch" && s.durationMs > 0) {
            val left = if (s.paused) s.remainingMs else (s.endsAtMs - System.currentTimeMillis()).coerceAtLeast(0)
            builder.setProgress(1000, (1000 * (s.durationMs - left) / s.durationMs).toInt(), false)
        }
        org.inkstead.app.notify.PostNotification.post(context, ID_COUNTDOWN, builder.build())
    }

    /** The end of a block or a break, with sound unless turned off. */
    fun showEnd(context: Context, ended: String) {
        NotificationManagerCompat.from(context).cancel(ID_COUNTDOWN)
        if (!canNotify(context)) return
        ensureChannels(context)
        val focus = ended == "focus"
        val notification = NotificationCompat.Builder(context, CHANNEL_END)
            .setSmallIcon(R.drawable.ic_kb_timer)
            .setContentTitle(context.getString(if (focus) R.string.timer_block_done else R.string.timer_break_over))
            .setContentText(context.getString(if (focus) R.string.timer_time_for_break else R.string.timer_ready_next))
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setSilent(!TimerPrefs.get(context, TimerPrefs.END_SOUND))
            .setAutoCancel(true)
            .setContentIntent(openApp(context))
            .build()
        org.inkstead.app.notify.PostNotification.post(context, ID_END, notification)
    }

    private fun canNotify(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun ensureChannels(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL_COUNTDOWN) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_COUNTDOWN, context.getString(R.string.timer_channel_countdown), NotificationManager.IMPORTANCE_LOW).apply {
                    setShowBadge(false)
                },
            )
        }
        if (manager.getNotificationChannel(CHANNEL_END) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_END, context.getString(R.string.timer_channel_end), NotificationManager.IMPORTANCE_HIGH).apply {
                    // An alarm's sound: Do Not Disturb lets alarms through, also in focus mode.
                    setSound(
                        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
                        AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build(),
                    )
                },
            )
        }
    }

    private fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
        context,
        ID_COUNTDOWN,
        Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun endPending(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        ID_END,
        Intent(context, TimerReceiver::class.java).setAction(ACTION_END),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** The first timer asks for notifications and exact alarms, as the first reminder does. */
    fun askPermissionsOnce(context: Context) {
        val settings = org.inkstead.app.knowledge.KnowledgeSettings.forApp(context)
        if (!settings.bool(org.inkstead.app.knowledge.KnowledgeSettings.EXACT_ALARMS_ASKED)) Reminders.askPermissions = true
    }
}

/** The end of a block or break, also with the app closed. Not exported: only our alarm reaches it. */
class TimerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != TimerSignals.ACTION_END) return
        val app = context.applicationContext
        val pending = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val repository = InkRepository.sharedOrNull() ?: InkRepository.shared(app)
                val (next, ended) = StudyBridge.library(repository.library).timerTick(System.currentTimeMillis())
                if (ended != null) TimerSignals.showEnd(app, ended)
                // With auto-continue the next phase runs: its countdown and alarm follow.
                TimerSignals.update(app, next)
                StudyTimer.settled(next)
            } catch (e: Exception) {
                // The library could not be opened; the app settles the phase when it opens.
            } finally {
                pending.finish()
            }
        }
    }
}
