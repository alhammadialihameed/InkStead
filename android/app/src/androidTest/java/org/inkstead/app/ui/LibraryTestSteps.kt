// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.performClick

/**
 * Flow 1 (`f1_new_folder`): Create opens the new folder. This waits until the folder [name] is open (its name is
 * the breadcrumb's last part), then goes back up to All notes, the breadcrumb's first part.
 */
fun ComposeTestRule.leaveNewFolder(name: String) {
    waitUntil(5_000) {
        onAllNodes(hasText(name) and hasAnyAncestor(hasTestTag("breadcrumb"))).fetchSemanticsNodes().isNotEmpty()
    }
    onNode(hasText("All notes") and hasAnyAncestor(hasTestTag("breadcrumb"))).performClick()
    waitUntil(5_000) { onAllNodes(hasTestTag("item-$name")).fetchSemanticsNodes().isNotEmpty() }
}
