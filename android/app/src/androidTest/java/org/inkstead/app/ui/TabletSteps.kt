// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick

/**
 * The tablet's sidebar is a modal drawer behind the rail's menu button (flow 1, Ali 2026-11-26): opens it, unless it
 * already shows. Its rows are only there while it is open; picking a place closes it again.
 */
fun ComposeTestRule.openSidebar() {
    if (onAllNodesWithTag("sidebarSettings").fetchSemanticsNodes().isNotEmpty()) return
    waitUntil(5_000) { onAllNodesWithTag("openDrawer").fetchSemanticsNodes().isNotEmpty() }
    onNodeWithTag("openDrawer").performClick()
    waitUntil(5_000) { onAllNodesWithTag("sidebarSettings").fetchSemanticsNodes().isNotEmpty() }
    waitForIdle()
}
