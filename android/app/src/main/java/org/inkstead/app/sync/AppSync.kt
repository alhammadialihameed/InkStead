// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.inkstead.app.backup.BackupRunner
import org.inkstead.app.editor.InkRepository

/**
 * Keeps sync running for the whole process, not for one activity (SYN-02, SYN-05).
 *
 * The library and its sync engine live in [InkRepository.shared], which outlives activities.
 * What used to follow the activity was the background/foreground signal: a language, theme or
 * rotation change recreates the activity, the old one stops (the core paused sync) and the new
 * one skipped its first resume, so sync stayed paused ("Offline", changes waiting) until the
 * app was restarted. Pairing switches to the synced language, so it hit right after pairing.
 *
 * Here the pause and resume follow [ProcessLifecycleOwner], which does not stop for a
 * configuration change, and the network monitor runs once per process. The UI only observes
 * the repository's state.
 */
object AppSync {
    private const val AUTO_LOCK_CHECK_MS = 30_000L

    /** Work that must not end with a composition: preparing and reopening the library. */
    val scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private var attached: InkRepository? = null
    private var monitor: NetworkMonitor? = null
    private val prepared = java.util.Collections.newSetFromMap(java.util.WeakHashMap<InkRepository, Boolean>())

    /**
     * Ties [repository] to the process lifecycle and the network monitor. Safe to call more
     * than once and from any thread; the work happens on the main thread.
     */
    fun attach(context: Context, repository: InkRepository) {
        val app = context.applicationContext
        if (Looper.myLooper() != Looper.getMainLooper()) {
            Handler(Looper.getMainLooper()).post { attach(app, repository) }
            return
        }
        if (attached === repository) return
        attached = repository
        ProcessLifecycleOwner.get().lifecycle.addObserver(Foreground(app, repository))
        monitor?.stop()
        monitor = NetworkMonitor(app) { online -> repository.setOnline(online) }.also { it.start() }
        // M8: a library in a cloud folder is mirrored while the app runs.
        org.inkstead.app.cloudfolder.CloudFolderSync.attach(app, repository)
    }

    /**
     * Purges the trash and brings the index up to date once per process (and library), not
     * again for every recreated activity. Main thread.
     */
    fun prepareOnce(repository: InkRepository, context: Context? = null) {
        if (!prepared.add(repository)) return
        scope.launch {
            // Debug builds: the notebook the background queue of search is checked with.
            if (org.inkstead.app.search.HandwritingDemo.requested) {
                val seeded = context != null && runCatching { repository.io { org.inkstead.app.search.StoreSeed.seed(context, this) } }
                    .onFailure { android.util.Log.w("StoreSeed", "seed failed", it) }.getOrDefault(false)
                if (!seeded) runCatching { repository.io { org.inkstead.app.search.HandwritingDemo.seed(this) } }
            }
            // Debug builds: the performance notebook (docs/perf/measuring.md).
            if (org.inkstead.app.perf.PerfDemo.requested) {
                runCatching { repository.io { org.inkstead.app.perf.PerfDemo.seed(this, context) } }
            }
            repository.prepare(firstTime = true)
            // Recordings a crash or a killed app cut off are finished now, once per process (AUD-01).
            runCatching {
                repository.io {
                    org.inkstead.app.audio.AudioBridge.support?.library(this)?.let { org.inkstead.app.audio.AudioRecorder.repair(it) }
                }
            }
            // M5: the same for voice notes, then the transcription queue starts (AUD-07, AUD-08).
            val speech = runCatching {
                repository.io {
                    org.inkstead.app.speech.SpeechBridge.support?.library(this)?.also { lib ->
                        if (!org.inkstead.app.speech.VoiceNoteRecorder.isRecording) runCatching { lib.repairVoiceNotes() }
                    }
                }
            }.getOrNull()
            if (speech != null && context != null) org.inkstead.app.speech.SpeechQueue.attach(context, speech)
        }
    }

    /**
     * A library was just joined or recovered: start talking to the other devices now, without
     * waiting for a retry or a restart.
     */
    fun libraryOpened(repository: InkRepository) {
        repository.syncNow()
    }

    /** The app (not an activity) went to the background or came back. */
    private class Foreground(private val app: Context, private val repository: InkRepository) : DefaultLifecycleObserver {
        // The first start is the app opening; the library starts syncing when it opens.
        private var started = false

        // M8: asks the core every 30 seconds in front whether encrypted notes should lock (SYN-23).
        private var autoLock: kotlinx.coroutines.Job? = null

        override fun onStart(owner: LifecycleOwner) {
            // Flow 11: each time the app comes to the front, one more contextual tip may show.
            org.inkstead.app.ui.TipSession.app.newOpen()
            if (started) {
                repository.resume()
                scope.launch { repository.prepare(firstTime = false) }
            }
            started = true
            // M8: a library in a cloud folder is mirrored now and every minute in front.
            org.inkstead.app.cloudfolder.CloudFolderSync.foreground()
            // M8: a scheduled backup that is due runs now (SYN-19), also when the app opens.
            scope.launch { runCatching { BackupRunner.runIfDue(app, repository, updateSchedule = true) } }
            // Y6: "Tell me when sync stops" checks once a day, also while the app is closed.
            runCatching { org.inkstead.app.ui.sync.SyncStopWork.schedule(app) }
            autoLock?.cancel()
            autoLock = org.inkstead.app.encryption.EncryptionModels.of(repository)?.let { model ->
                scope.launch {
                    while (true) {
                        model.lockIfIdle(inBackground = false)
                        kotlinx.coroutines.delay(AUTO_LOCK_CHECK_MS)
                    }
                }
            }
        }

        override fun onStop(owner: LifecycleOwner) {
            repository.pause()
            org.inkstead.app.cloudfolder.CloudFolderSync.background()
            autoLock?.cancel()
            autoLock = null
            // "When you leave Inkstead" locks now; the other choices count from the last use.
            org.inkstead.app.encryption.EncryptionModels.of(repository)?.let { model ->
                scope.launch { model.lockIfIdle(inBackground = true) }
            }
        }
    }
}
