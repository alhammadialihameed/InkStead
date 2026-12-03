// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** A save thread can tell whether anything may not be on disk yet: a save waiting or running, or one that failed. */
class SaveTrackingTest {
    @Test
    fun waitingRunningAndFailedSavesCountAsUnsaved() {
        val saves = ExecutorSaveScheduler()
        assertFalse(saves.unsaved())
        val hold = CountDownLatch(1)
        val started = CountDownLatch(1)
        saves.schedule("page", 0) {
            started.countDown()
            hold.await(2, TimeUnit.SECONDS)
            saves.saved("page", false)
        }
        assertTrue(started.await(2, TimeUnit.SECONDS))
        assertTrue("running", saves.unsaved())
        hold.countDown()
        saves.schedule("other", 10_000) {}
        assertTrue("waiting", saves.unsaved())
        saves.flush()
        val done = CountDownLatch(1)
        saves.schedule("mark", 0) { done.countDown() }
        assertTrue(done.await(2, TimeUnit.SECONDS))
        Thread.sleep(100)
        assertTrue("the last save of a page failed", saves.unsaved())
        saves.saved("page", true)
        assertFalse(saves.unsaved())
        saves.shutdown()
    }

    /** Any save thread, wherever it was made (a PDF's ink, an ink block), counts for the whole app. */
    @Test
    fun everySaveThreadCountsForTheApp() {
        val elsewhere = ExecutorSaveScheduler()
        try {
            elsewhere.saved("pdf-ink-page", false)
            assertTrue(ExecutorSaveScheduler.anyUnsaved())
            elsewhere.saved("pdf-ink-page", true)
            elsewhere.schedule("ink-block", 10_000) {}
            assertTrue(ExecutorSaveScheduler.anyUnsaved())
        } finally {
            elsewhere.saved("pdf-ink-page", true)
            elsewhere.shutdown()
        }
    }
}
