// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import android.content.Context
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.withContext
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.sync.KeystoreSecrets

/** The app passwords for backups, encrypted with the Android Keystore, one per library id. */
class BackupPasswords(context: Context) : PasswordVault {
    private val secrets = KeystoreSecrets(context, PREFS, ALIAS)

    override fun password(libraryId: String): String? = secrets.get(KEY_PREFIX + libraryId)

    override fun setPassword(libraryId: String, password: String?) = secrets.set(KEY_PREFIX + libraryId, password)

    private companion object {
        const val PREFS = "backup_passwords"
        const val ALIAS = "inkstead.backup.passwords"
        const val KEY_PREFIX = "webdav-"
    }
}

/**
 * Scheduled backups (SYN-19): when the app comes to the foreground, and in a WorkManager job
 * while the tablet charges (and is on an unmetered network for a server; a folder needs none).
 * Both ask the core whether a backup is due; the core keeps the times.
 */
object BackupRunner {
    private const val WORK = "inkstead.backup.scheduled"

    // The foreground check and the job can meet in one process; the core would refuse the
    // second backup anyway, but there is no point in asking it.
    private val running = Mutex()

    /**
     * Starts, changes or stops the periodic job for [schedule]; null (nothing set up) stops it.
     * [folder]: backups go to a folder on the tablet, so no network is needed.
     */
    fun schedule(context: Context, schedule: BackupSchedule?, folder: Boolean = false) {
        val work = WorkManager.getInstance(context.applicationContext)
        if (schedule == null || schedule == BackupSchedule.Off) {
            work.cancelUniqueWork(WORK)
            return
        }
        // Twice a day is enough for "every day": the core says when one is due.
        val request = PeriodicWorkRequestBuilder<BackupWorker>(12, TimeUnit.HOURS)
            .setConstraints(constraints(folder))
            .build()
        work.enqueueUniquePeriodicWork(WORK, ExistingPeriodicWorkPolicy.UPDATE, request)
    }

    /** While charging, as the spec asks for nightly backups; on an unmetered network for a server. */
    internal fun constraints(folder: Boolean): Constraints =
        Constraints.Builder()
            .setRequiresCharging(true)
            .apply { if (!folder) setRequiredNetworkType(NetworkType.UNMETERED) }
            .build()

    /**
     * Makes a backup of the open library when one is due. Returns false when none was due, no
     * password is stored, or it failed (the core keeps the error for the Backup screen).
     */
    suspend fun runIfDue(context: Context, repository: InkRepository, updateSchedule: Boolean = false): Boolean =
        withContext(Dispatchers.IO) {
            val service = runCatching { BackupBridge.support?.service(repository.library) }.getOrNull() ?: return@withContext false
            if (updateSchedule) {
                // The open library may have changed since the job was set up (a join or a restore).
                val settings = runCatching { service.settings() }.getOrNull()
                schedule(context, settings?.takeIf { it.isSetUp }?.schedule, settings?.isFolder == true)
            }
            if (!running.tryLock()) return@withContext false
            try {
                if (!runCatching { service.due() }.getOrDefault(false)) return@withContext false
                val settings = runCatching { service.settings() }.getOrNull() ?: return@withContext false
                if (settings.isFolder) {
                    val staging = java.io.File(context.cacheDir, "backup-staging/make")
                    return@withContext runCatching { FolderBackup.backUp(service, SafTree(context), settings.folder, staging) }.isSuccess
                }
                val password = BackupPasswords(context).password(service.libraryId) ?: return@withContext false
                runCatching { service.backUpNow(password) }.isSuccess
            } finally {
                running.unlock()
            }
        }
}

/** The periodic job: a backup of the open library when the core says one is due. */
class BackupWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val repository = withContext(Dispatchers.IO) { runCatching { InkRepository.shared(applicationContext) }.getOrNull() }
            ?: return Result.success()
        BackupRunner.runIfDue(applicationContext, repository)
        // A failed backup is not retried here: the core waits an hour after a failure, and the
        // next run or the next time the app opens tries again.
        return Result.success()
    }
}
