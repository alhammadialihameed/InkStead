// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.a11y

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.encryption.AppLockScreen
import org.inkstead.app.ui.AppFrame
import org.inkstead.app.ui.AppLayout
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The accessibility audit of the main screens on the stub core (UI-20): every control TalkBack
 * can press has a name, and a touch target of at least 48 dp. design/accessibility.md has the rules.
 */
@RunWith(AndroidJUnit4::class)
class AccessibilityAuditTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)

    private fun tablet() = compose.setContent { InksteadTheme { AppFrame(AppLayout.Sidebar) { version } } }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    private fun create(kind: String) {
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-$kind").performClick()
        compose.onNodeWithTag("nameConfirm").performClick()
    }

    /** What is wrong on the screen now, one line per control. */
    private fun audit(screen: String, atLeast: Int = 5): List<String> {
        compose.waitForIdle()
        val density = compose.density.density
        val problems = mutableListOf<String>()
        var checked = 0
        fun visit(node: SemanticsNode) {
            val config = node.config
            val pressable = config.contains(SemanticsActions.OnClick) || config.contains(SemanticsActions.OnLongClick)
            val hidden = config.contains(SemanticsProperties.InvisibleToUser) || config.contains(SemanticsProperties.HideFromAccessibility)
            val size = node.touchBoundsInRoot
            if (pressable && !hidden && size.width > 0 && size.height > 0) {
                checked++
                val name = listOfNotNull(
                    config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(),
                    config.getOrNull(SemanticsProperties.Text)?.joinToString(),
                    config.getOrNull(SemanticsProperties.EditableText)?.text,
                    config.getOrNull(SemanticsActions.OnClick)?.label,
                ).joinToString().trim()
                val tag = config.getOrNull(SemanticsProperties.TestTag) ?: "?"
                if (name.isEmpty()) problems += "[$screen] no label: $tag"
                val w = size.width / density
                val h = size.height / density
                if (w < MIN_DP - 0.5f || h < MIN_DP - 0.5f) problems += "[$screen] ${"%.0f".format(w)}×${"%.0f".format(h)} dp: $tag '$name'"
            }
            node.children.forEach(::visit)
        }
        visit(compose.onRoot().fetchSemanticsNode())
        // An audit that saw no controls proves nothing.
        if (checked < atLeast) problems += "[$screen] only $checked controls found"
        return problems
    }

    private fun assertClean(problems: List<String>) = assertTrue(problems.joinToString("\n", "accessibility audit:\n"), problems.isEmpty())

    @Test
    fun libraryAndSettings() {
        tablet()
        waitForTag("library")
        val problems = audit("library").toMutableList()
        compose.onNodeWithTag("sidebarSettings").performClick()
        waitForTag("coreVersion")
        problems += audit("settings")
        assertClean(problems)
    }

    @Test
    fun notebookEditor() {
        tablet()
        create("Notebook")
        waitForTag("notebookEditor")
        assertClean(audit("notebook editor"))
    }

    @Test
    fun markdownNoteAndGraph() {
        tablet()
        create("Note")
        waitForTag("markdownEditor")
        val problems = audit("markdown editor").toMutableList()
        compose.onNodeWithTag("toggleInfo").performClick()
        waitForTag("infoTab-Graph")
        compose.onNodeWithTag("infoTab-Graph").performClick()
        waitForTag("graphPanel")
        problems += audit("graph")
        assertClean(problems)
    }

    @Test
    fun lockScreen() {
        compose.setContent { InksteadTheme { AppLockScreen(onUnlock = {}) } }
        waitForTag("appLockScreen")
        assertClean(audit("app lock", atLeast = 1))
    }

    @Test
    fun largestFontScaleKeepsTheLibraryUsable() {
        compose.setContent {
            val base = androidx.compose.ui.platform.LocalDensity.current
            androidx.compose.runtime.CompositionLocalProvider(
                androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(base.density, fontScale = 2f),
            ) { InksteadTheme { AppFrame(AppLayout.Sidebar) { version } } }
        }
        waitForTag("library")
        assertClean(audit("library at 200 %"))
    }

    private companion object {
        const val MIN_DP = 48f
    }
}
