// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.style.ResolvedTextDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.markdown.OutlinePanel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The outline behind LumenFlags.markdown: like a line of the note, each heading goes the way its first strong letter
 * reads, whatever the app's language; the classic outline keeps the app's direction.
 */
@RunWith(AndroidJUnit4::class)
class LumenOutlineDirectionTest {
    @get:Rule
    val compose = createComposeRule()

    private val headings = listOf(
        MarkdownEditing.Heading("Lab notes", 1, 0),
        MarkdownEditing.Heading("ملاحظات", 2, 20),
    )

    private fun show(lumen: Boolean, app: LayoutDirection) {
        compose.setContent {
            CompositionLocalProvider(
                LocalLayoutDirection provides app,
                LocalLumenMarkdown provides if (lumen) LumenMarkdownLook(wide = true) else null,
            ) {
                InksteadTheme { OutlinePanel(headings, onJump = {}, modifier = Modifier.width(280.dp)) }
            }
        }
        compose.waitForIdle()
    }

    /** How each outline item's text was laid out: its paragraph direction, and whether it hugs the right edge. */
    private fun items(): List<Pair<ResolvedTextDirection, Boolean>> =
        compose.onAllNodesWithTag("outlineItem", useUnmergedTree = true).fetchSemanticsNodes().map { node ->
            val layouts = mutableListOf<TextLayoutResult>()
            node.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action?.invoke(layouts)
            val layout = layouts.single()
            layout.getParagraphDirection(0) to (layout.getLineLeft(0) > layout.size.width / 2f)
        }

    @Test
    fun lumenOutlineFollowsEachHeadingsFirstStrongLetterInAnEnglishApp() {
        show(lumen = true, app = LayoutDirection.Ltr)
        val (english, arabic) = items()
        assertEquals(ResolvedTextDirection.Ltr, english.first)
        assertTrue("an English heading starts on the left", !english.second)
        assertEquals(ResolvedTextDirection.Rtl, arabic.first)
        assertTrue("an Arabic heading starts on the right", arabic.second)
    }

    @Test
    fun lumenOutlineFollowsEachHeadingsFirstStrongLetterInAnArabicApp() {
        show(lumen = true, app = LayoutDirection.Rtl)
        val (english, arabic) = items()
        assertEquals(ResolvedTextDirection.Ltr, english.first)
        assertTrue("an English heading starts on the left", !english.second)
        assertEquals(ResolvedTextDirection.Rtl, arabic.first)
        assertTrue("an Arabic heading starts on the right", arabic.second)
    }

    @Test
    fun flagOffKeepsTheClassicOutline() {
        show(lumen = false, app = LayoutDirection.Ltr)
        assertEquals(1, compose.onAllNodesWithTag("outline").fetchSemanticsNodes().size)
        assertTrue(compose.onAllNodesWithTag("outlineItem", useUnmergedTree = true).fetchSemanticsNodes().isEmpty())
    }
}
