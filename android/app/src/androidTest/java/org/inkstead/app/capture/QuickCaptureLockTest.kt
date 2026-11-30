// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.view.View
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.runBlocking
import org.inkstead.app.ai.AiBridge
import org.inkstead.app.ai.AiService
import org.inkstead.app.ai.AiSupport
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.AppLockSettings
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.library.LibraryItem
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.atomic.AtomicInteger

/**
 * The real quick capture, with the real app lock and the device's real lock: each on its own, both together, and one
 * that comes on while it is open. Another note holds [CANARY]. Neither its name nor its text may be found, by a
 * screen reader either. The AI side is a fake that only counts, so nothing real is asked or sent.
 *
 * The device's lock here is the one without a PIN. A PIN or fingerprint, and what other apps and the keyboard can
 * reach, are checked on a device (Before release).
 */
class QuickCaptureLockTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context: Context = instrumentation.targetContext
    private val lock get() = AppLockController.of(context)
    private val keyguard = context.getSystemService(KeyguardManager::class.java)
    private val settings = KnowledgeSettings.forApp(context)

    /** How often anything asked for the AI of a library. */
    private val aiAsked = AtomicInteger()
    private lateinit var appLockBefore: AppLockSettings
    private var overDeviceBefore = true
    private lateinit var canary: LibraryItem
    private lateinit var inboxBefore: Set<String>
    private var scenario: ActivityScenario<QuickCaptureActivity>? = null

    private val repository get() = InkRepository.shared(context)

    @Before
    fun anotherNoteHoldsTheCanary() {
        assertFalse("This test needs a device without a PIN, pattern or password", keyguard.isDeviceSecure)
        appLockBefore = lock.settings
        overDeviceBefore = settings.bool(KnowledgeSettings.CAPTURE_LOCK_SCREEN)
        AiBridge.testSupport = object : AiSupport {
            override fun service(library: InkLibraryHandle): AiService? {
                aiAsked.incrementAndGet()
                return null
            }
        }
        wake()
        unlockApp()
        instrumentation.runOnMainSync {
            lock.save(AppLockSettings(on = false))
            settings.set(KnowledgeSettings.CAPTURE_LOCK_SCREEN, true)
        }
        canary = repository.library.createNote("", "$CANARY ${System.nanoTime()}")
        repository.library.openNote(canary.path).apply {
            replace(0, text().length, "$CANARY in the text")
            save()
        }
        inboxBefore = captures()
    }

    @After
    fun putBack() {
        scenario?.close()
        wake()
        unlockApp()
        AiBridge.testSupport = null
        instrumentation.runOnMainSync {
            lock.save(appLockBefore)
            settings.set(KnowledgeSettings.CAPTURE_LOCK_SCREEN, overDeviceBefore)
        }
        // Only what this test made goes to the trash.
        runCatching { repository.library.trashItem(canary.path) }
        runCatching { captures() - inboxBefore }.getOrDefault(emptySet()).forEach { path -> runCatching { repository.library.trashItem(path) } }
        lockScreenOffBefore?.let { before ->
            shell("locksettings set-disabled $before")
            assertEquals("The emulator's lock setting must be put back", before, lockScreenOff())
        }
    }

    /** The emulator's "no screen lock" setting before this test changed it, or null when it didn't. */
    private var lockScreenOffBefore: Boolean? = null

    private fun lockScreenOff(): Boolean = shell("locksettings get-disabled").trim().toBooleanStrict()

    /**
     * The device's lock must be on. This changes that setting only when the run says that it may, for that emulator:
     * `-e mayChangeLockSetting true`. Otherwise the test fails.
     */
    private fun needDeviceLock() {
        if (!lockScreenOff()) return
        assertEquals("This run may not change the device's lock setting", "true", InstrumentationRegistry.getArguments().getString("mayChangeLockSetting"))
        lockScreenOffBefore = true
        shell("locksettings set-disabled false")
        assertFalse(lockScreenOff())
    }

    /** What is in the Inbox. Only a missing folder counts as empty; anything else that goes wrong fails the test. */
    private fun captures(): Set<String> {
        val root = repository.library.listFolder("", org.inkstead.app.library.SortOrder.Default)
        if (root.none { it.path == "Inbox" }) return emptySet()
        return repository.library.listFolder("Inbox", org.inkstead.app.library.SortOrder.Default).map { it.path }.toSet()
    }

    private fun shell(command: String): String =
        ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(command)).use { it.readBytes().decodeToString() }

    private fun waitFor(what: String, ms: Long = 10_000, condition: () -> Boolean) {
        val end = SystemClock.uptimeMillis() + ms
        while (!condition()) {
            assertTrue("waited for $what", SystemClock.uptimeMillis() < end)
            SystemClock.sleep(100)
        }
    }

    private fun wake() {
        shell("input keyevent KEYCODE_WAKEUP")
        shell("wm dismiss-keyguard")
        waitFor("the device to unlock") { !keyguard.isKeyguardLocked }
    }

    private fun lockDevice() {
        needDeviceLock()
        shell("input keyevent KEYCODE_SLEEP")
        waitFor("the device to lock") { keyguard.isKeyguardLocked }
        shell("input keyevent KEYCODE_WAKEUP")
        SystemClock.sleep(1_000)
        assertTrue("This device must lock for this test", keyguard.isKeyguardLocked)
    }

    /** Locks as leaving the app and coming back does. */
    private fun lockApp(quickCapture: Boolean = true) = instrumentation.runOnMainSync {
        lock.save(AppLockSettings(on = true, afterMinutes = 0, quickCapture = quickCapture))
        val window = "test"
        lock.returned(window = window)
        lock.left(window = window)
        lock.returned(window = window)
        // Only the lock is wanted, not a window in front.
        lock.closed(window = window)
        assertTrue(lock.isLockedNow())
    }

    private fun unlockApp() {
        instrumentation.runOnMainSync {
            lock.returned()
            runBlocking { lock.unlock { true } }
            lock.left()
        }
    }

    /** Only a screen without any Compose content counts as "not there"; any other error fails the test. */
    private fun exists(tag: String): Boolean = try {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    } catch (e: IllegalStateException) {
        if (e.message?.contains("No compose hierarchies") != true) throw e
        false
    }

    private fun start(kind: String) {
        scenario = ActivityScenario.launch(
            Intent(QuickCaptureActivity.intent(context, kind, "widget")),
        )
    }

    private fun gone() = scenario!!.state == Lifecycle.State.DESTROYED

    /** The limited text field, on the main thread. */
    private fun <T> onTextField(block: (LimitedEditText) -> T): T {
        var result: Result<T>? = null
        fun find(view: View): LimitedEditText? = when (view) {
            is LimitedEditText -> view
            is android.view.ViewGroup -> (0 until view.childCount).firstNotNullOfOrNull { find(view.getChildAt(it)) }
            else -> null
        }
        scenario!!.onActivity { activity -> result = runCatching { block(checkNotNull(find(activity.window.decorView)) { "no text field" }) } }
        return result!!.getOrThrow()
    }

    /** The only new note in the Inbox. */
    private fun newNote(): String = (captures() - inboxBefore).single()

    /** Everything a screen reader finds in the window in front. */
    private fun readable(): List<String> {
        val found = ArrayList<String>()
        fun read(node: AccessibilityNodeInfo?) {
            node ?: return
            listOf(node.text, node.contentDescription, node.stateDescriptionOrNull()).forEach { if (!it.isNullOrBlank()) found += it.toString() }
            for (i in 0 until node.childCount) read(node.getChild(i))
        }
        waitFor("a window to read") { instrumentation.uiAutomation.rootInActiveWindow != null }
        read(instrumentation.uiAutomation.rootInActiveWindow)
        return found
    }

    private fun AccessibilityNodeInfo.stateDescriptionOrNull(): CharSequence? =
        if (android.os.Build.VERSION.SDK_INT >= 30) stateDescription else null

    /** Only the limited page: none of the full editor, no way to other notes, and the AI was never asked. */
    private fun assertOnlyTheNewNote(tag: String) {
        waitFor("the limited capture") { exists(tag) }
        SystemClock.sleep(1_000)
        // These are in the full editor, and on main they are here too.
        for (full in listOf("more", "shareNotebook", "pageOverview", "capturePhoto")) assertFalse("$full must not be here", exists(full))
        assertEquals("nothing may ask the AI", 0, aiAsked.get())
        val texts = readable()
        assertTrue("something must be readable, or this proves nothing", texts.isNotEmpty())
        assertTrue("another note can be found: $texts", texts.none { CANARY in it })
    }

    private fun assertLimited(lockIt: () -> Unit) {
        for ((kind, tag) in listOf("notebook" to "limitedPage", "note" to "limitedText")) {
            wake()
            unlockApp()
            lockIt()
            // Only what this screen asks for counts.
            aiAsked.set(0)
            start(kind)
            assertOnlyTheNewNote(tag)
            scenario?.close()
        }
    }

    /** Without any lock it is the full editor, so the tests below can tell the two apart. */
    @Test
    fun withNothingLockedItIsTheFullEditor() {
        start("notebook")
        waitFor("the full editor") { exists("more") }
        assertFalse(exists("limitedPage"))
    }

    @Test
    fun onlyInksteadIsLocked() = assertLimited { lockApp() }

    @Test
    fun onlyTheDeviceIsLocked() = assertLimited { lockDevice() }

    @Test
    fun bothAreLocked() = assertLimited {
        lockApp()
        lockDevice()
    }

    /** Away long enough, but its lock screen hasn't come up. */
    @Test
    fun inksteadsLockIsDue() = assertLimited {
        instrumentation.runOnMainSync {
            lock.save(AppLockSettings(on = true, afterMinutes = 1))
            val window = "test"
            lock.returned(window = window)
            lock.left(nowMs = SystemClock.elapsedRealtime() - 61_000, window = window)
            assertFalse(lock.locked)
            assertTrue(lock.isLockedNow())
        }
    }

    /** The full editor doesn't come back over a lock, nor as the limited page, and what was written stays. */
    @Test
    fun theFullEditorClosesWhenItLocks() {
        start("notebook")
        waitFor("the full editor") { exists("more") }
        val made = captures() - inboxBefore
        assertEquals(1, made.size)
        lockDevice()
        waitFor("it to close or stay behind the lock") { gone() || scenario!!.state == Lifecycle.State.CREATED }
        assertFalse(exists("limitedPage"))
        wake()
        SystemClock.sleep(1_500)
        assertFalse(exists("limitedPage"))
        assertNotNull("its note is still there", repository.library.item(made.single()))
    }

    @Test
    fun theFullEditorIsHiddenAtOnceWhenInksteadLocks() {
        start("notebook")
        waitFor("the full editor") { exists("more") }
        instrumentation.runOnMainSync { lock.save(AppLockSettings(on = true, afterMinutes = 0)) }
        val made = captures() - inboxBefore
        assertEquals(1, made.size)
        var shownAtStart = true
        scenario!!.onActivity { activity ->
            activity.lifecycle.addObserver(
                androidx.lifecycle.LifecycleEventObserver { _, event ->
                    // Right after the activity's own onStart, so before Android shows it again.
                    if (event == Lifecycle.Event.ON_START && lock.locked) {
                        shownAtStart = activity.findViewById<View>(android.R.id.content).visibility == View.VISIBLE
                    }
                },
            )
        }
        scenario!!.moveToState(Lifecycle.State.CREATED)
        runCatching { scenario!!.moveToState(Lifecycle.State.RESUMED) }
        waitFor("it to close") { gone() }
        assertFalse("it must be hidden before it shows again", shownAtStart)
        assertNotNull("its note is still there", repository.library.item(made.single()))
    }

    /** The manifest allows it over the device's lock; with the setting off, that must not show or make anything. */
    @Test
    fun withTheSettingOffNothingShowsOverTheDevicesLock() {
        instrumentation.runOnMainSync { settings.set(KnowledgeSettings.CAPTURE_LOCK_SCREEN, false) }
        lockDevice()
        aiAsked.set(0)
        start("notebook")
        waitFor("it to close") { gone() }
        assertFalse(exists("quickCapture"))
        assertEquals("nothing may be made", inboxBefore, captures())
        assertEquals(0, aiAsked.get())
    }

    @Test
    fun withInksteadsSettingOffItMakesNothing() {
        lockApp(quickCapture = false)
        start("note")
        waitFor("it to close") { gone() }
        assertFalse(exists("quickCapture"))
        assertEquals("nothing may be made", inboxBefore, captures())
    }

    /** Captures of one lock don't show in the next one. */
    @Test
    fun theNextLockStartsWithAnEmptyList() {
        lockDevice()
        start("note")
        waitFor("the first capture") { LockedCaptures.items.size == 1 }
        val first = LockedCaptures.items.single().item.path
        scenario?.close()
        wake()
        waitFor("the list to empty") { LockedCaptures.items.isEmpty() }
        lockDevice()
        start("note")
        waitFor("the second capture") { LockedCaptures.items.size == 1 }
        assertTrue(LockedCaptures.items.none { it.item.path == first })
    }

    /** The same, when the message about the unlock never comes and nothing checks in between. */
    @Test
    fun theNextLockStartsEmptyWithoutAMessageAboutTheUnlock() {
        lockDevice()
        start("note")
        waitFor("the first capture") { LockedCaptures.items.size == 1 }
        val session = LockedCaptures.session
        instrumentation.runOnMainSync { LockedCaptures.onDeviceUnlocked.clear() }
        shell("input keyevent KEYCODE_SLEEP")
        waitFor("the screen to go away") { scenario!!.state == Lifecycle.State.CREATED || gone() }
        instrumentation.runOnMainSync {
            assertTrue(LockedCaptures.items.isEmpty())
            assertFalse(session == LockedCaptures.session)
        }
        shell("input keyevent KEYCODE_WAKEUP")
        SystemClock.sleep(1_000)
        assertFalse("the first note must not show again", exists("limitedText"))
    }

    /** What was typed is kept when the screen is made again and after it closes. */
    @Test
    fun whatWasTypedStaysWhenTheScreenIsMadeAgain() {
        lockApp()
        start("note")
        waitFor("the limited capture") { exists("limitedText") }
        val typed = "Typed ${System.nanoTime()}"
        onTextField { it.setText(typed) }
        scenario!!.recreate()
        waitFor("the same note") { exists("limitedText") }
        assertEquals(typed, onTextField { it.text.toString() })
        scenario!!.close()
        waitFor("the text to be saved") { repository.library.openNote(newNote()).text() == typed }
    }

    /**
     * AQ-10: someone else changed the note meanwhile. Their text must stay exactly as it is and never show, and what was
     * typed here must be whole in a new note.
     */
    @Test
    fun textFromElsewhereStaysAndNeverShows() {
        lockApp()
        start("note")
        waitFor("the limited capture") { exists("limitedText") }
        onTextField { it.setText("Typed here") }
        val path = newNote()
        waitFor("the text to be saved") { repository.library.openNote(path).text() == "Typed here" }
        repository.library.openNote(path).apply {
            setText("$CANARY from elsewhere")
            save()
        }
        scenario!!.recreate()
        waitFor("the same text") { exists("limitedText") }
        assertEquals("Typed here", onTextField { it.text.toString() })
        onTextField { it.append(", and more") }
        waitFor("a new note with all that was typed") {
            (captures() - inboxBefore - path).any { repository.library.openNote(it).text() == "Typed here, and more" }
        }
        assertTrue("it must not show: ${readable()}", readable().none { CANARY in it })
        scenario!!.close()
        assertEquals("$CANARY from elsewhere", repository.library.openNote(path).text())
    }

    /**
     * Another window locks Inkstead, as in split screen. Without a touch, and before anything is drawn again, the full
     * editor, its menu and a dialog must all be hidden.
     */
    @Test
    fun everyWindowOfTheFullEditorIsHiddenAtOnce() {
        start("notebook")
        waitFor("the full editor") { exists("more") }
        compose.onNodeWithTag("more").performClick()
        compose.waitForIdle()
        var dialog: android.app.Dialog? = null
        scenario!!.onActivity { activity ->
            dialog = android.app.AlertDialog.Builder(activity).setMessage("$CANARY in a dialog").show()
        }
        waitFor("the dialog") { readable().any { CANARY in it } }
        var before = emptyList<View>()
        var stillShown = emptyList<View>()
        scenario!!.onActivity { activity ->
            val main = activity.window.decorView
            val others = android.view.inspector.WindowInspector.getGlobalWindowViews().filter { it !== main && it.visibility == View.VISIBLE }
            before = others + activity.findViewById<View>(android.R.id.content)
            lock.save(AppLockSettings(on = true, afterMinutes = 0))
            lock.returned(window = "test")
            lock.left(window = "test")
            lock.returned(window = "test")
            lock.closed(window = "test")
            assertTrue(lock.locked)
            stillShown = before.filter { it.visibility == View.VISIBLE }
        }
        assertTrue("the menu and the dialog must be windows of their own: ${before.size}", before.size >= 3)
        assertEquals("all of them must be hidden in the same step", emptyList<View>(), stillShown)
        waitFor("it to close") { gone() }
        instrumentation.runOnMainSync { runCatching { dialog?.dismiss() } }
        assertNotNull("its note is still there", repository.library.item(newNote()))
    }

    /** Made again with Lock after on Immediately, the full editor stays. Leaving it locks. */
    @Test
    fun theFullEditorStaysWhenItIsMadeAgainAndLocksWhenLeft() {
        start("notebook")
        waitFor("the full editor") { exists("more") }
        instrumentation.runOnMainSync { lock.save(AppLockSettings(on = true, afterMinutes = 0)) }
        scenario!!.recreate()
        waitFor("the full editor again") { exists("more") }
        assertFalse(lock.locked)
        scenario!!.moveToState(Lifecycle.State.CREATED)
        runCatching { scenario!!.moveToState(Lifecycle.State.RESUMED) }
        waitFor("it to close") { gone() }
        assertTrue(lock.locked)
    }

    /** A capture window that comes and goes must not put off the lock of the app's own window. */
    @Test
    fun theFullCaptureDoesNotPutOffAnotherWindowsLock() {
        instrumentation.runOnMainSync {
            lock.save(AppLockSettings(on = true, afterMinutes = 5))
            lock.returned(window = "main")
            lock.left(nowMs = SystemClock.elapsedRealtime() - 4 * 60_000, window = "main")
        }
        start("notebook")
        waitFor("the full editor") { exists("more") }
        scenario!!.close()
        instrumentation.runOnMainSync {
            lock.returned(nowMs = SystemClock.elapsedRealtime() + 2 * 60_000, window = "main")
            val locked = lock.locked
            lock.closed(window = "main")
            assertTrue("away for 6 minutes", locked)
        }
    }

    /** An exported activity must stay as it is meant: only the notes role's action, from outside. */
    @Test
    fun onlyTheNotesRoleActionIsOffered() {
        val info = context.packageManager.getActivityInfo(
            android.content.ComponentName(context, QuickCaptureActivity::class.java), 0,
        )
        assertTrue("the notes role needs it", info.exported)
        val view = Intent(Intent.ACTION_VIEW, android.net.Uri.parse("inkstead://capture?kind=note")).setPackage(context.packageName)
        val others = context.packageManager.queryIntentActivities(view, 0).map { it.activityInfo.name }
        assertFalse(QuickCaptureActivity::class.java.name in others)
    }

    private companion object {
        const val CANARY = "CANARY-TEXT"
    }
}
