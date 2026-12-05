// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.KnowledgeLinkActivity
import org.inkstead.app.knowledge.KnowledgeRoutes
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.Reminder
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.TimeUnit

/**
 * Reminders for tasks (LRN-02): the core lists what is due; this schedules them with the alarm
 * manager, exact when the app may, else within a ten-minute window, and at most [MAX_SCHEDULED]
 * at a time. A daily job and the receiver (boot, clock and time zone changes) schedule again.
 * What is scheduled is kept in app-private storage, so old alarms can be cancelled.
 *
 * The notification has Done and Later (flow 9, Notify A1): Done checks the task off in its file;
 * Later turns the notification into its three choices (in 10 minutes, in 1 hour, tomorrow at
 * 9:00), and the one picked is written into the file. Reminders that never rang, because the
 * tablet was off, come as one "N missed reminders" summary (Notify A2). Tapping a reminder opens
 * the task, with the reminder's bar over it (Notify A4, [ArrivedReminder]).
 */
/**
 * What a reminder shows and offers while the app lock is on (UI-26): no task text where the lock
 * screen shows it (a public version without it), and no Done or Later that writes without
 * unlocking; tapping it opens the task after the unlock, as on HarmonyOS.
 */
object ReminderPrivacy {
    data class Policy(val hidesText: Boolean, val actions: Boolean)

    fun of(appLockOn: Boolean): Policy = Policy(hidesText = appLockOn, actions = !appLockOn)

    /** Whether the app lock is on: the setting, read without the app's screens. */
    fun appLockOn(context: Context): Boolean = org.inkstead.app.encryption.AppLockBridge.rules.parse(
        preferences(context).getString(org.inkstead.app.encryption.AppLockSettings.KEY, null),
    ).on

    /** Where the app lock's setting is kept (AppLockController). */
    internal fun preferences(context: Context): android.content.SharedPreferences =
        context.applicationContext.getSharedPreferences("inkstead-privacy", Context.MODE_PRIVATE)
}

object Reminders {
    const val CHANNEL = "inkstead.reminders"
    const val MAX_SCHEDULED = 500
    private const val WORK = "inkstead.reminders.daily"
    private const val STATE = "reminders-state.json"
    private const val WINDOW_MS = 10 * 60 * 1000L
    const val LATER_MS = 60 * 60 * 1000L
    private const val SUMMARY_ID = 0x3FFFFFFF + 1

    const val ACTION_FIRE = "org.inkstead.app.reminder.FIRE"
    const val ACTION_DONE = "org.inkstead.app.reminder.DONE"
    const val ACTION_LATER = "org.inkstead.app.reminder.LATER"
    const val ACTION_SNOOZE = "org.inkstead.app.reminder.SNOOZE"
    const val ACTION_ALL_LATER = "org.inkstead.app.reminder.ALL_LATER"
    const val EXTRA_ID = "id"
    const val EXTRA_TASK = "task"
    const val EXTRA_TITLE = "title"
    const val EXTRA_BODY = "body"
    const val EXTRA_PATH = "path"
    const val EXTRA_LINE = "line"
    const val EXTRA_AT = "at"
    const val EXTRA_LATER = "later"
    const val EXTRA_TASKS = "tasks"
    const val EXTRA_IDS = "ids"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val lock = Mutex()

    /** True while the first-reminder permission questions should show. */
    var askPermissions by mutableStateOf(false)

    /** A reminder was just set: asks for the permissions the first time, then schedules. */
    fun onReminderAdded(context: Context, repository: InkRepository) {
        val settings = KnowledgeSettings.forApp(context)
        if (!settings.bool(KnowledgeSettings.EXACT_ALARMS_ASKED)) askPermissions = true
        reschedule(context)
    }

    /** Schedules again in the background. */
    fun reschedule(context: Context) {
        val app = context.applicationContext
        scope.launch { runCatching { scheduleNow(app) } }
    }

    fun ensureChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL) != null) return
        val channel = NotificationChannel(CHANNEL, context.getString(R.string.kb_reminders_channel), NotificationManager.IMPORTANCE_HIGH).apply {
            description = context.getString(R.string.kb_reminders_channel_body)
        }
        manager.createNotificationChannel(channel)
    }

    /** True when reminders can ring: the app may post notifications (flow 9, Notify A3). */
    fun notificationsOn(context: Context): Boolean = NotificationManagerCompat.from(context).areNotificationsEnabled()

    /**
     * Shows the reminders that were due while nothing could ring them, cancels the old alarms and
     * sets one for each coming reminder.
     */
    suspend fun scheduleNow(context: Context) = lock.withLock {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return@withLock
        val stateFile = File(context.filesDir, STATE)
        val old = readState(stateFile)
        for (code in old.codes) alarms.cancel(firePending(context, code, null))
        val settings = KnowledgeSettings.forApp(context)
        val now = System.currentTimeMillis()
        if (!settings.bool(KnowledgeSettings.REMIND_HERE)) {
            writeState(stateFile, State(emptyList(), now, emptySet()))
            return@withLock
        }
        val repository = InkRepository.sharedOrNull() ?: InkRepository.shared(context)
        val library = KnowledgeBridge.library(repository.library)
        val since = if (old.lastRunMs > 0) minOf(old.lastRunMs, now) else now
        val listed = runCatching { library.reminders(since, MAX_SCHEDULED) }.getOrDefault(emptyList())
        val missed = MissedReminders.pick(listed, old.lastRunMs, now, old.shown + shownSince(context))
        val due = listed.filter { it.fireAtMs > now - MissedReminders.GRACE_MS }.take(MAX_SCHEDULED)
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()
        val codes = ArrayList<Int>()
        for (r in due) {
            val code = requestCode(r.id)
            val pending = firePending(context, code, r)
            val at = maxOf(r.fireAtMs, now + 1000)
            if (exact) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            } else {
                alarms.setWindow(AlarmManager.RTC_WAKEUP, at, WINDOW_MS, pending)
            }
            codes += code
        }
        // Reminders shown from now on count against the next run.
        writeState(stateFile, State(codes, now, emptySet()))
        clearShown(context)
        when (MissedReminders.kind(missed)) {
            MissedReminders.Kind.One -> show(context, intentOf(context, missed[0]))
            MissedReminders.Kind.Summary -> showMissed(context, missed)
            MissedReminders.Kind.None -> Unit
        }
        WorkManager.getInstance(context).enqueueUniquePeriodicWork(
            WORK,
            ExistingPeriodicWorkPolicy.KEEP,
            PeriodicWorkRequestBuilder<ReminderWorker>(1, TimeUnit.DAYS).build(),
        )
    }

    /** A stable request code per reminder id. */
    internal fun requestCode(id: String): Int = id.hashCode() and 0x3FFFFFFF

    private fun intentOf(context: Context, r: Reminder): Intent =
        Intent(context, ReminderReceiver::class.java).setAction(ACTION_FIRE)
            .putExtra(EXTRA_ID, r.id)
            .putExtra(EXTRA_TASK, r.taskId)
            .putExtra(EXTRA_TITLE, r.title)
            .putExtra(EXTRA_BODY, r.body)
            .putExtra(EXTRA_PATH, r.path)
            .putExtra(EXTRA_LINE, r.line)
            .putExtra(EXTRA_AT, r.fireAtMs)

    private fun firePending(context: Context, code: Int, r: Reminder?): PendingIntent {
        val intent = if (r != null) intentOf(context, r) else Intent(context, ReminderReceiver::class.java).setAction(ACTION_FIRE)
        return PendingIntent.getBroadcast(context, code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private class State(val codes: List<Int>, val lastRunMs: Long, val shown: Set<String>)

    private fun readState(file: File): State = runCatching {
        val o = JSONObject(file.readText())
        val a = o.getJSONArray("codes")
        State((0 until a.length()).map { a.getInt(it) }, o.optLong("lastRun"), emptySet())
    }.getOrDefault(State(emptyList(), 0L, emptySet()))

    private fun writeState(file: File, state: State) {
        runCatching {
            val tmp = File(file.parentFile, file.name + ".tmp")
            tmp.writeText(JSONObject().put("codes", JSONArray(state.codes)).put("lastRun", state.lastRunMs).toString())
            tmp.renameTo(file)
        }
    }

    private const val SHOWN = "reminders-shown.json"

    /** The reminders shown since the last scheduling run, so they don't count as missed. */
    @Synchronized
    private fun markShown(context: Context, id: String) {
        val file = File(context.filesDir, SHOWN)
        val a = runCatching { JSONArray(file.readText()) }.getOrDefault(JSONArray())
        a.put(id)
        runCatching { file.writeText(a.toString()) }
    }

    @Synchronized
    private fun shownSince(context: Context): Set<String> = runCatching {
        val a = JSONArray(File(context.filesDir, SHOWN).readText())
        (0 until a.length()).map { a.getString(it) }.toSet()
    }.getOrDefault(emptySet())

    @Synchronized
    private fun clearShown(context: Context) {
        File(context.filesDir, SHOWN).delete()
    }

    private fun canNotify(context: Context): Boolean =
        !(Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)

    /** Opens the task: its note or file at the line, with the reminder's bar (Notify A4). */
    private fun openPending(context: Context, code: Int, intent: Intent): PendingIntent {
        val path = intent.getStringExtra(EXTRA_PATH).orEmpty()
        val line = intent.getIntExtra(EXTRA_LINE, -1).takeIf { it >= 0 }
        val open = Intent(context, KnowledgeLinkActivity::class.java)
            .setAction(Intent.ACTION_VIEW)
            .setData(Uri.parse(KnowledgeRoutes.openLink(path, line)))
            // The activity is exported, so it takes only which reminder this is; the rest comes from the library.
            .putExtra(EXTRA_TASK, intent.getStringExtra(EXTRA_TASK))
            .putExtra(EXTRA_AT, intent.getLongExtra(EXTRA_AT, 0L))
        return PendingIntent.getActivity(context, code, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun actionPending(context: Context, code: Int, action: String, intent: Intent, later: TaskDates.Later? = null): PendingIntent {
        val i = Intent(context, ReminderReceiver::class.java).setAction(action).putExtras(intent)
        if (later != null) i.putExtra(EXTRA_LATER, later.name)
        // One request code per button, so the three Later choices keep their own extras.
        val sub = when (action) {
            ACTION_DONE -> 1
            ACTION_LATER -> 2
            else -> 3 + (later?.ordinal ?: 0)
        }
        return PendingIntent.getBroadcast(context, code * 8 + sub, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    /** Shows the notification for a reminder that fired; in focus mode it waits (LRN-10). */
    fun show(context: Context, intent: Intent) {
        if (!canNotify(context)) return
        if (org.inkstead.app.study.FocusMode.holding(context)) {
            hold(context, intent)
            return
        }
        ensureChannel(context)
        val id = intent.getStringExtra(EXTRA_ID) ?: return
        markShown(context, id)
        val code = requestCode(id)
        val builder = base(context, code, intent)
        if (ReminderPrivacy.of(ReminderPrivacy.appLockOn(context)).actions) {
            builder
                .addAction(R.drawable.ic_check, context.getString(R.string.kb_task_done), actionPending(context, code, ACTION_DONE, intent))
                .addAction(R.drawable.ic_kb_clock, context.getString(R.string.kb_later), actionPending(context, code, ACTION_LATER, intent))
        }
        val notification = builder.build()
        org.inkstead.app.notify.PostNotification.post(context, code, notification)
    }

    private fun base(context: Context, code: Int, intent: Intent): NotificationCompat.Builder =
        NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_kb_bell)
            .setContentTitle(intent.getStringExtra(EXTRA_TITLE))
            .setContentText(intent.getStringExtra(EXTRA_BODY))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(openPending(context, code, intent))
            .private(context)

    /** While the app lock is on, the lock screen shows "Reminder" only. */
    private fun NotificationCompat.Builder.private(context: Context): NotificationCompat.Builder {
        if (!ReminderPrivacy.of(ReminderPrivacy.appLockOn(context)).hidesText) return this
        val public = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_kb_bell)
            .setContentTitle(context.getString(R.string.applock_reminder_public))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .build()
        return setVisibility(NotificationCompat.VISIBILITY_PRIVATE).setPublicVersion(public)
    }

    /** Later (Notify A1): the same notification, now with its three choices, without ringing again. */
    private fun showLater(context: Context, intent: Intent) {
        if (!canNotify(context)) return
        val id = intent.getStringExtra(EXTRA_ID) ?: return
        val code = requestCode(id)
        val notification = base(context, code, intent)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .addAction(R.drawable.ic_kb_clock, context.getString(R.string.kb_in_10_minutes), actionPending(context, code, ACTION_SNOOZE, intent, TaskDates.Later.Minutes10))
            .addAction(R.drawable.ic_kb_clock, context.getString(R.string.kb_in_1_hour), actionPending(context, code, ACTION_SNOOZE, intent, TaskDates.Later.Hour1))
            .addAction(R.drawable.ic_kb_clock, context.getString(R.string.kb_tomorrow_9), actionPending(context, code, ACTION_SNOOZE, intent, TaskDates.Later.Tomorrow9))
            .build()
        org.inkstead.app.notify.PostNotification.post(context, code, notification)
    }

    /**
     * Several reminders that never rang (Notify A2): one notification, "3 missed reminders",
     * a line for each with its time, Open Tasks and "All later, 1 hour". Android shows no buttons
     * per line, so each is checked off from Tasks; one notification per reminder would bury the
     * summary (a group's summary is not shown once its members are).
     */
    private fun showMissed(context: Context, missed: List<Reminder>) {
        if (!canNotify(context)) return
        ensureChannel(context)
        missed.forEach { markShown(context, it.id) }
        val title = context.resources.getQuantityString(R.plurals.kb_missed_reminders, missed.size, missed.size)
        val body = context.getString(R.string.kb_missed_body)
        val style = NotificationCompat.InboxStyle().setBigContentTitle(title).setSummaryText(body)
        val zone = java.time.ZoneId.systemDefault()
        missed.take(6).forEach { r ->
            val at = java.time.Instant.ofEpochMilli(r.fireAtMs).atZone(zone).toLocalTime()
            style.addLine(r.title + " · " + TaskDates.clock(at))
        }
        val tasks = PendingIntent.getActivity(
            context,
            SUMMARY_ID,
            Intent(context, KnowledgeLinkActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse("inkstead://tasks")),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val allLater = PendingIntent.getBroadcast(
            context,
            SUMMARY_ID,
            Intent(context, ReminderReceiver::class.java).setAction(ACTION_ALL_LATER)
                .putExtra(EXTRA_TASKS, missed.map { it.taskId }.toTypedArray())
                .putExtra(EXTRA_IDS, missed.map { it.id }.toTypedArray()),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val summary = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_kb_bell)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(style)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(tasks)
            .addAction(R.drawable.ic_tasks, context.getString(R.string.kb_open_tasks), tasks)
            .apply {
                if (ReminderPrivacy.of(ReminderPrivacy.appLockOn(context)).actions) {
                    addAction(R.drawable.ic_kb_clock, context.getString(R.string.kb_all_later_hour), allLater)
                }
            }
            .private(context)
            .build()
        org.inkstead.app.notify.PostNotification.post(context, SUMMARY_ID, summary)
    }

    private const val HELD = "held-reminders.json"
    private val heldKeys = listOf(EXTRA_ID, EXTRA_TASK, EXTRA_TITLE, EXTRA_BODY, EXTRA_PATH)

    /** Keeps a reminder that fired in focus mode, to show when focus mode ends. */
    @Synchronized
    private fun hold(context: Context, intent: Intent) {
        val file = File(context.filesDir, HELD)
        val held = runCatching { JSONArray(file.readText()) }.getOrDefault(JSONArray())
        val item = JSONObject()
        for (key in heldKeys) item.put(key, intent.getStringExtra(key).orEmpty())
        item.put(EXTRA_LINE, intent.getIntExtra(EXTRA_LINE, -1))
        item.put(EXTRA_AT, intent.getLongExtra(EXTRA_AT, 0L))
        held.put(item)
        runCatching { file.writeText(held.toString()) }
    }

    /** Shows the reminders that waited for focus mode to end. */
    @Synchronized
    fun showHeld(context: Context) {
        val file = File(context.filesDir, HELD)
        if (!file.exists()) return
        val held = runCatching { JSONArray(file.readText()) }.getOrDefault(JSONArray())
        file.delete()
        for (i in 0 until held.length()) {
            val item = held.getJSONObject(i)
            val intent = Intent(context, ReminderReceiver::class.java).setAction(ACTION_FIRE)
            for (key in heldKeys) intent.putExtra(key, item.optString(key))
            intent.putExtra(EXTRA_LINE, item.optInt(EXTRA_LINE, -1))
            intent.putExtra(EXTRA_AT, item.optLong(EXTRA_AT, 0L))
            show(context, intent)
        }
    }

    /**
     * Checks a task off (Done, here or in the notification): in its file, or a handwritten task's
     * box on its page. Returns whether it was done.
     */
    suspend fun done(context: Context, task: String): Boolean {
        val repository = InkRepository.sharedOrNull() ?: InkRepository.shared(context)
        val ok = runCatching {
            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                NotebookTasks.complete(repository.library, KnowledgeBridge.library(repository.library), task)
            }
        }.isSuccess
        repository.changed()
        scheduleNow(context)
        return ok
    }

    /** Writes the new reminder time into the task's file (Later). */
    suspend fun snooze(context: Context, task: String, later: TaskDates.Later) {
        val at = TaskDates.laterTime(java.time.LocalDateTime.now(), later).atZone(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
        val repository = InkRepository.sharedOrNull() ?: InkRepository.shared(context)
        runCatching { KnowledgeBridge.library(repository.library).snoozeTask(task, at) }
        repository.changed()
        scheduleNow(context)
    }

    /** Moves the reminder to [atMs] ("Pick a date…" in the app, T7). */
    suspend fun snoozeAt(context: Context, task: String, atMs: Long) {
        val repository = InkRepository.sharedOrNull() ?: InkRepository.shared(context)
        runCatching { KnowledgeBridge.library(repository.library).snoozeTask(task, atMs) }
        repository.changed()
        scheduleNow(context)
    }

    /** Done, Later and its choices, and "All later" from the notifications. */
    suspend fun act(context: Context, intent: Intent) {
        // A Done or Later of a notification shown before the app lock was turned on writes
        // nothing while it is on: the notification stays, and tapping it opens the task.
        if (!ReminderPrivacy.of(ReminderPrivacy.appLockOn(context)).actions) return
        val manager = NotificationManagerCompat.from(context)
        when (intent.action) {
            ACTION_LATER -> showLater(context, intent)
            ACTION_ALL_LATER -> {
                manager.cancel(SUMMARY_ID)
                intent.getStringArrayExtra(EXTRA_IDS)?.forEach { manager.cancel(requestCode(it)) }
                val repository = InkRepository.sharedOrNull() ?: InkRepository.shared(context)
                val library = KnowledgeBridge.library(repository.library)
                val at = System.currentTimeMillis() + LATER_MS
                intent.getStringArrayExtra(EXTRA_TASKS)?.forEach { runCatching { library.snoozeTask(it, at) } }
                repository.changed()
                scheduleNow(context)
            }
            ACTION_DONE, ACTION_SNOOZE -> {
                val id = intent.getStringExtra(EXTRA_ID) ?: return
                val task = intent.getStringExtra(EXTRA_TASK) ?: return
                manager.cancel(requestCode(id))
                if (intent.action == ACTION_DONE) {
                    done(context, task)
                } else {
                    val later = runCatching { TaskDates.Later.valueOf(intent.getStringExtra(EXTRA_LATER).orEmpty()) }.getOrDefault(TaskDates.Later.Hour1)
                    snooze(context, task, later)
                }
            }
        }
    }
}

/** Reminders that fire, and their Done and Later buttons. Not exported: only our alarms reach it. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        when (intent.action) {
            Reminders.ACTION_FIRE -> Reminders.show(app, intent)
            Reminders.ACTION_DONE, Reminders.ACTION_LATER, Reminders.ACTION_SNOOZE, Reminders.ACTION_ALL_LATER -> {
                val pending = goAsync()
                CoroutineScope(Dispatchers.IO).launch {
                    try {
                        Reminders.act(app, intent)
                    } finally {
                        pending.finish()
                    }
                }
            }
        }
    }
}

/**
 * The system events that move the clock or drop alarms (a restart, an update, a time or time
 * zone change, the exact-alarm permission): reminders are scheduled again (LRN-02).
 */
class ReminderClockReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in CLOCK_ACTIONS) return
        val app = context.applicationContext
        val pending = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                runCatching { Reminders.scheduleNow(app) }
                runCatching { org.inkstead.app.study.StudyReminder.reschedule(app) }
            } finally {
                pending.finish()
            }
        }
    }

    private companion object {
        val CLOCK_ACTIONS = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED,
        )
    }
}

/** The daily pass that schedules the coming reminders again. */
class ReminderWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        runCatching { Reminders.scheduleNow(applicationContext) }
        return Result.success()
    }
}

/**
 * The questions at the first reminder: notifications (Android 13 and later), then exact alarms
 * (Android 12 and later), each once.
 */
@Composable
fun ReminderPermissionHost() {
    val context = LocalContext.current
    var exactDialog by androidx.compose.runtime.remember { mutableStateOf(false) }
    val notifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        exactDialog = needsExact(context)
        if (!exactDialog) done(context)
    }
    LaunchedEffect(Reminders.askPermissions) {
        if (!Reminders.askPermissions) return@LaunchedEffect
        Reminders.askPermissions = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            notifications.launch(Manifest.permission.POST_NOTIFICATIONS)
        } else {
            exactDialog = needsExact(context)
            if (!exactDialog) done(context)
        }
    }
    if (exactDialog) {
        InkAlertDialog(
            onDismissRequest = {
                exactDialog = false
                done(context)
            },
            title = { Text(stringResource(R.string.kb_exact_title)) },
            text = { Text(stringResource(R.string.kb_exact_body)) },
            confirmButton = {
                InkButton(stringResource(R.string.kb_exact_allow), {
                    exactDialog = false
                    done(context)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        runCatching {
                            context.startActivity(
                                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:" + context.packageName)),
                            )
                        }
                    }
                }, style = InkButtonStyle.Quiet)
            },
            dismissButton = {
                InkButton(stringResource(R.string.kb_not_now), {
                    exactDialog = false
                    done(context)
                }, style = InkButtonStyle.Quiet)
            },
        )
    }
}

private fun needsExact(context: Context): Boolean =
    Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
        context.getSystemService(AlarmManager::class.java)?.canScheduleExactAlarms() == false

private fun done(context: Context) {
    KnowledgeSettings.forApp(context).set(KnowledgeSettings.EXACT_ALARMS_ASKED, true)
    Reminders.reschedule(context)
}
