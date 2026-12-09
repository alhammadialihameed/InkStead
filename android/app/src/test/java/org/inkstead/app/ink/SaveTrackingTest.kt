// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.ScheduledThreadPoolExecutor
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

    /** A save that flush handed to the save thread counts as unsaved until it has run, with no gap. */
    @Test
    fun aFlushedSaveCountsUntilItHasRun() {
        val thread = java.util.concurrent.Executors.newSingleThreadScheduledExecutor()
        val saves = ExecutorSaveScheduler(thread)
        try {
            // The save thread is busy with something else, so the flushed save has to wait in its queue.
            val busy = CountDownLatch(1)
            thread.execute { busy.await(5, TimeUnit.SECONDS) }
            val ran = CountDownLatch(1)
            saves.schedule("page", 10_000) {
                saves.saved("page", true)
                ran.countDown()
            }
            saves.flush()
            assertTrue("queued after the flush", saves.unsaved())
            busy.countDown()
            assertTrue(ran.await(2, TimeUnit.SECONDS))
            Thread.sleep(100)
            assertFalse(saves.unsaved())
        } finally {
            saves.shutdown()
        }
    }

    /** A save that throws counts as failed, also for a saver that never reports its result. */
    @Test
    fun aSaveThatThrowsCountsAsUnsaved() {
        val saves = ExecutorSaveScheduler()
        try {
            val done = CountDownLatch(1)
            saves.schedule("block", 0) { throw IllegalStateException("can't write") }
            saves.schedule("after", 0) { done.countDown() }
            assertTrue(done.await(2, TimeUnit.SECONDS))
            Thread.sleep(100)
            assertTrue(saves.unsaved())
            saves.saved("block", true)
            assertFalse(saves.unsaved())
        } finally {
            saves.shutdown()
        }
    }

    @Test
    fun aRejectedFlushKeepsThePageUnsavedWithoutLeakingARunningSave() {
        val thread = object : ScheduledThreadPoolExecutor(1) {
            override fun execute(command: Runnable) {
                throw RejectedExecutionException("save thread stopped")
            }
        }
        val saves = ExecutorSaveScheduler(thread)
        try {
            saves.schedule("page", 60_000) { error("the rejected task must not run") }
            val failure = runCatching { saves.flush() }.exceptionOrNull()
            assertNull("the next scheduler must still be able to flush", failure)
            assertTrue("the rejected page did not save", saves.unsaved())
            saves.saved("page", true)
            assertFalse("a rejected task no longer counts as running", saves.unsaved())
        } finally {
            saves.shutdown()
        }
    }

    @Test
    fun shutdownKeepsTheSchedulerLockedWhileTheExecutorStops() {
        lateinit var saves: ExecutorSaveScheduler
        val thread = object : ScheduledThreadPoolExecutor(1) {
            override fun shutdown() {
                super.shutdown()
                assertTrue("scheduling must stay locked through shutdown", Thread.holdsLock(saves))
            }
        }
        saves = ExecutorSaveScheduler(thread)
        saves.shutdown()
    }

}
