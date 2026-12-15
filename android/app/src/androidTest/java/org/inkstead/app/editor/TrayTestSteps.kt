// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import org.junit.Assert.assertTrue
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import org.inkstead.app.ui.waitForTag

/** Compact Lumen moves More tools to the notebook menu. */
internal fun ComposeTestRule.moreToolsButton(): SemanticsNodeInteraction {
    waitForTag("lumen.tray")
    if (onAllNodesWithTag("tool-More").fetchSemanticsNodes().isNotEmpty()) return onNodeWithTag("tool-More")
    onNodeWithTag("more").performClick()
    waitForTag("moreAllTools")
    return onNodeWithTag("moreAllTools").performScrollTo()
}

fun ComposeTestRule.tapTool(name: String) {
    waitForTag("lumen.tray")
    if (onAllNodesWithTag("tool-$name").fetchSemanticsNodes().isNotEmpty()) {
        onNodeWithTag("tool-$name").performScrollTo().performClick()
    } else {
        moreToolsButton().performClick()
        waitForTag("moreTool-$name")
        onNodeWithTag("moreTool-$name").performScrollTo().performClick()
    }
    waitForIdle()
}

/** Exercise each scroll position, including controls initially outside the viewport. */
internal fun ComposeTestRule.assertAccessibleTray() {
    waitForTag("lumen.tray")
    val cells = hasAnyAncestor(hasTestTag("toolTray")) and SemanticsMatcher("tray controls") {
        val tag = it.config.getOrNull(SemanticsProperties.TestTag).orEmpty()
        tag.startsWith("tool-") || tag.startsWith("lumen.color.") ||
            tag in listOf("openPenBox", "lumen.tray.grip", "editor.fingerDrawing", "lumen.tray.fold")
    }
    fun controls() = onAllNodes(cells, useUnmergedTree = true).fetchSemanticsNodes()
    val tags = controls().map { it.config[SemanticsProperties.TestTag] }
    for (tag in listOf("lumen.tray.grip", "tool-Highlighter", "tool-Eraser", "openPenBox", "lumen.tray.fold")) {
        assertTrue("Missing $tag in $tags", tag in tags)
    }
    val min = 48 * density.density - 1
    for (tag in tags) {
        val target = onNodeWithTag(tag, useUnmergedTree = true)
        if (tag.startsWith("lumen.color.") || tag == "openPenBox" || (tag.startsWith("tool-") && tag != "tool-More")) {
            target.performScrollTo()
            waitForIdle()
        }
        val node = target.assertIsDisplayed().fetchSemanticsNode()
        val touch = node.touchBoundsInRoot
        val visible = node.boundsInRoot
        assertTrue("$tag touch bounds $touch", touch.width >= min && touch.height >= min)
        assertTrue("$tag clipped to $visible", visible.width >= node.size.width - 1 && visible.height >= node.size.height - 1)
        assertTrue("$tag needs a label", node.config.getOrNull(SemanticsProperties.ContentDescription).orEmpty().any { it.isNotBlank() })
        for (other in controls()) {
            if (other.id == node.id || other.boundsInRoot.isEmpty) continue
            val intersection = touch.intersect(other.touchBoundsInRoot)
            assertTrue("$tag overlaps ${other.config[SemanticsProperties.TestTag]} at $intersection",
                intersection.width <= 1f || intersection.height <= 1f)
        }
    }
}
