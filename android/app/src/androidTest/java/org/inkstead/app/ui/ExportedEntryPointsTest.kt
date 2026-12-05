// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.Intent
import android.net.Uri
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.runBlocking
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.AppLockSettings
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.knowledge.KnowledgeRoutes
import org.inkstead.app.knowledge.OutsideOpen
import org.inkstead.app.knowledge.PendingLink
import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.tasks.ArrivedReminder
import org.inkstead.app.tasks.Reminders
import org.inkstead.app.workspace.WorkspaceWindow
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.concurrent.atomic.AtomicInteger

/**
 * What another app can ask for through the exported activities, in the real frame: a window's item waits for the app
 * lock, and a reminder's bar says only what the library says.
 */
@RunWith(AndroidJUnit4::class)
class ExportedEntryPointsTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val lock = AppLockController.of(InstrumentationRegistry.getInstrumentation().targetContext)
    private lateinit var before: AppLockSettings
    private var library: FlowLibrary? = null

    @Before
    fun keep() {
        before = lock.settings
        compose.runOnUiThread {
            ArrivedReminder.current = null
            ArrivedReminder.take(null)
            PendingLink.uri = null
        }
    }

    @After
    fun restore() {
        unlock()
        compose.runOnUiThread {
            lock.save(before)
            ArrivedReminder.current = null
            ArrivedReminder.take(null)
            PendingLink.uri = null
            OutsideOpen.afterLookup = {}
        }
        library?.delete()
    }

    private fun lockApp() = compose.runOnUiThread {
        lock.save(AppLockSettings(on = true, afterMinutes = 0))
        lock.left()
        lock.returned()
    }

    private fun unlock() = compose.runOnUiThread { runBlocking { lock.unlock { true } } }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun show(repository: InkRepository) {
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides repository) {
                InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
    }

    /** Gives a wrong open the time to happen. */
    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(1_500)
        compose.waitForIdle()
    }

    @Test
    fun aWindowsItemWaitsForTheAppLock() {
        val repository = InkRepository.inMemory()
        val path = compose.runOnUiThread { repository.library.createNote("", "Secret").path }
        compose.runOnUiThread { compose.activity.intent = Intent().putExtra(WorkspaceWindow.EXTRA_PATH, path) }
        lockApp()
        show(repository)
        settle()
        assertFalse("the note opened behind the lock", exists("markdownEditor"))
        unlock()
        compose.waitForTag("markdownEditor")
    }

    /** A library with one task, shown; the task as the core knows it. */
    private fun withATask(): TaskItem {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val lib = FlowLibrary("entry-points").also { library = it }
        File(lib.root, "Week.md").writeText("# Week\n\n- [ ] Hand in the report\n")
        show(lib.repository)
        var task: TaskItem? = null
        compose.waitOrSay("the task in the library") {
            task = KnowledgeBridge.library(lib.repository.library).tasks(TaskFilter()).firstOrNull { "Hand in" in it.text }
            task != null
        }
        return task!!
    }

    /** What another app can send to KnowledgeLinkActivity. */
    private fun send(id: String, path: String) = compose.runOnUiThread {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(KnowledgeRoutes.openLink(path)))
            .putExtra(Reminders.EXTRA_TASK, id)
            .putExtra(Reminders.EXTRA_TITLE, FORGED)
            .putExtra(Reminders.EXTRA_BODY, FORGED)
            .putExtra(Reminders.EXTRA_PATH, "$FORGED.md")
            .putExtra(Reminders.EXTRA_AT, 1_900_000_000_000L)
        PendingLink.take(intent)
        ArrivedReminder.take(intent)
    }

    private fun assertNothingForged() {
        assertEquals(0, compose.onAllNodesWithText(FORGED, substring = true).fetchSemanticsNodes().size)
    }

    @Test
    fun aRemindersBarSaysWhatTheLibrarySays() {
        val task = withATask()
        send(task.id, task.path)
        compose.waitForTag("arrivedReminder")
        val arrival = compose.runOnUiThread { ArrivedReminder.current!! }
        assertEquals("Hand in the report", arrival.title)
        assertEquals(task.path, arrival.path)
        assertEquals(0L, arrival.atMs)
        assertNothingForged()
        // In this test the app's own library doesn't have this task, so Done finds nothing to check off.
        compose.onNodeWithTag("arrivedDone").performClick()
        compose.waitForNoTag("arrivedReminder")
        val after = KnowledgeBridge.library(library!!.repository.library).tasks(TaskFilter(includeDone = true)).first { it.id == task.id }
        assertFalse(after.done)
    }

    @Test
    fun anUnknownTaskOpensTheItemWithoutABar() {
        val task = withATask()
        send("made-up", task.path)
        compose.waitForTag("markdownEditor")
        settle()
        assertFalse(exists("arrivedReminder"))
        assertNull(compose.runOnUiThread { ArrivedReminder.current })
        assertNothingForged()
    }

    @Test
    fun aReminderWaitsForTheAppLock() {
        val task = withATask()
        lockApp()
        send(task.id, task.path)
        settle()
        assertFalse(exists("markdownEditor"))
        assertFalse(exists("arrivedReminder"))
        unlock()
        compose.waitForTag("arrivedReminder")
        assertNothingForged()
    }

    /**
     * Holds the next opening after its lookups, locks the app, and lets it go on. Nothing that [shows] may appear until
     * the unlock. Then it opens, and only once.
     */
    private fun locksDuringTheLookup(shows: String, start: () -> Unit) {
        val hold = CompletableDeferred<Unit>()
        val reached = AtomicInteger()
        OutsideOpen.afterLookup = { if (reached.incrementAndGet() == 1) hold.await() }
        start()
        compose.waitOrSay("the lookup to finish") { reached.get() == 1 }
        lockApp()
        hold.complete(Unit)
        settle()
        assertFalse("$shows opened behind the lock", exists(shows))
        assertNull(compose.runOnUiThread { ArrivedReminder.current })
        val tries = reached.get()
        unlock()
        compose.waitForTag(shows)
        settle()
        assertEquals("it opens once", tries + 1, reached.get())
        assertEquals(1, compose.onAllNodesWithTag(shows).fetchSemanticsNodes().size)
        assertNull(compose.runOnUiThread { PendingLink.uri })
    }

    @Test
    fun aLinkWaitsWhenTheAppLocksDuringItsLookup() {
        val repository = InkRepository.inMemory()
        val path = compose.runOnUiThread { repository.library.createNote("", "Secret").path }
        show(repository)
        locksDuringTheLookup("markdownEditor") { compose.runOnUiThread { PendingLink.uri = KnowledgeRoutes.openLink(path) } }
    }

    @Test
    fun aWindowsItemWaitsWhenTheAppLocksDuringItsLookup() {
        val repository = InkRepository.inMemory()
        val path = compose.runOnUiThread { repository.library.createNote("", "Secret").path }
        compose.runOnUiThread { compose.activity.intent = Intent().putExtra(WorkspaceWindow.EXTRA_PATH, path) }
        locksDuringTheLookup("markdownEditor") { show(repository) }
    }

    @Test
    fun aReminderWaitsWhenTheAppLocksDuringItsLookup() {
        val task = withATask()
        locksDuringTheLookup("arrivedReminder") { send(task.id, task.path) }
        assertNothingForged()
    }

    @Test
    fun anImageWaitsWhenTheAppLocksDuringItsLookup() {
        val repository = withAnImage()
        show(repository)
        locksDuringTheLookup("imagePreview") { compose.runOnUiThread { PendingLink.uri = KnowledgeRoutes.openLink("Photo.png") } }
    }

    @Test
    fun aWindowsImageWaitsWhenTheAppLocksDuringItsLookup() {
        val repository = withAnImage()
        compose.runOnUiThread { compose.activity.intent = Intent().putExtra(WorkspaceWindow.EXTRA_PATH, "Photo.png") }
        locksDuringTheLookup("imagePreview") { show(repository) }
    }

    /** A library with one picture. Only the native core has files to show. */
    private fun withAnImage(): InkRepository {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val lib = FlowLibrary("entry-image").also { library = it }
        val picture = android.graphics.Bitmap.createBitmap(40, 40, android.graphics.Bitmap.Config.ARGB_8888)
        File(lib.root, "Photo.png").outputStream().use { picture.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it) }
        return lib.repository
    }

    private companion object {
        const val FORGED = "Forged by another app"
    }
}
