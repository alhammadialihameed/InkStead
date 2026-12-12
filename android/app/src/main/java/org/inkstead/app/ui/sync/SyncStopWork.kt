// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.SyncTiming
import org.inkstead.app.ui.AppSettings
import java.util.concurrent.TimeUnit

/**
 * "Tell me when sync stops" while the app is closed too (flow 7, Ali 2026-11-27 Y6): a daily background check of the
 * same rule SyncStopWatcher applies in front (changes waiting for a day without a sync), told once per stop.
 */
object SyncStopWork {
    internal const val WORK = "inkstead.sync.stopCheck"

    /** Starts the daily check once; it reads the switch itself, so turning it off needs no change here. */
    fun schedule(context: Context) {
        val request = PeriodicWorkRequestBuilder<SyncStopWorker>(1, TimeUnit.DAYS).build()
        WorkManager.getInstance(context.applicationContext).enqueueUniquePeriodicWork(WORK, ExistingPeriodicWorkPolicy.KEEP, request)
    }
}

/** The daily job: posts the notice when sync has stopped with changes waiting and this stop was not told yet. */
class SyncStopWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val settings = AppSettings(AppSettings.prefs(applicationContext))
        if (!settings.syncStopAlert) return Result.success()
        val status = withContext(Dispatchers.IO) {
            runCatching { InkRepository.shared(applicationContext).library.syncStatus() }.getOrNull()
        } ?: return Result.success()
        if (!SyncTiming.stalled(status, System.currentTimeMillis())) return Result.success()
        if (settings.syncStopNotifiedFor == status.lastSyncedMs) return Result.success()
        if (SyncStopNotice.post(applicationContext, status.pending)) settings.syncStopNotifiedFor = status.lastSyncedMs
        return Result.success()
    }
}
