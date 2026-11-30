// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import android.app.KeyguardManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.View
import android.view.inspector.WindowInspector
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ink.StubSync
import org.inkstead.app.testing.ContentFragmentActivity
import org.inkstead.app.ui.sync.PairingRequestDialog
import org.inkstead.inkdesign.InkPopover
import org.inkstead.inkdesign.LocalAppLocked
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/**
 * With the real lock screen ([AppLockGate]): no window shows above it or takes input, whether it
 * opened before the lock or after it. Compose's own clicks reach a node behind another window, so
 * these tests send touches and keys through the system. Android gives those to the window on top.
 */
class AboveTheAppLockTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    private enum class Kind { Alert, Dialog, Sheet, Menu, Popover }

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private val lock get() = AppLockController.of(context)
    private val pairingDelay = StubSync.pairingDelayMs
    private lateinit var settings: AppLockSettings
    private var scenario: ActivityScenario<ContentFragmentActivity>? = null

    private var open by mutableStateOf(false)
    private var taps = 0
    private var dismissed = 0

    @Before
    fun theAppLockIsOn() {
        val keyguard = context.getSystemService(KeyguardManager::class.java)
        assertFalse("This test needs a device without a screen lock: the system's own prompt would be on top", keyguard.isDeviceSecure)
        settings = lock.settings
        instrumentation.runOnMainSync { lock.save(AppLockSettings(on = true, afterMinutes = 0)) }
        unlockNow()
    }

    @After
    fun putBack() {
        StubSync.pairingDelayMs = pairingDelay
        // The window the tests without an activity stand for; it must not count as in front.
        instrumentation.runOnMainSync { lock.left() }
        unlockNow()
        instrumentation.runOnMainSync { lock.save(settings) }
        scenario?.close()
        ContentFragmentActivity.content = {}
    }

    // As MainActivity does it.
    private fun show(content: @Composable () -> Unit) {
        ContentFragmentActivity.content = {
            InksteadTheme {
                CompositionLocalProvider(LocalAppLocked provides lock.locked) {
                    Box(Modifier.fillMaxSize().background(Color.White)) { content() }
                    AppLockGate()
                }
            }
        }
        scenario = ActivityScenario.launch(ContentFragmentActivity::class.java)
        compose.waitForIdle()
    }

    /** A real stop and start, as leaving the app and coming back does. */
    private fun lockNow() {
        scenario!!.moveToState(Lifecycle.State.CREATED)
        scenario!!.moveToState(Lifecycle.State.RESUMED)
        assertTrue(lock.locked)
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("appLockScreen").fetchSemanticsNodes().isNotEmpty() }
        // The lock screen's window has the focus: what the system sends now goes to the window on top.
        instrumentation.waitForIdleSync()
        SystemClock.sleep(500)
    }

    private fun unlockNow() {
        val end = SystemClock.uptimeMillis() + 10_000
        while (lock.locked) {
            assertTrue("The app stays locked", SystemClock.uptimeMillis() < end)
            instrumentation.runOnMainSync { runBlocking { lock.unlock { true } } }
            SystemClock.sleep(100)
        }
        instrumentation.waitForIdleSync()
        SystemClock.sleep(500)
    }

    private fun centerOf(tag: String): Offset {
        val node = compose.onNodeWithTag(tag).fetchSemanticsNode()
        return node.positionOnScreen + Offset(node.size.width / 2f, node.size.height / 2f)
    }

    private fun tapAt(point: Offset) {
        val down = SystemClock.uptimeMillis()
        for (action in listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP)) {
            val event = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action, point.x, point.y, 0)
            event.source = InputDevice.SOURCE_TOUCHSCREEN
            assertTrue("The system didn't take the touch", instrumentation.uiAutomation.injectInputEvent(event, true))
            event.recycle()
        }
        compose.waitForIdle()
    }

    /** The app's windows that show now. */
    private fun windows(): Int {
        var shown = 0
        instrumentation.runOnMainSync { shown = WindowInspector.getGlobalWindowViews().count { it.visibility == View.VISIBLE } }
        return shown
    }

    @Composable
    private fun Window(kind: Kind) {
        val close = { dismissed++; open = false }
        val inside: @Composable () -> Unit = {
            var text by rememberSaveable { mutableStateOf("") }
            Column {
                BasicTextField(text, { text = it }, Modifier.size(200.dp, 48.dp).testTag("field"))
                Box(Modifier.size(200.dp, 96.dp).testTag("button").clickable { taps++ }) { Text("Secret words") }
            }
        }
        when (kind) {
            Kind.Alert -> InkAlertDialog(onDismissRequest = close, confirmButton = {}, text = inside)
            Kind.Dialog -> InkDialog(onDismissRequest = close, content = inside)
            Kind.Sheet -> InkBottomSheet(onDismissRequest = close) { inside() }
            Kind.Menu -> Box { InkDropdownMenu(expanded = true, onDismissRequest = close) { inside() } }
            Kind.Popover -> InkPopover("Popover", onDismiss = close) { inside() }
        }
    }

    private fun openBefore(kind: Kind) {
        show { if (open) Window(kind) }
        assertEquals("only the app's own window", 1, windows())
        open = true
        compose.onNodeWithTag("button").assertExists()
        compose.waitUntil(5_000) { windows() == 2 }
        SystemClock.sleep(700)
        compose.onNodeWithTag("field").performClick()
        compose.onNodeWithTag("field").performTextInput("Draft")
        instrumentation.waitForIdleSync()
        val button = centerOf("button")
        // First: these touches do reach the window when nothing is above it.
        tapAt(button)
        assertEquals("the touch must reach the button while unlocked", 1, taps)

        lockNow()
        assertEquals("$kind: only the app's own window and the lock screen show", 2, windows())
        tapAt(button)
        instrumentation.sendStringSync("x")
        assertEquals("$kind: the touch must not reach the button", 1, taps)
        assertEquals("$kind: the window is kept, not closed", 0, dismissed)
        assertTrue(open)
        assertReadersFindNothing()

        unlockNow()
        compose.waitUntil(5_000) { windows() == 2 }
        compose.onNodeWithTag("field").assertTextEquals("Draft")
        tapAt(centerOf("button"))
        assertEquals("$kind: it works again after the unlock", 2, taps)
    }

    private fun openAfter(kind: Kind) {
        show { if (open) Window(kind) }
        lockNow()
        open = true
        compose.waitForIdle()
        instrumentation.waitForIdleSync()
        SystemClock.sleep(700)
        assertEquals("$kind: it waits for the unlock", 2, windows())
        assertTrue(compose.onAllNodesWithTag("button").fetchSemanticsNodes().isEmpty())
        assertEquals(0, dismissed)

        unlockNow()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("button").fetchSemanticsNodes().isNotEmpty() }
        SystemClock.sleep(700)
        tapAt(centerOf("button"))
        assertEquals("$kind: it opens after the unlock", 1, taps)
    }

    /** What TalkBack and Switch Access can find of this app now. */
    private fun assertReadersFindNothing() {
        val root = instrumentation.uiAutomation.rootInActiveWindow
        assertNotNull("there must be a window to read", root)
        assertTrue("the lock screen must be the active window", root.findAccessibilityNodeInfosByText(context.getString(org.inkstead.app.R.string.applock_locked_title)).isNotEmpty())
        assertTrue(root.findAccessibilityNodeInfosByText("Secret words").isEmpty())
        var hidden = false
        scenario!!.onActivity { activity ->
            hidden = activity.findViewById<View>(android.R.id.content).importantForAccessibility == View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        }
        assertTrue("the app behind the lock must be hidden from readers", hidden)
    }

    @Test fun anAlertOpenBeforeTheLock() = openBefore(Kind.Alert)

    @Test fun aDialogOpenBeforeTheLock() = openBefore(Kind.Dialog)

    @Test fun aSheetOpenBeforeTheLock() = openBefore(Kind.Sheet)

    @Test fun aMenuOpenBeforeTheLock() = openBefore(Kind.Menu)

    @Test fun aPopoverOpenBeforeTheLock() = openBefore(Kind.Popover)

    @Test fun anAlertThatOpensAfterTheLock() = openAfter(Kind.Alert)

    @Test fun aDialogThatOpensAfterTheLock() = openAfter(Kind.Dialog)

    @Test fun aSheetThatOpensAfterTheLock() = openAfter(Kind.Sheet)

    @Test fun aMenuThatOpensAfterTheLock() = openAfter(Kind.Menu)

    @Test fun aPopoverThatOpensAfterTheLock() = openAfter(Kind.Popover)

    /**
     * LA-2: from the moment the lock comes on, before the lock screen is there. Looks in the same ON_START, right after
     * the gate, so before Android shows this activity's windows. Back is tried then too.
     */
    @Test
    fun nothingShowsOrTakesBackBeforeTheLockScreenIsThere() {
        var backs = 0
        show {
            androidx.activity.compose.BackHandler { backs++ }
            if (open) Window(Kind.Dialog)
        }
        open = true
        compose.waitUntil(5_000) { windows() == 2 }
        compose.onNodeWithTag("field").performClick()
        compose.onNodeWithTag("field").performTextInput("Draft")
        compose.waitForIdle()

        var looked = false
        var lockedThen = false
        var othersShown = -1
        var contentShown = true
        var leaves = false
        scenario!!.onActivity { activity ->
            activity.lifecycle.addObserver(
                LifecycleEventObserver { _, event ->
                    if (event != Lifecycle.Event.ON_START || looked || !lock.locked) return@LifecycleEventObserver
                    looked = true
                    lockedThen = true
                    val main = activity.window.decorView
                    othersShown = WindowInspector.getGlobalWindowViews().count { it !== main && it.visibility == View.VISIBLE }
                    contentShown = activity.findViewById<View>(android.R.id.content).visibility == View.VISIBLE
                    leaves = activity.onBackPressedDispatcher.hasEnabledCallbacks()
                    activity.onBackPressedDispatcher.onBackPressed()
                },
            )
        }
        scenario!!.moveToState(Lifecycle.State.CREATED)
        looked = false
        // Back sends the app to the background, so this waits for the look and not for the activity to come back.
        runCatching { scenario!!.moveToState(Lifecycle.State.RESUMED) }
        val end = SystemClock.uptimeMillis() + 5_000
        while (!looked && SystemClock.uptimeMillis() < end) SystemClock.sleep(50)
        assertTrue("the app must lock and be looked at before its lock screen is there", looked && lockedThen)
        assertEquals("no other window shows yet", 0, othersShown)
        assertFalse("what the app shows is hidden already", contentShown)
        assertTrue(leaves)
        assertEquals("Back must not reach the app behind the lock", 0, backs)
    }

    @Test
    fun aDialogStaysHiddenWhenTheActivityIsMadeAgainWhileLocked() {
        show { if (open) Window(Kind.Dialog) }
        open = true
        compose.onNodeWithTag("field").performClick()
        compose.onNodeWithTag("field").performTextInput("Draft")
        compose.waitForIdle()
        lockNow()
        // As a rotation does. Twice: the text must still be there when nothing read it in between.
        repeat(2) {
            scenario!!.recreate()
            compose.waitUntil(5_000) { compose.onAllNodesWithTag("appLockScreen").fetchSemanticsNodes().isNotEmpty() }
            SystemClock.sleep(700)
            assertTrue("still locked", lock.locked)
            assertEquals(2, windows())
            assertTrue(compose.onAllNodesWithTag("field").fetchSemanticsNodes().isEmpty())
        }
        unlockNow()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("field").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("field").assertTextEquals("Draft")
    }

    /** A library whose stub device asks to be added. */
    private fun repositoryWithRequest(): InkRepository {
        StubSync.pairingDelayMs = 100L
        val main = Handler(Looper.getMainLooper())
        val prefs = context.getSharedPreferences("above-the-app-lock-test", android.content.Context.MODE_PRIVATE)
        lateinit var repository: InkRepository
        instrumentation.runOnMainSync {
            repository = InkRepository(StubCore(), "memory", null, { null }, { main.post(it) }, lock = AppLockGuard(prefs) { lock })
        }
        runBlocking(kotlinx.coroutines.Dispatchers.Main) {
            repository.start()
            repository.io {
                enableSync("https://sync.example.org", "Test", "android")
                pairingOffer()
            }
        }
        compose.waitUntil(10_000) { repository.pairingRequest != null }
        return repository
    }

    private fun addable() = runCatching { compose.onNodeWithTag("pairAdd").assertIsEnabled() }.isSuccess

    @Test
    fun aRequestShownBeforeTheLockCantBeAnsweredUntilTheUnlock() {
        val repository = repositoryWithRequest()
        val devices = repository.library.devices().size
        show { PairingRequestDialog(repository) { dismissed++ } }
        compose.waitUntil(5_000) { addable() }
        val add = centerOf("pairAdd")
        val decline = centerOf("pairDecline")

        lockNow()
        assertEquals("only the app's own window and the lock screen show", 2, windows())
        tapAt(add)
        tapAt(decline)
        SystemClock.sleep(1_000)
        assertNotNull("the request must still be waiting", repository.library.pairingRequest())
        assertEquals(devices, repository.library.devices().size)

        unlockNow()
        compose.waitUntil(5_000) { addable() }
        tapAt(centerOf("pairAdd"))
        compose.waitUntil(5_000) { repository.library.devices().size == devices + 1 }
    }

    @Test
    fun aRequestThatArrivesWhileLockedWaitsForTheUnlock() {
        val repository = repositoryWithRequest()
        show { if (open) PairingRequestDialog(repository) { dismissed++ } }
        lockNow()
        open = true
        SystemClock.sleep(1_500)
        assertEquals(2, windows())
        assertTrue(compose.onAllNodesWithTag("pairAdd").fetchSemanticsNodes().isEmpty())
        assertNotNull(repository.library.pairingRequest())
        unlockNow()
        compose.waitUntil(5_000) { addable() }
        assertEquals(0, dismissed)
    }

    @Test
    fun anAnswerThatRacesWithTheLockChangesNothing() {
        val repository = repositoryWithRequest()
        val seen = repository.pairingRequest!!
        val devices = repository.library.devices().size
        lockNowWithoutAScreen()
        // As a tap made just before the lock, whose turn comes after it.
        val result = runBlocking(kotlinx.coroutines.Dispatchers.Main) { repository.answerPairing(seen, true) }
        assertEquals(org.inkstead.app.library.PairingAnswers.Result.Locked, result)
        instrumentation.runOnMainSync { repository.turnAwayPairing(seen) }
        SystemClock.sleep(500)
        assertEquals(seen, repository.library.pairingRequest())
        assertEquals(seen, repository.pairingRequest)
        assertEquals(devices, repository.library.devices().size)
    }

    private fun lockNowWithoutAScreen() {
        instrumentation.runOnMainSync {
            lock.left(nowMs = 1_000)
            lock.returned(nowMs = 2_000)
        }
        assertTrue(lock.locked)
    }

    /** LA-1: the app left and its lock is due, but it hasn't come back, so the lock screen isn't up. */
    @Test
    fun aLockThatIsDueAlreadyStopsAnswersAndANewLibrary() {
        for (minutes in listOf(0, 1)) {
            unlockNow()
            instrumentation.runOnMainSync {
                lock.returned()
                lock.save(AppLockSettings(on = true, afterMinutes = minutes))
            }
            val repository = repositoryWithRequest()
            val seen = repository.pairingRequest!!
            val devices = repository.library.devices().size
            val before = repository.libraryRoot
            instrumentation.runOnMainSync { lock.left(nowMs = System.currentTimeMillis() - 61_000) }
            assertFalse("the lock screen isn't up", lock.locked)

            val result = runBlocking(kotlinx.coroutines.Dispatchers.Main) { repository.answerPairing(seen, true) }
            assertEquals(org.inkstead.app.library.PairingAnswers.Result.Locked, result)
            assertEquals(seen, repository.library.pairingRequest())
            assertEquals(devices, repository.library.devices().size)

            val joined = java.io.File(context.cacheDir, "joined-$minutes")
            val job = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.Main).launch {
                repository.adopt(joined, StubCore().openLibrary(joined.path, null))
            }
            SystemClock.sleep(1_000)
            assertEquals("the library must not change yet", before, repository.libraryRoot)
            instrumentation.runOnMainSync { lock.returned() }
            SystemClock.sleep(1_000)
            assertTrue(lock.locked)
            assertEquals("nor while the app is locked", before, repository.libraryRoot)
            unlockNow()
            compose.waitUntil(10_000) { repository.libraryRoot == joined.absolutePath }
            runBlocking { job.join() }
        }
    }
}
