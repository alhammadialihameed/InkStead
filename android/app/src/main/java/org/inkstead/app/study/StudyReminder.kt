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
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import org.inkstead.app.MainActivity
import org.inkstead.app.R
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.StudyReminderTime
import java.time.ZoneId

/**
 * Settings › Study › Daily reminder (flow 8, LRN-05): one notification a day at the chosen time
 * that asks to study. One alarm stands for the next one; when it fires the notification shows
 * and the alarm for the day after is set. A restart, an update or a clock change sets it again
 * (ReminderClockReceiver). Exact when the system allows exact alarms, else within ten minutes.
 */
object StudyReminder {
    const val CHANNEL = "inkstead.study"
    private const val ACTION = "org.inkstead.app.study.REMINDER"
    private const val CODE = 0x5717
    private const val WINDOW_MS = 10 * 60 * 1000L

    /** Sets the alarm for [time], or cancels it for null (off). */
    fun schedule(context: Context, time: StudyReminderTime?, nowMs: Long = System.currentTimeMillis()) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val pending = firePending(context)
        alarms.cancel(pending)
        if (time == null) return
        val at = time.nextAfter(nowMs, ZoneId.systemDefault())
        runCatching {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            } else {
                alarms.setWindow(AlarmManager.RTC_WAKEUP, at, WINDOW_MS, pending)
            }
        }
    }

    /** Sets the alarm again from what this device stored (after a restart or a clock change). */
    fun reschedule(context: Context) {
        val stored = AppSettings.prefs(context).getString(AppSettings.KEY_REMINDER, null)
        schedule(context, StudyReminderTime.decode(stored))
    }

    /** Whether the app may post notifications (Android 13 and later ask for it). */
    fun canNotify(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    internal fun show(context: Context) {
        if (!canNotify(context)) return
        // In focus mode notifications wait; a study reminder then has no point.
        if (FocusMode.holding(context)) return
        ensureChannel(context)
        val open = PendingIntent.getActivity(
            context,
            CODE,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_kb_bell)
            .setContentTitle(context.getString(R.string.study_reminder_title))
            .setContentText(context.getString(R.string.study_reminder_body))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        runCatching { NotificationManagerCompat.from(context).notify(CODE, notification) }
    }

    private fun ensureChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL) != null) return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, context.getString(R.string.study_reminder_channel), NotificationManager.IMPORTANCE_DEFAULT),
        )
    }

    private fun firePending(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        CODE,
        Intent(context, StudyReminderReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    internal fun isOurs(intent: Intent): Boolean = intent.action == ACTION
}

/** The daily study reminder's alarm. Not exported: only our alarm reaches it. */
class StudyReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!StudyReminder.isOurs(intent)) return
        val app = context.applicationContext
        StudyReminder.show(app)
        // The next one, tomorrow: a minute on, so today's time is behind us.
        val stored = AppSettings.prefs(app).getString(AppSettings.KEY_REMINDER, null)
        StudyReminder.schedule(app, StudyReminderTime.decode(stored), System.currentTimeMillis() + 60_000L)
    }
}
