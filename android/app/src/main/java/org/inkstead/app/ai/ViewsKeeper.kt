// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import android.content.Context
import android.os.BatteryManager
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import org.inkstead.app.editor.InkRepository

/**
 * Which notes changed when (AUD-23 step 4); pure, so the JVM tests run it. A note is due once it
 * has been quiet for a minute. Views themselves and other files are left out.
 */
class ViewsSchedule {
    private val changed = LinkedHashMap<String, Long>()

    val pending: Int get() = synchronized(changed) { changed.size }

    fun noteChanged(path: String, atMs: Long) {
        val note = path.endsWith(".md") || path.endsWith(".md.age") || path.endsWith(".ink")
        if (!note || path.contains(".views/")) return
        synchronized(changed) { changed[path] = atMs }
    }

    /** The notes quiet long enough, with how long (ms); they leave the schedule. */
    fun due(nowMs: Long): List<Pair<String, Long>> = synchronized(changed) {
        val ready = changed.filter { nowMs - it.value >= QUIET_MS }.map { it.key to nowMs - it.value }.sortedBy { it.first }
        ready.forEach { changed.remove(it.first) }
        ready
    }

    companion object {
        const val QUIET_MS = 60_000L
    }
}

/**
 * "Keep views up to date" on Android: notes that change are remembered, and once one has been
 * quiet for a minute the core updates its out-of-date views in the background with its own rule
 * (the setting, the switch, long notes only while charging). Views are made on the device only.
 */
object ViewsKeeper {
    private val schedule = ViewsSchedule()
    private val worker = Executors.newSingleThreadScheduledExecutor { r -> Thread(r, "inkstead-views").apply { priority = Thread.MIN_PRIORITY } }

    @Volatile private var started = false

    fun attach(context: Context, repository: InkRepository) {
        val app = context.applicationContext
        repository.addDocumentListener { path -> if (path != null) schedule.noteChanged(path, System.currentTimeMillis()) }
        if (started) return
        started = true
        worker.scheduleWithFixedDelay({ tick(app) }, 15, 15, TimeUnit.SECONDS)
    }

    private fun tick(context: Context) {
        if (schedule.pending == 0) return
        val due = schedule.due(System.currentTimeMillis())
        if (due.isEmpty()) return
        val ai = AiBridge.shared() ?: return
        val charging = runCatching { context.getSystemService(BatteryManager::class.java).isCharging }.getOrDefault(false)
        for ((path, quiet) in due) {
            runCatching { ai.updateStaleViews(path, quiet, charging) }
        }
    }
}
