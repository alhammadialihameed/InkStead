// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isSelected
import androidx.compose.ui.test.junit4.ComposeTestRule

// LiveBlocks names the focused block noteText and numbers the others around a table.
// Only read the active editor, never a library preview, a tab title or a table cell.
private val noteBlock = SemanticsMatcher("editable Markdown block") { node ->
    val tag = node.config.getOrNull(SemanticsProperties.TestTag)
    tag != null && tag.startsWith("noteText") && tag.removePrefix("noteText").all { it.isDigit() }
} and hasAnyAncestor(hasTestTag("markdownEditor"))

internal fun ComposeTestRule.noteBlocks(): List<String> =
    onAllNodes(noteBlock).fetchSemanticsNodes().map { it.config[SemanticsProperties.EditableText].text }

internal fun ComposeTestRule.showsTab(title: String, marker: String): Boolean {
    val selected = hasTestTag("lumenDocTab") and isSelected() and hasText(title)
    return onAllNodes(selected).fetchSemanticsNodes().size == 1 && noteBlocks().any { marker in it }
}
