// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import java.nio.file.Files
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.Executor
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * An offline library must not re-read its status in a loop once the connecting window is over:
 * a delay of zero or less spun the main thread and froze the app (M4 test on Android).
 *
 * The repository's main thread is a queue this test runs itself, as the app's main thread runs
 * one: the core reports status changes from the sync thread, and run there at once they read the
 * clock before the test moved it and asked for a 15 s delay after the test had checked for none.
 */
class SyncStatusLoopTest {
    @Test
    fun offlineAfterTheConnectingWindowSchedulesNothing() {
        var now = 1_000_000L
        val delays = ArrayList<Long>()
        val main = ConcurrentLinkedQueue<Runnable>()
        fun runMain() {
            while (true) (main.poll() ?: break).run()
        }
        val dir = Files.createTempDirectory("loop").toFile()
        val repo = InkRepository(
            StubCore(), dir.absolutePath, null, { null }, Executor { main.add(it) },
            mainDelayed = { ms, _ -> delays += ms },
            clock = { now },
        )
        repo.library.enableSync("https://sync.example.org", "Test", "android")
        repo.library.setOnline(false)
        repo.resume()
        repo.refreshSync()
        runMain()
        // Inside the window the status is read again when the window ends.
        assertEquals(org.inkstead.app.library.SyncState.Offline, repo.library.syncStatus().state)
        assertEquals(true, delays.isNotEmpty() && delays.last() > 0)
        delays.clear()
        now += org.inkstead.app.library.SyncText.CONNECT_WINDOW_MS + 5_000
        repo.refreshSync()
        runMain()
        assertEquals(emptyList<Long>(), delays)
        dir.deleteRecursively()
    }
}
