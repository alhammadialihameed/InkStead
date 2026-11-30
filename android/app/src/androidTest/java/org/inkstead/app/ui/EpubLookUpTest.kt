// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.testing.BareFragmentActivity
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Look up in the real ePub reader (flow 4): a word selected on the page, More › Look up, then Search the web, which
 * asks with that word before anything leaves the app. The page is Readium's, so this runs in a FragmentActivity.
 */
@RunWith(AndroidJUnit4::class)
class EpubLookUpTest {
    @get:Rule
    val compose = createAndroidComposeRule<BareFragmentActivity>()

    private var library: FlowLibrary? = null

    @After
    fun tearDown() {
        library?.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun says(tag: String, word: String) =
        compose.onAllNodes(hasText(word, substring = true) and hasAnyAncestor(hasTestTag(tag))).fetchSemanticsNodes().isNotEmpty()

    /** A finger that rests on the middle of the page, which the book's text fills; a real touch, as Readium's page needs. */
    private fun pressThePage() {
        val bounds = compose.onNodeWithTag("epubNavigator").fetchSemanticsNode().boundsInWindow
        val origin = IntArray(2).also { compose.activity.window.decorView.getLocationOnScreen(it) }
        val x = origin[0] + bounds.left + bounds.width * 0.5f
        val y = origin[1] + bounds.top + bounds.height * 0.3f
        val down = SystemClock.uptimeMillis()
        fun send(action: Int) {
            val event = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action, x, y, 0).apply { source = InputDevice.SOURCE_TOUCHSCREEN }
            InstrumentationRegistry.getInstrumentation().sendPointerSync(event)
            event.recycle()
        }
        send(MotionEvent.ACTION_DOWN)
        SystemClock.sleep(1_200)
        send(MotionEvent.ACTION_UP)
        SystemClock.sleep(800)
    }

    @Test
    fun theSelectedWordIsLookedUp() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        val lib = FlowLibrary("epub-look-up").also { library = it }
        epubOfOneWord(File(lib.root, "Motion.epub"), "Motion", WORD)
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides lib.repository) {
                InksteadTheme { AppFrame(TestWindow.layout) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        compose.waitOrSay("the library") { exists("library") || exists("notesHome") || exists("bottomBar") }
        if (exists("bottomBar")) compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        compose.openAllNotes()
        compose.waitOrSay("item-Motion") { compose.onAllNodes(hasTagStarting("item-Motion")).fetchSemanticsNodes().isNotEmpty() }
        compose.onNode(hasTagStarting("item-Motion")).performClick()
        compose.waitForTag("epubNavigator", 20_000)

        // Nothing says when the book's text is drawn: a press before that selects nothing, and Look up then says so.
        var tries = 0
        while (!exists("lookUpSheet") && tries++ < 8) {
            SystemClock.sleep(1_000)
            pressThePage()
            compose.onNodeWithTag("epubMore").performClick()
            compose.waitForTag("epubLookUp")
            compose.onNodeWithTag("epubLookUp").performClick()
            runCatching { compose.waitUntil(2_000) { exists("lookUpSheet") } }
        }
        compose.waitForTag("lookUpSheet")
        compose.waitOrSay("$WORD in the sheet") { says("lookUpSheet", WORD) }
        compose.onNodeWithTag("lookUpWeb").performClick()
        // It asks, with the word; nothing is opened here.
        compose.waitForTag("webSearchConfirm")
        compose.waitOrSay("$WORD in the question") { says("webSearchConfirm", WORD) }
    }

    private companion object {
        const val WORD = "pendulum"
    }
}
