// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToKey
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.library.NoteProperty
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.markdown.InfoPanel
import org.inkstead.app.markdown.InfoTab
import org.inkstead.app.markdown.InfoTabs
import org.inkstead.app.markdown.NoteInfo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Lumen Note info panel: compact continuous key/value rows with fine dividers, real values,
 * all edit actions (add property, YAML, tags), secondary dates, native 48 dp touch targets,
 * RTL, dark theme, large type and phone sheet support.
 */
@RunWith(AndroidJUnit4::class)
class LumenNoteInspectorTest {
    @get:Rule
    val compose = createComposeRule()

    private val sample = NoteInfo(
        properties = listOf(
            NoteProperty("status", "Drafting"),
            NoteProperty("due", "2027-02-01"),
            NoteProperty("supervisor", "Dr. Okafor"),
            NoteProperty("tags", "[\"thesis\", \"outline\"]"),
        ),
        tags = listOf("thesis", "outline"),
        backlinks = emptyList(),
        mentions = emptyList(),
        path = "Thesis/Thesis outline.md",
        words = 1284,
        createdMs = 1_765_816_500_000L,
        modifiedMs = 1_765_820_100_000L,
    )

    private fun show(
        info: NoteInfo = sample,
        wide: Boolean = true,
        dark: Boolean = false,
        direction: LayoutDirection = LayoutDirection.Ltr,
        fontScale: Float = 1f,
        onEditYaml: () -> Unit = {},
        onAddProperty: (String, String) -> Unit = { _, _ -> },
        onAddTag: (String) -> Unit = {},
        onTagSheet: (String) -> Unit = {},
    ) {
        compose.setContent {
            val baseDensity = LocalDensity.current
            CompositionLocalProvider(
                LocalLayoutDirection provides direction,
                LocalDensity provides Density(baseDensity.density, fontScale),
                LocalLumenMarkdown provides LumenMarkdownLook(wide = wide),
            ) {
                LumenTestTheme(darkTheme = dark) {
                    Column(Modifier.width(if (wide) 340.dp else 360.dp)) {
                        InfoTabs(InfoTab.Info, onTab = {}, onClose = {}, lumen = true, sheet = !wide)
                        InfoPanel(
                            info = info,
                            onOpenRef = {},
                            onTag = {},
                            onLinkMention = {},
                            onEditYaml = onEditYaml,
                            onAddProperty = onAddProperty,
                            onAddTag = onAddTag,
                            onTagSheet = onTagSheet,
                            section = InfoTab.Info,
                        )
                    }
                }
            }
        }
        compose.waitForIdle()
    }

    @Test
    fun lumenInfoUsesCompactContinuousRowsWithFineDividersAndRealValues() {
        show()
        compose.onNodeWithTag("infoPanel").assertIsDisplayed()
        // Continuous key/value rows with fine dividers (status, due, supervisor, tags, words, file, created, modified).
        val rows = compose.onAllNodesWithTag("lumenInfoRow").fetchSemanticsNodes()
        val dividers = compose.onAllNodesWithTag("lumenInfoDivider").fetchSemanticsNodes()
        assertTrue("expected compact key/value rows", rows.size >= 6)
        assertEquals("each compact row ends with a fine divider", rows.size, dividers.size)
        // Real values shown, no duplicated plain-text tags row.
        compose.onNodeWithText("Drafting", substring = true).assertIsDisplayed()
        compose.onNodeWithText("Dr. Okafor", substring = true).assertIsDisplayed()
        compose.onNodeWithTag("infoTag-thesis").assertIsDisplayed()
        compose.onNodeWithTag("infoTag-outline").assertIsDisplayed()
        compose.onNodeWithText("Thesis/Thesis outline.md", substring = true).assertIsDisplayed()
        // Secondary details (created/modified) remain reachable.
        compose.onNodeWithTag("infoPanel").performScrollToKey("lumen-created")
        compose.onNodeWithText("created", substring = true, ignoreCase = true).assertIsDisplayed()
        compose.onNodeWithTag("infoPanel").performScrollToKey("lumen-modified")
        compose.onNodeWithText("modified", substring = true, ignoreCase = true).assertIsDisplayed()
    }

    @Test
    fun lumenInfoRetainsAllEditActionsAndNativeTouchSizes() {
        var yamlOpened = false
        var addedProp: Pair<String, String>? = null
        var addedTag: String? = null
        var tappedTag: String? = null

        show(
            onEditYaml = { yamlOpened = true },
            onAddProperty = { k, v -> addedProp = k to v },
            onAddTag = { addedTag = it },
            onTagSheet = { tappedTag = it },
        )

        val density = compose.density.density
        listOf(
            "lumen-tags" to "infoTag-thesis",
            "lumen-tags" to "infoTag-outline",
            "lumen-tags" to "infoAddTag",
            "lumen-actions" to "infoAddProperty",
            "lumen-actions" to "editYaml",
        ).forEach { (key, tag) ->
            compose.onNodeWithTag("infoPanel").performScrollToKey(key)
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().touchBoundsInRoot
            val wDp = bounds.width / density
            val hDp = bounds.height / density
            assertTrue("$tag width $wDp dp < 48 dp", wDp >= 47.5f)
            assertTrue("$tag height $hDp dp < 48 dp", hDp >= 47.5f)
        }

        compose.onNodeWithTag("infoPanel").performScrollToKey("lumen-tags")
        compose.onNodeWithTag("infoTag-thesis").performClick()
        assertEquals("thesis", tappedTag)

        compose.onNodeWithTag("infoPanel").performScrollToKey("lumen-actions")
        compose.onNodeWithTag("editYaml").performClick()
        assertTrue("Edit as YAML action fires", yamlOpened)

        compose.onNodeWithTag("infoPanel").performScrollToKey("lumen-actions")
        compose.onNodeWithTag("infoAddProperty").performClick()
        compose.onNodeWithTag("propName").performTextInput("course")
        compose.onNodeWithTag("propValue").performTextInput("PHYS-401")
        compose.onNodeWithTag("propAdd").performClick()
        assertEquals("course" to "PHYS-401", addedProp)

        compose.onNodeWithTag("infoPanel").performScrollToKey("lumen-tags")
        compose.onNodeWithTag("infoAddTag").performClick()
        compose.onNodeWithTag("promptField").performTextInput("lab")
        compose.onNodeWithTag("promptConfirm").performClick()
        assertEquals("lab", addedTag)
    }

    @Test
    fun lumenInfoSupportsDarkRtlLargeTypeAndPhoneSheet() {
        show(wide = false, dark = true, direction = LayoutDirection.Rtl, fontScale = 1.6f)
        compose.onNodeWithTag("infoTabs").assertIsDisplayed()
        compose.onNodeWithTag("infoPanel").assertIsDisplayed()
        compose.onNodeWithTag("infoPanel").performScrollToKey("lumen-tags")
        compose.onNodeWithTag("infoTag-thesis").assertIsDisplayed()
        compose.onNodeWithTag("infoTag-thesis").assertTextContains("#thesis", substring = true)
        compose.onNodeWithTag("infoPanel").performScrollToKey("lumen-actions")
        compose.onNodeWithTag("infoAddProperty").assertIsDisplayed()
        compose.onNodeWithTag("editYaml").assertIsDisplayed()
    }
}
