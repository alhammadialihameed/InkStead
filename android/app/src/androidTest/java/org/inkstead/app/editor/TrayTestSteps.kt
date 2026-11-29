// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput

/** True when the editor shows the phone's docked toolbar (A6) rather than the floating tray. */
fun ComposeTestRule.hasPhoneToolbar(): Boolean = onAllNodesWithTag("phoneToolbar").fetchSemanticsNodes().isNotEmpty()

/**
 * Picks the tool named [name] (an EditorTool name): from the tray where it is there, otherwise from the phone's pen
 * fan (hold the pen, then tap the tool on the fan).
 */
fun ComposeTestRule.tapTool(name: String) {
    waitForIdle()
    if (onAllNodesWithTag("tool-$name").fetchSemanticsNodes().isNotEmpty()) {
        onNodeWithTag("tool-$name").performClick()
        return
    }
    // A narrow tray keeps every control at 48 dp: its last tools are in More tools (M3 sizes).
    if (!hasPhoneToolbar() && onAllNodesWithTag("tool-More").fetchSemanticsNodes().isNotEmpty()) {
        onNodeWithTag("tool-More").performClick()
        waitUntil(5_000) { onAllNodesWithTag("moreTool-$name").fetchSemanticsNodes().isNotEmpty() }
        onNodeWithTag("moreTool-$name").performClick()
        waitForIdle()
        return
    }
    onNodeWithTag("phonePen").performTouchInput { longClick() }
    waitUntil(5_000) { onAllNodesWithTag("fan-$name").fetchSemanticsNodes().isNotEmpty() }
    onNodeWithTag("fan-$name").performClick()
    waitForIdle()
}
