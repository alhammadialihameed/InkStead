// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.view.accessibility.AccessibilityNodeInfo
import android.widget.TextView
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.encryption.CoverableAndroidView
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * A notebook under a lock cover can't be read by TalkBack: an Android view in the content, with its own nodes, is
 * left out of the accessibility tree while covered, and comes back when the cover goes. Made-up text only.
 */
@RunWith(AndroidJUnit4::class)
class LockCoverAccessibilityTest {
    @get:Rule val compose = createComposeRule()

    private val secret = "Made-up page text 4711"
    private val zoomed = "Made-up zoomed line 815"

    /** A view that speaks through its own AccessibilityNodeProvider, as InkSurfaceView does. */
    private class VirtualNodesView(context: android.content.Context, private val said: String) : android.view.View(context) {
        init {
            importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
            minimumHeight = 100
            minimumWidth = 100
        }

        override fun getAccessibilityNodeProvider(): android.view.accessibility.AccessibilityNodeProvider =
            object : android.view.accessibility.AccessibilityNodeProvider() {
                override fun createAccessibilityNodeInfo(virtualViewId: Int): AccessibilityNodeInfo? {
                    if (virtualViewId == HOST_VIEW_ID) {
                        @Suppress("DEPRECATION") val host = AccessibilityNodeInfo.obtain(this@VirtualNodesView)
                        onInitializeAccessibilityNodeInfo(host)
                        host.addChild(this@VirtualNodesView, 1)
                        return host
                    }
                    @Suppress("DEPRECATION") return AccessibilityNodeInfo.obtain(this@VirtualNodesView, virtualViewId).apply {
                        setParent(this@VirtualNodesView)
                        text = said
                        isVisibleToUser = true
                        setBoundsInScreen(android.graphics.Rect(0, 0, 100, 100))
                    }
                }
            }
    }

    /** Every text and description in the window's accessibility tree, as TalkBack would get it. */
    private fun spoken(): List<String> {
        val ui = InstrumentationRegistry.getInstrumentation().uiAutomation
        val out = ArrayList<String>()
        fun walk(n: AccessibilityNodeInfo?) {
            if (n == null) return
            n.refresh()
            n.text?.let { out += it.toString() }
            n.contentDescription?.let { out += it.toString() }
            for (i in 0 until n.childCount) walk(n.getChild(i))
        }
        walk(ui.rootInActiveWindow)
        return out
    }

    /** Reads the tree until [ready] holds (the tree is loaded and up to date), for at most five seconds. */
    private fun spokenWhen(ready: (List<String>) -> Boolean): List<String> {
        var last = emptyList<String>()
        repeat(50) {
            compose.waitForIdle()
            last = spoken()
            if (ready(last)) return last
            Thread.sleep(100)
        }
        return last
    }

    @Test
    fun aCoveredPageIsOutOfTheAccessibilityTree() {
        var covered by mutableStateOf(false)
        compose.setContent {
            LumenTestTheme {
                LockCover(covered = covered, onRetry = {}) {
                    androidx.compose.foundation.layout.Column {
                        CoverableAndroidView(factory = { ctx -> TextView(ctx).apply { text = secret; isFocusable = true } })
                        // A second ink-like surface (as the zoom window's), with its own accessibility nodes.
                        CoverableAndroidView(factory = { ctx -> VirtualNodesView(ctx, zoomed) })
                    }
                }
            }
        }
        // First uncovered: both the page and the second surface can be heard, so the tree is read correctly.
        val before = spokenWhen { list -> list.any { secret in it } && list.any { zoomed in it } }
        assertTrue("the page is heard uncovered: $before", before.any { secret in it })
        assertTrue("and the second surface: $before", before.any { zoomed in it })
        covered = true
        compose.onNodeWithTag("notebookLockCover").assertExists()
        val title = androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().targetContext
            .getString(org.inkstead.app.R.string.applock_cover_title)
        // Only a tree that shows the cover counts: an empty or stale one would hide nothing.
        val whileCovered = spokenWhen { list -> list.any { title in it } }
        assertTrue("the cover can be heard: $whileCovered", whileCovered.any { title in it })
        assertFalse("the page can't be heard: $whileCovered", whileCovered.any { secret in it })
        assertFalse("nor the second surface: $whileCovered", whileCovered.any { zoomed in it })
        covered = false
        val after = spokenWhen { list -> list.any { secret in it } && list.any { zoomed in it } }
        assertTrue("the page is back: $after", after.any { secret in it })
        assertTrue("and the second surface: $after", after.any { zoomed in it })
    }
}
