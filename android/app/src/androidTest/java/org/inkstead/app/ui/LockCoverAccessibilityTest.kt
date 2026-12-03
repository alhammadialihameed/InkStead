// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.view.accessibility.AccessibilityNodeInfo
import android.widget.TextView
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.viewinterop.AndroidView
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.encryption.LocalCovered
import org.inkstead.app.encryption.coverView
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
                    val hide = LocalCovered.current
                    AndroidView(
                        factory = { ctx -> TextView(ctx).apply { text = secret; isFocusable = true } },
                        update = { it.coverView(hide) },
                    )
                }
            }
        }
        compose.onNodeWithTag("notebookLockCover").assertExists()
        compose.waitForIdle()
        val whileCovered = spoken()
        assertFalse("the page can't be heard: $whileCovered", whileCovered.any { secret in it })
        assertTrue("the cover can", whileCovered.isNotEmpty())
        covered = false
        compose.waitForIdle()
        assertTrue("the page is back", spoken().any { secret in it })
    }
}
