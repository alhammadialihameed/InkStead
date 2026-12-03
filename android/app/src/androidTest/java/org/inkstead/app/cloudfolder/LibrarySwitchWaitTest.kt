// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.cloudfolder

import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * A library switch waits while the library is held, and Cancel while it waits switches nothing (R28-2). Once it holds
 * the library, a switch finishes even when its caller is cancelled.
 */
@RunWith(AndroidJUnit4::class)
class LibrarySwitchWaitTest {
    @Test
    fun cancelWhileWaitingSwitchesNothing() = runBlocking {
        val hold = CompletableDeferred<Unit>()
        val first = launch(Dispatchers.Default) { CloudFolderSync.whileNoRun { hold.await() } }
        delay(200)
        var switched = false
        val second = launch(Dispatchers.Default) { CloudFolderSync.whileNoRun { switched = true } }
        delay(200)
        assertTrue("it says it waits", CloudFolderSync.waitingForRun)
        second.cancelAndJoin()
        assertFalse(switched)
        assertFalse(CloudFolderSync.waitingForRun)
        hold.complete(Unit)
        first.join()
    }

    @Test
    fun aSwitchThatHoldsTheLibraryFinishes() = runBlocking {
        val inside = CompletableDeferred<Unit>()
        val go = CompletableDeferred<Unit>()
        var finished = false
        val job = launch(Dispatchers.Default) {
            CloudFolderSync.whileNoRun {
                inside.complete(Unit)
                go.await()
                finished = true
            }
        }
        inside.await()
        job.cancel()
        go.complete(Unit)
        job.join()
        assertTrue(finished)
    }

    @Test
    fun aSwitchGivesUpAfterItsWaitAndSwitchesNothing() = runBlocking {
        val hold = CompletableDeferred<Unit>()
        val first = launch(Dispatchers.Default) { CloudFolderSync.whileNoRun { hold.await() } }
        delay(200)
        var switched = false
        val result = runCatching { CloudFolderSync.whileNoRun(300) { switched = true } }
        assertTrue(result.exceptionOrNull() is MirrorBusy)
        assertFalse(switched)
        hold.complete(Unit)
        first.join()
    }
}
