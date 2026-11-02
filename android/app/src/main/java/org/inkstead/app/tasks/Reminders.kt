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
 * The notification has Done and Later. Later moves the reminder an hour on.
 */
object Reminders {
    const val CHANNEL = "inkstead.reminders"
    const val MAX_SCHEDULED = 500
    private const val WORK = "inkstead.reminders.daily"
    private const val STATE = "reminders-state.json"
    private const val WINDOW_MS = 10 * 60 * 1000L
    const val LATER_MS = 60 * 60 * 1000L

    const val ACTION_FIRE = "org.inkstead.app.reminder.FIRE"
    const val ACTION_DONE = "org.inkstead.app.reminder.DONE"
    const val ACTION_LATER = "org.inkstead.app.reminder.LATER"
    const val EXTRA_ID = "id"
    const val EXTRA_TASK = "task"
    const val EXTRA_TITLE = "title"
    const val EXTRA_BODY = "body"
    const val EXTRA_PATH = "path"
    const val EXTRA_LINE = "line"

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

    /** Cancels the old alarms and sets one for each coming reminder. */
    suspend fun scheduleNow(context: Context) = lock.withLock {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return@withLock
        val stateFile = File(context.filesDir, STATE)
        val old = readState(stateFile)
        for (code in old) alarms.cancel(firePending(context, code, null))
        val settings = KnowledgeSettings.forApp(context)
        if (!settings.bool(KnowledgeSettings.REMIND_HERE)) {
            writeState(stateFile, emptyList())
            return@withLock
        }
        val repository = InkRepository.sharedOrNull() ?: InkRepository.shared(context)
        val now = System.currentTimeMillis()
        val due = runCatching { KnowledgeBridge.library(repository.library).reminders(now, MAX_SCHEDULED) }.getOrDefault(emptyList())
            .filter { it.fireAtMs > now - 60_000 }
            .take(MAX_SCHEDULED)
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
        writeState(stateFile, codes)
        WorkManager.getInstance(context).enqueueUniquePeriodicWork(
            WORK,
            ExistingPeriodicWorkPolicy.KEEP,
            PeriodicWorkRequestBuilder<ReminderWorker>(1, TimeUnit.DAYS).build(),
        )
    }

    /** A stable request code per reminder id. */
    internal fun requestCode(id: String): Int = id.hashCode() and 0x3FFFFFFF

    private fun firePending(context: Context, code: Int, r: Reminder?): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).setAction(ACTION_FIRE)
        if (r != null) {
            intent.putExtra(EXTRA_ID, r.id)
                .putExtra(EXTRA_TASK, r.taskId)
                .putExtra(EXTRA_TITLE, r.title)
                .putExtra(EXTRA_BODY, r.body)
                .putExtra(EXTRA_PATH, r.path)
                .putExtra(EXTRA_LINE, r.line)
        }
        return PendingIntent.getBroadcast(context, code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun readState(file: File): List<Int> = runCatching {
        val a = JSONObject(file.readText()).getJSONArray("codes")
        (0 until a.length()).map { a.getInt(it) }
    }.getOrDefault(emptyList())

    private fun writeState(file: File, codes: List<Int>) {
        runCatching {
            val tmp = File(file.parentFile, file.name + ".tmp")
            tmp.writeText(JSONObject().put("codes", JSONArray(codes)).toString())
            tmp.renameTo(file)
        }
    }

    /** Shows the notification for a reminder that fired; in focus mode it waits (LRN-10). */
    fun show(context: Context, intent: Intent) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        if (org.inkstead.app.study.FocusMode.holding(context)) {
            hold(context, intent)
            return
        }
        ensureChannel(context)
        val id = intent.getStringExtra(EXTRA_ID) ?: return
        val code = requestCode(id)
        val path = intent.getStringExtra(EXTRA_PATH).orEmpty()
        val line = intent.getIntExtra(EXTRA_LINE, -1).takeIf { it >= 0 }
        val open = PendingIntent.getActivity(
            context,
            code,
            Intent(context, KnowledgeLinkActivity::class.java)
                .setAction(Intent.ACTION_VIEW)
                .setData(Uri.parse(KnowledgeRoutes.openLink(path, line))),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        fun action(action: String) = PendingIntent.getBroadcast(
            context,
            code,
            Intent(context, ReminderReceiver::class.java).setAction(action).putExtras(intent),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_kb_bell)
            .setContentTitle(intent.getStringExtra(EXTRA_TITLE))
            .setContentText(intent.getStringExtra(EXTRA_BODY))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(open)
            .addAction(R.drawable.ic_check, context.getString(R.string.kb_task_done), action(ACTION_DONE))
            .addAction(R.drawable.ic_kb_clock, context.getString(R.string.kb_later), action(ACTION_LATER))
            .build()
        runCatching { NotificationManagerCompat.from(context).notify(code, notification) }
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
            show(context, intent)
        }
    }

    /** Done or Later from the notification. */
    suspend fun act(context: Context, intent: Intent) {
        val id = intent.getStringExtra(EXTRA_ID) ?: return
        val task = intent.getStringExtra(EXTRA_TASK) ?: return
        NotificationManagerCompat.from(context).cancel(requestCode(id))
        val repository = InkRepository.sharedOrNull() ?: InkRepository.shared(context)
        val library = KnowledgeBridge.library(repository.library)
        runCatching {
            when (intent.action) {
                ACTION_DONE -> library.setTaskDone(task, true)
                ACTION_LATER -> library.snoozeTask(task, System.currentTimeMillis() + LATER_MS)
            }
        }
        repository.changed()
        scheduleNow(context)
    }
}

/** Reminders that fire, and their Done and Later buttons. Not exported: only our alarms reach it. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        when (intent.action) {
            Reminders.ACTION_FIRE -> Reminders.show(app, intent)
            Reminders.ACTION_DONE, Reminders.ACTION_LATER -> {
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
                TextButton(onClick = {
                    exactDialog = false
                    done(context)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        runCatching {
                            context.startActivity(
                                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:" + context.packageName)),
                            )
                        }
                    }
                }) { Text(stringResource(R.string.kb_exact_allow)) }
            },
            dismissButton = {
                TextButton(onClick = {
                    exactDialog = false
                    done(context)
                }) { Text(stringResource(R.string.kb_not_now)) }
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
