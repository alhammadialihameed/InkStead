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
import org.inkstead.app.design.InksteadTheme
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
            n.text?.let { out += it.toString() }
            n.contentDescription?.let { out += it.toString() }
            for (i in 0 until n.childCount) walk(n.getChild(i))
        }
        walk(ui.rootInActiveWindow)
        return out
    }

    @Test
    fun aCoveredPageIsOutOfTheAccessibilityTree() {
        var covered by mutableStateOf(true)
        compose.setContent {
            InksteadTheme {
                LockCover(covered = covered, onRetry = {}) {
                    androidx.compose.foundation.layout.Column {
                        CoverableAndroidView(factory = { ctx -> TextView(ctx).apply { text = secret; isFocusable = true } })
                        // A second ink-like surface (as the zoom window's), with its own accessibility nodes.
                        CoverableAndroidView(factory = { ctx -> VirtualNodesView(ctx, zoomed) })
                    }
                }
            }
        }
        compose.onNodeWithTag("notebookLockCover").assertExists()
        compose.waitForIdle()
        val whileCovered = spoken()
        assertFalse("the page can't be heard: $whileCovered", whileCovered.any { secret in it })
        assertFalse("nor the second surface: $whileCovered", whileCovered.any { zoomed in it })
        assertTrue("the cover can", whileCovered.isNotEmpty())
        covered = false
        compose.waitForIdle()
        val after = spoken()
        assertTrue("the page is back", after.any { secret in it })
        assertTrue("and the second surface", after.any { zoomed in it })
    }
}
