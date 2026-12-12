// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.app.KeyguardManager
import android.content.Intent
import android.os.ParcelFileDescriptor
import android.os.PowerManager
import android.os.SystemClock
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.runner.lifecycle.ActivityLifecycleCallback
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
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.SortOrder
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
import java.util.concurrent.atomic.AtomicInteger
import java.util.zip.ZipFile

/**
 * Exports and the app lock, with the real lock screen ([AppLockGate]), the real app frame and the real .zip. The export
 * is held right before it ends, so the test decides when it locks. The share sheet is replaced: nothing leaves the test.
 * The tests turn the screen off and on and press Home. They never set a PIN, pattern or password; only
 * [theDeviceIsLockedWhenTheExportEnds] turns on the lock screen without one (swipe), and puts the setting back.
 *
 * To run it on the code before the check, a throwaway copy needs only [ContentFragmentActivity] with its manifest. There,
 * the tests that lock before the export ends must fail because the files were shared.
 */
class ExportLockTest {
    /**
     * The v2 rule, because its coroutines run on the main thread, as in the app. With the first one a coroutine goes on
     * where its background work ended, so the app was drawn again, and a question closed, on a background thread.
     */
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

    /** Which of the files in one go is held, or fails. Select's Export makes several. */
    private var which = 1
    private val exported = AtomicInteger()

    /** What the replaced share sheet throws. */
    @Volatile
    private var shareThrows: RuntimeException? = null
    private val tried = AtomicInteger()

    /** As when the screen goes off or the device locks right before a tap arrives. */
    @Volatile
    private var deviceSaysNo = false

    /** The real export, held after its files are written and before it ends. */
    private inner class HeldExport(private val real: ExchangeSupport) : ExchangeSupport by real {
        override fun export(library: InkLibraryHandle, path: String, format: ExportFormat, destDir: String, dpi: Int, withHistory: Boolean): List<String> {
            val files = real.export(library, path, format, destDir, dpi, withHistory)
            if (exported.incrementAndGet() != which) return files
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
        // First, so putBack always has them.
        settings = lock.settings
        waitingBefore = waitingRoot.list().orEmpty().toSet()
        sharedBefore = sharedRoot.list().orEmpty().toSet()
        // Not skipped: without these the test proves nothing.
        assertTrue("needs the native core", CoreBridge.core.isNative)
        val real = ExchangeBridge.support
        assertTrue("needs the core's export", real != null)
        assertFalse(
            "This test needs a device without a screen lock: the system's own prompt would be on top",
            context.getSystemService(KeyguardManager::class.java).isDeviceSecure,
        )
        assertEquals("another export is waiting in this test app", emptySet<String>(), waitingBefore)
        unlock()
        onMain { lock.save(AppLockSettings(on = false)) }

        library = FlowLibrary("export-lock")
        File(library.root, "School/Physics").mkdirs()
        listOf("Outside.md", "School/Term.md", "School/Physics/Inside.md").forEach { File(library.root, it).writeText("# Note\n") }
        library.repository.library.createNotebookIn("School", "Lab")
        val ports = ExchangePorts(HeldExport(real!!), device = { deviceInUse(it) && !deviceSaysNo }) { _, files ->
            val onScreen = ActivityLifecycleMonitorRegistry.getInstance().getActivitiesInStage(Stage.RESUMED).isNotEmpty()
            if (lock.locked || !onScreen || !power.isInteractive || keyguard.isKeyguardLocked) sharedWhileClosed = true
            tried.incrementAndGet()
            shareThrows?.let { throw it }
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
        runCatching { screenOn() }
        if (lockScreenWasOff) runCatching { shell("locksettings set-disabled true") }
        locked.forEach { it.setWritable(true) }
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

    private val power = context.getSystemService(PowerManager::class.java)
    private val keyguard = context.getSystemService(KeyguardManager::class.java)

    /** Whether [lockScreenOn] turned on the lock screen, which was off, so it's turned off again. */
    private var lockScreenWasOff = false

    /**
     * The lock screen without a PIN, pattern or password (swipe), as on a device whose screen lock is "Swipe". Emulators
     * are often set up with it off, and then the device never locks. Without a credential the device stays not secure,
     * so the system's own prompt never comes up over the app lock.
     */
    private fun lockScreenOn() {
        if (shell("locksettings get-disabled").trim() != "true") return
        lockScreenWasOff = true
        shell("locksettings set-disabled false")
        assertFalse("only the lock screen, without a credential", keyguard.isDeviceSecure)
    }

    /** Folders that were made read-only, so files can't be moved out of them or deleted. */
    private val locked = ArrayList<File>()

    private fun readOnly(folder: File) {
        locked += folder
        assertTrue(folder.setWritable(false))
        assertFalse("the folder must really be read-only", runCatching { File(folder, "probe").createNewFile() }.getOrDefault(false))
    }

    private fun shell(command: String): String {
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        return ParcelFileDescriptor.AutoCloseInputStream(automation.executeShellCommand(command)).use { it.readBytes().decodeToString() }
    }

    private fun screenOff() {
        shell("input keyevent KEYCODE_SLEEP")
        compose.waitOrSay("the screen to turn off") { !power.isInteractive }
    }

    private fun screenOn() {
        shell("input keyevent KEYCODE_WAKEUP")
        shell("wm dismiss-keyguard")
        compose.waitOrSay("the device to be in use") { power.isInteractive && !keyguard.isKeyguardLocked }
    }

    private fun later() {
        compose.onNodeWithTag("waitingExportLater").performClick()
        compose.waitForNoTag("waitingExport")
    }

    private fun says(id: Int, question: String = "waitingExport") {
        val inQuestion = hasText(text(id)) and hasAnyAncestor(hasTestTag(question))
        compose.waitOrSay("\"${text(id)}\"") { compose.onAllNodes(inQuestion, useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
    }

    /** The folder of the one export that waits. */
    private fun waiting(): File = File(waitingRoot, newIn(waitingRoot, waitingBefore).single())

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
        compose.waitOrSay("the export to start", 30_000) { reached.count == 0L }
    }

    private fun lockOnReturn() = onMain { lock.save(AppLockSettings(on = true, afterMinutes = 0)) }

    private fun leave() {
        scenario.moveToState(Lifecycle.State.CREATED)
    }

    private fun comeBack() {
        scenario.moveToState(Lifecycle.State.RESUMED)
    }

    /**
     * As tapping Inkstead in the launcher or Recents after Home. ActivityScenario only brings its activity back from
     * the state it moved it to itself; behind the launcher it waits until it gives up.
     */
    private fun comeBackFromHome() {
        context.startActivity(
            Intent(context, ContentFragmentActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT),
        )
        comeBack()
    }

    private fun unlock() {
        val end = SystemClock.uptimeMillis() + 10_000
        while (lock.locked) {
            assertTrue("The app stays locked", SystemClock.uptimeMillis() < end)
            onMain { runBlocking { lock.unlock { true } } }
            letTimePass(100)
        }
    }

    /**
     * Gives something wrong the time to happen. The app's coroutines only run when the test lets them, so a bare sleep
     * would see nothing go wrong whatever the app does. Also with the window in the background.
     */
    private fun letTimePass(ms: Long) {
        val end = SystemClock.uptimeMillis() + ms
        while (SystemClock.uptimeMillis() < end) {
            compose.mainClock.advanceTimeByFrame()
            SystemClock.sleep(50)
        }
    }

    /** Lets the export end, and gives a wrong share or question the time to show. */
    private fun endExport() {
        goOn.countDown()
        letTimePass(2_500)
    }

    private fun newIn(root: File, before: Set<String>) = root.list().orEmpty().toSet() - before

    /**
     * Nothing opened or shows, and the files are only in private storage. With [onScreen] false the window is in the
     * background: there is nothing on screen to ask from, and Compose has nothing to look at.
     */
    private fun assertItWaits(onScreen: Boolean = true) {
        assertEquals("nothing may be shared", 0, shared.size)
        if (onScreen) assertFalse("nothing may be asked", exists("waitingExport"))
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
        assertItWaits(onScreen = false)
        comeBack()
        compose.waitForTag("appLockScreen")
        letTimePass(1_500)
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
        letTimePass(1_500)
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
        letTimePass(1_500)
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
        compose.waitOrSay("the export to start", 30_000) { reached.count == 0L }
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

    /** Paused, as right after Home or when the screen turns off: no lock is due yet, but the person may be leaving. */
    @Test
    fun theWindowIsOnlyPausedWhenTheExportEnds() {
        startLibraryExport()
        scenario.moveToState(Lifecycle.State.STARTED)
        endExport()
        assertEquals("nothing may be shared", 0, shared.size)
        assertEquals(emptySet<String>(), newIn(sharedRoot, sharedBefore))
        comeBack()
        assertAsks()
        shareIt()
    }

    /**
     * The export ends the moment Home reaches the window: its first pause lets it go on. The key command returns before
     * that, while the window is still in use, and an export that ends then rightly opens.
     */
    @Test
    fun thePersonPressedHomeWhenTheExportEnds() {
        startLibraryExport()
        val endsAtThePause = ActivityLifecycleCallback { _, stage -> if (stage == Stage.PAUSED) goOn.countDown() }
        onMain { ActivityLifecycleMonitorRegistry.getInstance().addLifecycleCallback(endsAtThePause) }
        try {
            shell("input keyevent KEYCODE_HOME")
            compose.waitOrSay("Home to pause the window") { goOn.count == 0L }
        } finally {
            onMain { ActivityLifecycleMonitorRegistry.getInstance().removeLifecycleCallback(endsAtThePause) }
        }
        letTimePass(3_000)
        assertTrue("the launcher must be in front", scenario.state != Lifecycle.State.RESUMED)
        assertEquals("nothing may be shared", 0, shared.size)
        comeBackFromHome()
        assertAsks()
        shareIt()
    }

    @Test
    fun theScreenIsOffWhenTheExportEnds() {
        startLibraryExport()
        screenOff()
        endExport()
        assertEquals("nothing may be shared", 0, shared.size)
        screenOn()
        comeBack()
        assertAsks()
        shareIt()
    }

    /** The device locks (its lock screen, without a PIN) before the export ends. */
    @Test
    fun theDeviceIsLockedWhenTheExportEnds() {
        lockScreenOn()
        startLibraryExport()
        screenOff()
        shell("input keyevent KEYCODE_WAKEUP")
        compose.waitOrSay("the screen to turn on") { power.isInteractive }
        letTimePass(1_000)
        assertTrue("This test needs a device with its lock screen on", keyguard.isKeyguardLocked)
        endExport()
        assertEquals("nothing may be shared", 0, shared.size)
        screenOn()
        comeBack()
        assertAsks()
        shareIt()
    }

    /** The share sheet can't open. The export is kept, nothing crashes or opens by itself, and a tap tries again. */
    @Test
    fun theShareSheetCantOpen() {
        shareThrows = IllegalArgumentException("no such root")
        startLibraryExport()
        endExport()
        compose.waitForTag("waitingExport")
        says(R.string.ex_waiting_not_opened)
        assertEquals(1, tried.get())
        assertEquals("it must be in private storage again", emptySet<String>(), newIn(sharedRoot, sharedBefore))
        compose.onNodeWithTag("waitingExportShare").performClick()
        compose.waitOrSay("the second try") { tried.get() == 2 }
        says(R.string.ex_waiting_not_opened)
        // Leaving and coming back doesn't open it by itself.
        leave()
        comeBack()
        compose.waitForTag("waitingExport")
        assertEquals(2, tried.get())
        shareThrows = null
        shareIt()
    }

    /** Neither sharing nor removing works. The notes can still be reached, and it's asked again later. */
    @Test
    fun whenNothingWorksTheNotesCanStillBeReached() {
        startLibraryExport()
        leave()
        endExport()
        comeBack()
        assertAsks()
        val folder = waiting()
        readOnly(folder)
        compose.onNodeWithTag("waitingExportShare").performClick()
        says(R.string.ex_waiting_not_opened)
        assertEquals(0, tried.get())
        readOnly(waitingRoot)
        compose.onNodeWithTag("waitingExportRemove").performClick()
        says(R.string.ex_waiting_not_removed)
        assertTrue("nothing may be gone", File(folder, "files").list().orEmpty().isNotEmpty())
        later()
        compose.onNodeWithTag("item-Term").performClick()
        compose.waitForTag("noteBack")
        assertFalse(exists("waitingExport"))
        // A rotation doesn't ask again. Coming back does.
        scenario.recreate()
        letTimePass(2_000)
        assertFalse("put off", exists("waitingExport"))
        leave()
        comeBack()
        assertAsks()
        locked.forEach { it.setWritable(true) }
        shareIt()
    }

    /** Back is the same as Later: nothing changes, and it's asked again after leaving. */
    @Test
    fun backPutsItOff() {
        startLibraryExport()
        leave()
        endExport()
        comeBack()
        assertAsks()
        shell("input keyevent KEYCODE_BACK")
        compose.waitForNoTag("waitingExport")
        assertEquals(1, newIn(waitingRoot, waitingBefore).size)
        leave()
        comeBack()
        assertAsks()
        shareIt()
    }

    /** A file of a finished export is missing, as after removing it stopped halfway. It may not be offered. */
    @Test
    fun aDamagedExportIsNeverOffered() {
        startLibraryExport()
        leave()
        endExport()
        File(waiting(), "files").listFiles()!!.single().delete()
        comeBack()
        assertSaysItDidNotFinish { newIn(waitingRoot, waitingBefore).size == 1 }
    }

    /** Two exports wait. Each question says when its export started, oldest first. */
    @Test
    fun theQuestionSaysWhichExportItIsAbout() {
        for (id in listOf("1000", "61000")) {
            File(waitingRoot, "$id/files").mkdirs()
            File(waitingRoot, "$id/files/Library.zip").writeText(id)
            File(waitingRoot, "$id/ready").writeText("${id.length} Library.zip")
        }
        leave()
        comeBack()
        val format = java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.MEDIUM, java.text.DateFormat.MEDIUM)
        for ((count, id) in listOf("1000", "61000").withIndex()) {
            val started = hasText(format.format(java.util.Date(id.toLong())), substring = true) and hasTestTag("exportStarted")
            compose.waitOrSay("the question about $id") { compose.onAllNodes(started, useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
            compose.onNodeWithTag("waitingExportShare").performClick()
            compose.waitOrSay("$id to be shared") { shared.size == count + 1 }
            assertEquals(id, shared[count].single().readText())
        }
        compose.waitForNoTag("waitingExport")
    }

    private fun startSelectExport() {
        compose.onNodeWithTag("selectButton").performClick()
        compose.waitForTag("selectionBar")
        for (name in listOf("Lab", "Term", "Physics")) compose.onNodeWithTag("item-$name").performScrollTo().performClick()
        compose.onNodeWithTag("selectExport").performClick()
    }

    private fun assertSelected() {
        val files = shared.single()
        assertEquals(setOf("Lab.pdf", "Term.pdf", "Physics.zip"), files.map { it.name }.toSet())
        for (pdf in files.filter { it.extension == "pdf" }) assertTrue("$pdf", pdf.readBytes().decodeToString(0, 5) == "%PDF-")
        val names = ZipFile(files.single { it.extension == "zip" }).use { zip -> zip.entries().asSequence().map { it.name }.toList() }
        assertTrue("no Inside.md in $names", names.any { it.endsWith("Physics/Inside.md") })
    }

    /** Select's Export of a notebook, a note and a folder, which locks before the last one ends. */
    @Test
    fun selectsExportWaitsToo() {
        which = 3
        startSelectExport()
        compose.waitOrSay("the last one to start", 30_000) { reached.count == 0L }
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
        assertFalse("shared while it was locked or off the screen", sharedWhileClosed)
        assertSelected()
    }

    @Test
    fun selectsExportOpensAtOnceWithNothingLocked() {
        hold = false
        startSelectExport()
        compose.waitOrSay("the share sheet to get the files", 30_000) { shared.size == 1 }
        assertSelected()
    }

    /** The second item fails, so nothing of the first one may be shared. */
    @Test
    fun selectsExportSharesNothingWhenOneItemFails() {
        which = 2
        hold = false
        fails = true
        startSelectExport()
        assertSaysItDidNotFinish { newIn(waitingRoot, waitingBefore).size == 1 }
    }

    /** Select puts everything in one folder. Two items with the same name must both be there, with their own content. */
    @Test
    fun itemsWithTheSameNameDoNotReplaceEachOther() {
        val core = library.repository.library
        val export = ExchangeBridge.support!!
        for ((folder, inside) in listOf("One" to "First", "Two" to "Second and longer")) {
            File(library.root, "$folder/Same").mkdirs()
            File(library.root, "$folder/Same.md").writeText("# Same\n\n${"$inside ".repeat(50)}\n")
            File(library.root, "$folder/Same/$inside.md").writeText("# $inside\n")
            core.createNotebookIn(folder, "Same")
        }
        core.reindex()
        val dir = File(library.dir, "same").apply { mkdirs() }
        val notebooks = listOf("One", "Two").map { folder ->
            core.listFolder(folder, SortOrder.Default).single { it.kind == ItemKind.Notebook }.path
        }
        val jobs = listOf("One/Same.md", "Two/Same.md").map { it to ExportFormat.Pdf } + notebooks.map { it to ExportFormat.Pdf } +
            listOf("One/Same", "Two/Same").map { it to ExportFormat.Zip }
        val before = ArrayList<Pair<File, ByteArray>>()
        for ((path, format) in jobs) {
            val file = File(export.export(core, path, format, dir.absolutePath, 300, false).single())
            assertFalse("$path replaced ${file.name}", before.any { it.first == file })
            before.forEach { (old, bytes) -> assertTrue("$path changed ${old.name}", old.readBytes().contentEquals(bytes)) }
            before += file to file.readBytes()
        }
        assertEquals(jobs.size, before.map { it.first.canonicalPath }.toSet().size)
        assertFalse("two notes, so two texts", before[0].second.contentEquals(before[1].second))
        val zips = before.takeLast(2).map { (file, _) -> ZipFile(file).use { zip -> zip.entries().asSequence().map { it.name }.toList() } }
        assertTrue("${zips[0]}", zips[0].any { it.endsWith("First.md") } && zips[0].none { it.endsWith("longer.md") })
        assertTrue("${zips[1]}", zips[1].any { it.endsWith("longer.md") } && zips[1].none { it.endsWith("First.md") })
    }

    /** EX-7: a button can't do anything right now. It says so, changes nothing, opens nothing, and Later still works. */
    @Test
    fun aButtonThatCantDoAnythingNowSaysSo() {
        startLibraryExport()
        leave()
        endExport()
        comeBack()
        assertAsks()
        deviceSaysNo = true
        compose.onNodeWithTag("waitingExportShare").performClick()
        says(R.string.ex_export_not_now)
        compose.onNodeWithTag("waitingExportRemove").performClick()
        says(R.string.ex_export_not_now)
        later()
        assertEquals(0, tried.get())
        assertEquals("it must still be there", 1, newIn(waitingRoot, waitingBefore).size)
        assertEquals(emptySet<String>(), newIn(sharedRoot, sharedBefore))
        deviceSaysNo = false
        letTimePass(1_500)
        assertEquals("it never opens by itself", 0, tried.get())
        leave()
        comeBack()
        assertAsks()
        says(R.string.ex_waiting_text)
        shareIt()
    }

    /** EX-6 and EX-7: Done says before the tap what it removes, and removes nothing when it can't act now. */
    @Test
    fun doneSaysWhatItRemovesAndDoesNothingWhenItCant() {
        startLibraryExport()
        leave()
        endExport()
        File(waiting(), "files").listFiles()!!.single().delete()
        comeBack()
        compose.waitForTag("unfinishedExport")
        says(R.string.ex_export_unfinished, "unfinishedExport")
        deviceSaysNo = true
        compose.onNodeWithTag("unfinishedExportDone").performClick()
        says(R.string.ex_export_not_now, "unfinishedExport")
        assertEquals(1, newIn(waitingRoot, waitingBefore).size)
        deviceSaysNo = false
        assertSaysItDidNotFinish { newIn(waitingRoot, waitingBefore).size == 1 }
    }

    /** EX-6: it's whole again when Done is chosen, so it's kept and offered. */
    @Test
    fun doneKeepsAnExportThatIsWholeAfterAll() {
        startLibraryExport()
        leave()
        endExport()
        val list = File(waiting(), "ready")
        val kept = list.readText()
        list.writeText("")
        comeBack()
        compose.waitForTag("unfinishedExport")
        list.writeText(kept)
        compose.onNodeWithTag("unfinishedExportDone").performClick()
        compose.waitForNoTag("unfinishedExport")
        assertAsks()
        shareIt()
    }
}
