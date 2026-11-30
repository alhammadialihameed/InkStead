// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.app.KeyguardManager
import android.os.SystemClock
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.runner.lifecycle.ActivityLifecycleMonitorRegistry
import androidx.test.runner.lifecycle.Stage
import kotlinx.coroutines.runBlocking
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.AppLockGate
import org.inkstead.app.encryption.AppLockSettings
import org.inkstead.app.exchange.ExchangeBridge
import org.inkstead.app.exchange.ExchangeSupport
import org.inkstead.app.exchange.ExportFormat
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.knowledge.KnowledgeNav
import org.inkstead.app.testing.ContentFragmentActivity
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.io.File
import java.util.Collections
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.zip.ZipFile

/**
 * Exports and the app lock, with the real lock screen ([AppLockGate]), the real app frame and the real .zip. The export
 * is held right before it ends, so the test decides when it locks. The share sheet is replaced: nothing leaves the test.
 *
 * To run it on the code before the check, a throwaway copy needs only [ContentFragmentActivity] with its manifest. There,
 * the tests that lock before the export ends must fail because the files were shared.
 */
class ExportLockTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val lock get() = AppLockController.of(context)
    private val waitingRoot = File(context.noBackupFilesDir, "exports")
    private val sharedRoot = File(context.cacheDir, "export")

    private lateinit var library: FlowLibrary
    private lateinit var settings: AppLockSettings
    private lateinit var scenario: ActivityScenario<ContentFragmentActivity>
    private lateinit var waitingBefore: Set<String>
    private lateinit var sharedBefore: Set<String>

    /** Each time something was shared, and whether Inkstead was locked or off the screen then. */
    private val shared = Collections.synchronizedList(ArrayList<List<File>>())

    @Volatile
    private var sharedWhileClosed = false

    private val reached = CountDownLatch(1)
    private val goOn = CountDownLatch(1)

    @Volatile
    private var hold = true

    @Volatile
    private var fails = false

    /** The real export, held after its files are written and before it ends. */
    private inner class HeldExport(private val real: ExchangeSupport) : ExchangeSupport by real {
        override fun export(library: InkLibraryHandle, path: String, format: ExportFormat, destDir: String, dpi: Int, withHistory: Boolean): List<String> {
            val files = real.export(library, path, format, destDir, dpi, withHistory)
            if (hold) {
                reached.countDown()
                assertTrue(goOn.await(60, TimeUnit.SECONDS))
            }
            if (fails) throw IllegalStateException("disk full")
            return files
        }
    }

    /** Outside.md, School/Term.md and School/Physics/Inside.md, with School open. */
    @Before
    fun openSchool() {
        // Not skipped: without these the test proves nothing.
        assertTrue("needs the native core", CoreBridge.core.isNative)
        val real = ExchangeBridge.support
        assertTrue("needs the core's export", real != null)
        assertFalse(
            "This test needs a device without a screen lock: the system's own prompt would be on top",
            context.getSystemService(KeyguardManager::class.java).isDeviceSecure,
        )
        settings = lock.settings
        waitingBefore = waitingRoot.list().orEmpty().toSet()
        sharedBefore = sharedRoot.list().orEmpty().toSet()
        assertEquals("another export is waiting in this test app", emptySet<String>(), waitingBefore)
        unlock()
        onMain { lock.save(AppLockSettings(on = false)) }

        library = FlowLibrary("export-lock")
        File(library.root, "School/Physics").mkdirs()
        listOf("Outside.md", "School/Term.md", "School/Physics/Inside.md").forEach { File(library.root, it).writeText("# Note\n") }
        val ports = ExchangePorts(HeldExport(real!!)) { _, files ->
            val onScreen = ActivityLifecycleMonitorRegistry.getInstance().getActivitiesInStage(Stage.RESUMED).isNotEmpty()
            if (lock.locked || !onScreen) sharedWhileClosed = true
            shared += files
        }
        // As MainActivity does it: the frame, and the lock over it.
        ContentFragmentActivity.content = {
            CompositionLocalProvider(LocalInkRepository provides library.repository, LocalExchangePorts provides ports) {
                InksteadTheme {
                    AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) }
                    AppLockGate()
                }
            }
        }
        scenario = ActivityScenario.launch(ContentFragmentActivity::class.java)
        goToSchool()
    }

    @After
    fun putBack() {
        goOn.countDown()
        runCatching { unlock() }
        onMain { lock.save(settings) }
        if (::scenario.isInitialized) scenario.close()
        ContentFragmentActivity.content = {}
        // Only what this test made.
        (waitingRoot.list().orEmpty().toSet() - waitingBefore).forEach { File(waitingRoot, it).deleteRecursively() }
        (sharedRoot.list().orEmpty().toSet() - sharedBefore).forEach { File(sharedRoot, it).deleteRecursively() }
        if (::library.isInitialized) library.delete()
    }

    private fun onMain(block: () -> Unit) = InstrumentationRegistry.getInstrumentation().runOnMainSync(block)

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun goToSchool() {
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        compose.openAllNotes()
        onMain { KnowledgeNav.go(Place.Folder("School")) }
        compose.waitOrSay("School open, with Physics in it") { exists("item-Term") && exists("item-Physics") && !exists("item-Outside") }
    }

    /** "Export library as .zip" in the import sheet, from inside School. Returns once its files are written. */
    private fun startLibraryExport() {
        compose.onNodeWithTag("importButton").performClick()
        compose.waitForTag("exportLibrary")
        compose.onNodeWithTag("exportLibrary").performScrollTo().performClick()
        assertTrue("the export must have started", reached.await(30, TimeUnit.SECONDS))
    }

    private fun lockOnReturn() = onMain { lock.save(AppLockSettings(on = true, afterMinutes = 0)) }

    private fun leave() {
        scenario.moveToState(Lifecycle.State.CREATED)
    }

    private fun comeBack() {
        scenario.moveToState(Lifecycle.State.RESUMED)
    }

    private fun unlock() {
        val end = SystemClock.uptimeMillis() + 10_000
        while (lock.locked) {
            assertTrue("The app stays locked", SystemClock.uptimeMillis() < end)
            onMain { runBlocking { lock.unlock { true } } }
            SystemClock.sleep(100)
        }
    }

    /** Lets the export end, and gives a wrong share or question the time to show. */
    private fun endExport() {
        goOn.countDown()
        SystemClock.sleep(2_500)
    }

    private fun newIn(root: File, before: Set<String>) = root.list().orEmpty().toSet() - before

    /** Nothing opened or shows, and the files are only in private storage. */
    private fun assertItWaits() {
        assertEquals("nothing may be shared", 0, shared.size)
        assertFalse("nothing may be asked", exists("waitingExport"))
        assertEquals("nothing may be where other apps can be given it", emptySet<String>(), newIn(sharedRoot, sharedBefore))
        assertEquals("the export must be kept", 1, newIn(waitingRoot, waitingBefore).size)
    }

    private fun assertAsks() {
        compose.waitForTag("waitingExport")
        assertEquals("it never opens by itself", 0, shared.size)
        // Neither the library's name nor a note's.
        for (name in listOf(library.root.name, "Term", "Inside", "Outside", ".zip")) {
            val inQuestion = hasText(name, substring = true) and hasAnyAncestor(hasTestTag("waitingExport"))
            assertEquals(name, 0, compose.onAllNodes(inQuestion, useUnmergedTree = true).fetchSemanticsNodes().size)
        }
    }

    private fun shareIt() {
        compose.onNodeWithTag("waitingExportShare").performClick()
        compose.waitOrSay("the share sheet to get the files") { shared.size == 1 }
        compose.waitForNoTag("waitingExport")
        assertWholeLibrary()
        assertEquals("nothing may be left waiting", emptySet<String>(), newIn(waitingRoot, waitingBefore))
    }

    private fun assertWholeLibrary() {
        assertFalse("shared while it was locked or off the screen", sharedWhileClosed)
        val file = shared.single().single()
        val names = ZipFile(file).use { zip -> zip.entries().asSequence().map { it.name }.toList() }
        listOf("/Outside.md", "/School/Term.md", "/School/Physics/Inside.md").forEach { note ->
            assertTrue("no $note in $names", names.any { it.endsWith(note) })
        }
    }

    /** Unlocked it opens at once, as before, so the tests below don't pass because nothing is ever shared. */
    @Test
    fun withNothingLockedItOpensAtOnceAndOnce() {
        startLibraryExport()
        endExport()
        compose.waitOrSay("the share sheet to get the files") { shared.size == 1 }
        assertWholeLibrary()
        assertFalse(exists("waitingExport"))
        assertEquals(emptySet<String>(), newIn(waitingRoot, waitingBefore))
    }

    @Test
    fun itLocksRightBeforeTheExportEnds() {
        startLibraryExport()
        lockOnReturn()
        leave()
        comeBack()
        compose.waitForTag("appLockScreen")
        assertTrue(lock.locked)
        endExport()
        assertItWaits()
        unlock()
        assertAsks()
        shareIt()
    }

    /** The lock is due, but it isn't on: that happens when the window comes back. */
    @Test
    fun theLockIsDueWhenTheExportEnds() {
        startLibraryExport()
        lockOnReturn()
        leave()
        assertFalse("it must be due, not on", lock.locked)
        endExport()
        assertItWaits()
        comeBack()
        compose.waitForTag("appLockScreen")
        SystemClock.sleep(1_500)
        assertItWaits()
        unlock()
        assertAsks()
        shareIt()
    }

    /** It locks again while the question is open: it goes, and comes back after the unlock. */
    @Test
    fun itLocksWhileTheQuestionIsOpen() {
        startLibraryExport()
        lockOnReturn()
        leave()
        endExport()
        comeBack()
        unlock()
        assertAsks()
        leave()
        comeBack()
        compose.waitForTag("appLockScreen")
        compose.waitForNoTag("waitingExport")
        assertItWaits()
        unlock()
        assertAsks()
        shareIt()
    }

    @Test
    fun thePersonCanRemoveIt() {
        startLibraryExport()
        lockOnReturn()
        leave()
        endExport()
        comeBack()
        unlock()
        assertAsks()
        compose.onNodeWithTag("waitingExportRemove").performClick()
        compose.waitForNoTag("waitingExport")
        compose.waitOrSay("the copy to be removed") { newIn(waitingRoot, waitingBefore).isEmpty() }
        assertEquals(0, shared.size)
        assertEquals(emptySet<String>(), newIn(sharedRoot, sharedBefore))
        assertTrue("the notes stay", File(library.root, "School/Term.md").exists())
    }

    /** The screen that started it has gone, as after a rotation. The export still ends, and is asked about. */
    @Test
    fun theScreenIsMadeAgainWhileItExports() {
        startLibraryExport()
        scenario.recreate()
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        goToSchool()
        endExport()
        assertAsks()
        shareIt()
    }

    /** Made again after it ended, so only what is on disk is left. Locked, it shows nothing. */
    @Test
    fun itIsStillAskedAboutWhateverIsOpenAfterTheUnlock() {
        startLibraryExport()
        lockOnReturn()
        leave()
        endExport()
        comeBack()
        compose.waitForTag("appLockScreen")
        scenario.recreate()
        compose.waitForTag("appLockScreen")
        SystemClock.sleep(1_500)
        assertItWaits()
        // Not the library, so the question doesn't depend on that screen.
        onMain { KnowledgeNav.go(Place.Tasks) }
        unlock()
        assertAsks()
        shareIt()
    }

    /** As the system leaves it when it ends the app halfway: files, but no finished export. */
    @Test
    fun oneThatDidNotFinishIsReportedAfterTheUnlock() {
        lockOnReturn()
        leave()
        val half = File(waitingRoot, "1/files").apply { mkdirs() }
        File(half, "Library.zip").writeText("half")
        comeBack()
        compose.waitForTag("appLockScreen")
        SystemClock.sleep(1_500)
        assertFalse("nothing may show while it's locked", exists("unfinishedExport"))
        unlock()
        assertSaysItDidNotFinish { half.exists() }
    }

    /** It is said, and what is left of it goes only after that. */
    private fun assertSaysItDidNotFinish(isLeft: () -> Boolean) {
        compose.waitForTag("unfinishedExport")
        assertTrue("it stays until the person has seen it", isLeft())
        assertFalse(exists("waitingExport"))
        compose.onNodeWithTag("unfinishedExportDone").performClick()
        compose.waitForNoTag("unfinishedExport")
        assertEquals(emptySet<String>(), newIn(waitingRoot, waitingBefore))
        assertEquals(0, shared.size)
    }

    @Test
    fun oneThatFailsWhileLockedIsReportedAfterTheUnlock() {
        fails = true
        startLibraryExport()
        lockOnReturn()
        leave()
        endExport()
        assertEquals(0, shared.size)
        comeBack()
        compose.waitForTag("appLockScreen")
        assertFalse("nothing may show while it's locked", exists("unfinishedExport"))
        unlock()
        assertSaysItDidNotFinish { newIn(waitingRoot, waitingBefore).size == 1 }
    }

    /** The other ways in go through the same check. */
    @Test
    fun aFoldersOwnExportWaitsToo() {
        compose.onNodeWithTag("itemMore-Physics").performScrollTo().performClick()
        compose.waitForTag("export-Zip")
        compose.onNodeWithTag("export-Zip").performClick()
        assertTrue("the export must have started", reached.await(30, TimeUnit.SECONDS))
        lockOnReturn()
        leave()
        comeBack()
        compose.waitForTag("appLockScreen")
        endExport()
        assertItWaits()
        unlock()
        assertAsks()
        compose.onNodeWithTag("waitingExportShare").performClick()
        compose.waitOrSay("the share sheet to get the files") { shared.size == 1 }
        val names = ZipFile(shared.single().single()).use { zip -> zip.entries().asSequence().map { it.name }.toList() }
        assertTrue("no Inside.md in $names", names.any { it.endsWith("Physics/Inside.md") })
        assertFalse("more than Physics in $names", names.any { it.endsWith("Term.md") || it.endsWith("Outside.md") })
    }
}
