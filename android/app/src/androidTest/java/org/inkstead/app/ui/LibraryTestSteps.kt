// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.performClick

/**
 * Flow 1 (`f1_new_folder`): Create opens the new folder. This waits until the folder [name] is open (its name is in
 * the breadcrumb), then goes back up to [backTo], a part of the breadcrumb. In a folder the new one is then listed;
 * All notes lists notes only (flow 1, Ali 2026-11-26), so there it is not.
 */
/** Waits until the folder [name] is open: its name is in the breadcrumb. */
fun ComposeTestRule.waitForFolder(name: String) = waitUntil(5_000) {
    onAllNodes(hasText(name) and hasAnyAncestor(hasTestTag("breadcrumb"))).fetchSemanticsNodes().isNotEmpty()
}

fun ComposeTestRule.leaveNewFolder(name: String, backTo: String = "All notes") {
    val inCrumb = hasText(name) and hasAnyAncestor(hasTestTag("breadcrumb"))
    waitUntil(5_000) { onAllNodes(inCrumb).fetchSemanticsNodes().isNotEmpty() }
    onNode(hasText(backTo) and hasAnyAncestor(hasTestTag("breadcrumb"))).performClick()
    waitUntil(5_000) { onAllNodes(inCrumb).fetchSemanticsNodes().isEmpty() }
    if (backTo != "All notes") waitUntil(5_000) { onAllNodes(hasTestTag("item-$name")).fetchSemanticsNodes().isNotEmpty() }
}
