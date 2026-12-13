// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.knowledge

import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import org.inkstead.app.ui.Place
import org.inkstead.app.knowledge.KnowledgePlaceContent
import org.inkstead.app.knowledge.knowledge
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.printToLog
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.Locale
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.StubCore
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

class LumenKnowledgeScreenTest : org.inkstead.app.lumen.knowledge.OrganiseOrientation() {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val folder = File(context.filesDir, "knowledge-${System.nanoTime()}").apply { mkdirs() }

    @After
    fun cleanUp() {
        org.inkstead.app.graph.GraphFollow.pending = false
        org.inkstead.app.knowledge.PendingLink.uri = null
        org.inkstead.app.knowledge.KnowledgeNav.openPath = { _, _ -> }
        org.inkstead.app.knowledge.KnowledgeNav.openDoc = {}
        org.inkstead.app.knowledge.KnowledgeNav.go = {}
        folder.deleteRecursively()
    }

    private val destination = mutableStateOf("graph")

    private fun show(enabled: Boolean, language: String = "en", dark: Boolean = false, scale: Float = 1f) {
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(StubCore(), folder.path, null, { null }, { handler.post(it) })
        // The graph fixture has fixed coordinates. Calendar and local-graph queries need the matching core handle and index.
        val places = InkRepository(
            CoreBridge.core,
            File(folder, "places").apply { mkdirs() }.path,
            File(folder, "index").apply { mkdirs() }.path,
            { null },
            { handler.post(it) },
        )
        val library = repository.library
        fun note(name: String, text: String) {
            library.openNote(library.createNote("", name).path).apply { setText(text); save() }
        }
        note("Waves", "[[Frequency]] [[Amplitude]] [[Phase]] [[Oscillations]]")
        note("Frequency", "[[Waves]] [[Period]]")
        note("Period", "")
        note("Amplitude", "")
        note("Phase", "")
        note("Lecture 9", "[[Waves]] #reading")
        note("Book", "#reading")
        library.markOpened("Waves.md")
        for ((name, body) in listOf(
            "Amplitude" to "Peak displacement of a wave. [[Waves]]",
            "Period" to "A complete cycle takes one period. [[Frequency]]",
            "Phase" to "Waves can interfere constructively or destructively.",
        )) {
            places.library.openNote(places.library.createNote("", name).path).apply { setText(body); save() }
        }
        val pdf = File(folder, "Prism.pdf")
        val document = android.graphics.pdf.PdfDocument()
        try {
            val page = document.startPage(android.graphics.pdf.PdfDocument.PageInfo.Builder(612, 792, 1).create())
            try {
                page.canvas.drawText("Light through a prism", 40f, 60f, android.graphics.Paint().apply { textSize = 24f })
            } finally {
                document.finishPage(page)
            }
            pdf.outputStream().use { document.writeTo(it) }
        } finally {
            document.close()
        }
        places.library.importFile(pdf.path, "")
        val book = places.library.createNotebookIn("", "Optics")
        val today = java.time.LocalDate.now()
        for (days in listOf(1L, 3L, 6L, 9L)) {
            val daily = places.knowledge.dailyNote(today.minusDays(days).toString())
            places.library.openNote(daily.path).apply {
                setText(if (days == 1L) "Review [[Waves]] before the seminar." else "Prepare lab notes for the optics seminar.")
                save()
            }
        }
        val frequency = places.library.createNote("", "Frequency")
        places.library.openNote(frequency.path).apply { setText("The frequency of [[Waves]] is measured in hertz."); save() }
        places.library.markOpened(frequency.path)
        places.library.openNote(places.library.createNote("", "Waves").path).apply {
            setText("[[Frequency]] [[Amplitude]] [[Phase]] [[Period]] [[Oscillations]] [[${book.path}]] [[Prism.pdf]]\n\n```base\nviews: [{type: list, name: Books}]\n```\n\n```base\nviews: [\n```")
            save()
        }
        for ((name, tag) in listOf("Book" to "reading", "Lecture" to "reading", "Paper" to "reading/research")) {
            places.library.openNote(places.library.createNote("", name).path).apply { setText("#$tag"); save() }
        }
        places.library.markOpened(places.library.createNotebookIn("", "Unread").path)
        val page = places.library.openNotebook(requireNotNull(book.notebookId)).addPage(1, "blank")
        places.library.setPosition(book.path, page.id)
        places.library.markOpened(book.path)
        // SQLite recent() breaks equal millisecond timestamps by path ascending ("Frequency.md" < "Waves.md");
        // after earlier tests warm up JNI/SQLite, wait a few ms so Waves.md is strictly the newest opened note.
        Thread.sleep(5)
        places.library.markOpened("Waves.md")
        places.knowledge.calendarAdd("calendar.txt", java.time.LocalDate.now().toString(), "09:00 Seminar")
        val settings = AppSettings.inMemory().apply {
            lumen.set(LumenArea.Library, enabled)
            lumen.set(LumenArea.Knowledge, enabled)
            lumen.set(LumenArea.Extras, enabled)
        }
        val config = Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) }
        val localized = context.createConfigurationContext(config)
        compose.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(config.densityDpi / 160f, scale),
                LocalConfiguration provides config,
                LocalResources provides localized.resources,
                LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = dark) {
                    if (destination.value == "graph") {
                        org.inkstead.app.graph.GraphPanel(repository, "Waves.md", onOpen = {}, modifier = Modifier.fillMaxSize())
                    } else if (destination.value == "recent") {
                        org.inkstead.app.ui.RecentScreen(places, onOpen = {})
                    } else if (destination.value == "tags") {
                        org.inkstead.app.ui.TagsScreen(places, onTag = {})
                    } else {
                        KnowledgePlaceContent(places, Place.Knowledge(destination.value)) { _, _ -> }
                    }
                }
            }
        }
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("graphCenter").fetchSemanticsNodes().isNotEmpty() }
    }

    @Test
    fun classic() {
        show(false)
        compose.onNodeWithTag("graphCenter").assertIsDisplayed()
        compose.onNodeWithTag("lumenGraph").assertDoesNotExist()
    }

    @Test
    fun theDepthControlStillOpensTheSecondRing() {
        show(true)
        compose.onNodeWithTag("graphDepth2").assertDoesNotExist()
        compose.onNodeWithTag("graphFilter").performClick()
        compose.onNodeWithTag("graphDepth2").performClick()
        compose.onNodeWithTag("graphFit").performScrollTo().performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("graphNode-Period").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("graphCenter").assertIsDisplayed()
    }

    @Test fun accessibleListAtDoubleTextSize() {
        show(true, scale = 2f)
        compose.onNodeWithTag("graphFilter").performClick()
        compose.onNodeWithTag("graphList").performScrollTo().performClick()
        awaitTag("graphItems")
        compose.onNodeWithTag("graphItems").performScrollToNode(androidx.compose.ui.test.hasText("Frequency"))
    }

    @Test fun tapRecentresWithoutLeavingGraph() {
        show(true)
        compose.onNodeWithTag("graphNode-Frequency").performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("graphNode-Waves").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("graphNode-Period").assertIsDisplayed()
    }

    @Test fun removeTagShowsCountBeforeWriting() {
        show(true)
        compose.runOnIdle { destination.value = "tags" }
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("tagActions-reading").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("tagActions-reading").performClick()
        compose.onNodeWithText("Remove tag from all notes").performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("tagRemoveConfirm").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("Notes to check: 2", substring = true).assertIsDisplayed()
        compose.onNodeWithTag("tagScopeTree").performClick()
        compose.waitUntil(10_000) {
            compose.onAllNodesWithText("Notes to check: 3", substring = true).fetchSemanticsNodes().isNotEmpty()
        }
        compose.onNodeWithTag("tagRemoveConfirm").performClick()
        compose.waitUntil(10_000) {
            compose.onAllNodesWithText("Notes changed: 3. Could not update: 0.").fetchSemanticsNodes().isNotEmpty()
        }
        compose.onNodeWithText("Close").performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("tagActions-reading").fetchSemanticsNodes().isEmpty() }
    }

    @Test fun unsupportedBlockOpensAsText() {
        show(true)
        compose.runOnIdle { destination.value = "knowledge" }
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("knowledgeHome").fetchSemanticsNodes().isNotEmpty() }
        if (compose.onAllNodesWithTag("knowledgeBases").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("knowledgeBases").assertIsDisplayed().performClick()
        }
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("databaseList").fetchSemanticsNodes().isNotEmpty() }
        val text = "databaseText-Waves.md#1"
        compose.onNodeWithTag("databaseList").performScrollToNode(hasTestTag(text))
        compose.onNodeWithTag(text).assertTextContains("Waves", substring = true)
        compose.onNodeWithText("Waves.md#", substring = true).assertDoesNotExist()
        compose.onNodeWithTag(text).performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithText("views: [").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("views: [").assertIsDisplayed()
    }

    @Test fun mentionsFollowTheGraphCentre() {
        show(true)
        compose.runOnIdle { destination.value = "knowledge" }
        awaitTag("knowledgeHome")
        if (compose.onAllNodesWithTag("knowledgeBases").fetchSemanticsNodes().isNotEmpty()) {
            awaitTag("graphNode-Frequency")
            compose.onNodeWithTag("graphNode-Frequency").performClick()
            awaitTag("graphNode-Waves")
            compose.onNodeWithTag("knowledgeCentre").assertTextContains("Frequency", substring = true)
            compose.onNodeWithTag("knowledgeMentionsList").performScrollToNode(hasTestTag("knowledgeFocus"))
            compose.onNodeWithTag("knowledgeOpenFocus").assertExists()
            compose.onNodeWithTag("knowledgeMentionsList").performScrollToNode(hasTestTag("knowledgeReference"))
            compose.onAllNodesWithTag("knowledgeReference")[0].assertIsDisplayed()
        } else {
            awaitTag("knowledgeCreateToday")
            compose.onNodeWithTag("lumenLargeTitle").assertIsDisplayed()
            compose.onNodeWithTag("knowledgeCalendar").assertIsDisplayed()
            compose.onNodeWithTag("knowledgeCreateToday").performClick()
            awaitTag("knowledgeOpenToday")
            compose.onNodeWithTag("knowledgeGraph").performScrollTo().performClick()
            awaitTag("graphCenter")
            compose.onNodeWithTag("graphFilter").performClick()
            compose.onNodeWithTag("graphExpand").performScrollTo().performClick()
            awaitTag("graphDialog")
            compose.onNodeWithTag("graphClose").performClick()
            compose.onNodeWithTag("knowledgeMentionsList").assertIsDisplayed().performScrollToNode(hasTestTag("knowledgeFocus"))
            compose.onNodeWithTag("knowledgeSearchFocus").assertExists()
        }
    }

    private fun awaitTag(tag: String) {
        try {
            compose.waitUntil(10_000) { compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty() }
        } catch (timeout: androidx.compose.ui.test.ComposeTimeoutException) {
            // Keep what the screen showed: a picture and the semantics tree in the log.
            val output = File(context.filesDir, "lumen-review/knowledge").apply { mkdirs() }
            val image = InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot()
            if (image != null) File(output, "failed-$tag.png").outputStream().use { image.compress(Bitmap.CompressFormat.PNG, 100, it) }
            compose.onRoot(useUnmergedTree = true).printToLog("KnowledgeWait")
            throw timeout
        }
    }

    /** The phone's day list scrolls; the tablet shows month and day side by side (board), so there is nothing to scroll. */
    private fun scrollDays(index: Int) {
        val list = compose.onNodeWithTag("dayList")
        if (androidx.compose.ui.semantics.SemanticsActions.ScrollToIndex in list.fetchSemanticsNode().config) list.performScrollToIndex(index)
    }

    @Test fun lightEnglish() = review("en", false)
    @Test fun darkEnglish() = review("en", true)
    @Test fun lightArabic() = review("ar", false)

    private fun review(language: String, dark: Boolean) {
        show(true, language, dark)
        compose.onNodeWithTag("lumenGraph").assertIsDisplayed()
        // The stub places the first link east of the centre even in Arabic.
        val centre = compose.onNodeWithTag("graphCenter").fetchSemanticsNode().boundsInRoot
        val link = compose.onNodeWithTag("graphNode-Frequency").fetchSemanticsNode().boundsInRoot
        assertTrue(link.center.x > centre.center.x)
        capture("", language, dark)
        compose.runOnIdle { destination.value = "recent" }
        val progress = localizedString(language, org.inkstead.app.R.string.doc_page_of, 2, 2)
        compose.waitUntil(10_000) {
            compose.onAllNodesWithText(progress, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
        }
        compose.onNodeWithText("Unread", useUnmergedTree = true).assertIsDisplayed()
        compose.onNodeWithText("0%", useUnmergedTree = true).assertDoesNotExist()
        capture("reading-position-", language, dark)
        compose.runOnIdle { destination.value = "tags" }
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("tagActions-reading").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("tagActions-reading").performClick()
        compose.onNodeWithText(localizedString(language, org.inkstead.app.R.string.lk_remove)).performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("tagRemoveConfirm").fetchSemanticsNodes().isNotEmpty() }
        capture("tag-preview-", language, dark, dialog = true)
        compose.onNodeWithTag("tagRemoveConfirm").performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("tagReport").fetchSemanticsNodes().isNotEmpty() }
        capture("tag-report-", language, dark, dialog = true)
        compose.onNodeWithText(localizedString(language, org.inkstead.app.R.string.close)).performClick()
        for ((view, tag) in listOf("knowledge" to "knowledgeHome", "help" to "knowledgeHelp", "news" to "knowledgeNews")) {
            compose.runOnIdle { destination.value = view }
            compose.waitUntil(10_000) { compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithTag(tag).assertIsDisplayed()
            if (view == "knowledge" && compose.onAllNodesWithTag("knowledgeBases").fetchSemanticsNodes().isEmpty()) {
                awaitTag("knowledgeCreateToday")
            }
            if (view == "knowledge" && compose.onAllNodesWithTag("lumenGraph").fetchSemanticsNodes().isNotEmpty()) {
                compose.waitUntil(10_000) { compose.onAllNodesWithTag("graphCenter").fetchSemanticsNodes().isNotEmpty() }
            }
            if (view == "knowledge" && compose.onAllNodesWithTag("knowledgeSplit").fetchSemanticsNodes().isNotEmpty()) {
                awaitTag("knowledgeReference")
                capture("graph-mentions-", language, dark)
            }
            capture("$view-", language, dark)
            if (view == "knowledge") {
                val tablet = compose.onAllNodesWithTag("knowledgeBases").fetchSemanticsNodes().isNotEmpty()
                if (tablet) compose.onNodeWithTag("knowledgeBases").assertIsDisplayed().performClick()
                else {
                    for ((tab, loaded) in listOf("Graph" to "graphCenter", "Mentions" to "knowledgeReference")) {
                        compose.onNodeWithTag("knowledge$tab").performScrollTo().performClick()
                        awaitTag(loaded)
                        capture("$tab-", language, dark)
                        if (tab == "Graph") {
                            compose.onNodeWithTag("knowledgeMentionsList").performScrollToNode(hasTestTag("knowledgeReference"))
                            capture("graph-mentions-", language, dark)
                        }
                        compose.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
                        awaitTag("knowledgeGraph")
                    }
                }
                val view = "database-Waves.md#0-Books"
                compose.waitUntil(10_000) { compose.onAllNodesWithTag("databaseList").fetchSemanticsNodes().isNotEmpty() }
                compose.onNodeWithTag("databaseList").performScrollToNode(hasTestTag(view))
                compose.onNodeWithTag(view).performScrollTo().assertIsDisplayed()
                capture("databases-", language, dark)
                compose.onNodeWithTag(view).performClick()
                compose.onNodeWithTag("baseScreen").assertIsDisplayed()
                compose.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
                val daily = compose.onNodeWithTag("knowledgeDaily")
                // On tablets Daily is a fixed tab. On phones it is a row in Explore.
                if (!tablet) compose.onNodeWithTag("databaseList").performScrollToNode(hasTestTag("knowledgeDaily"))
                daily.assertIsDisplayed().performClick()
                compose.onNodeWithTag("knowledgeMonth").assertIsDisplayed()
                compose.onNodeWithText(localizedString(language, org.inkstead.app.R.string.kb_action_failed)).assertDoesNotExist()
                val today = java.time.LocalDate.now()
                if (today.dayOfMonth > 1) {
                    compose.onNodeWithTag("day-${today.minusDays(1)}").performScrollTo().performClick()
                    scrollDays(1)
                    awaitTag("dailyOpen")
                    scrollDays(0)
                }
                capture("daily-", language, dark)
                compose.onNodeWithTag("day-$today").performScrollTo().performClick()
                scrollDays(1)
                compose.waitUntil(10_000) { compose.onAllNodesWithTag("dailyCreate").fetchSemanticsNodes().isNotEmpty() }
                compose.onNodeWithTag("dailyCreate").performScrollTo().assertIsDisplayed()
                compose.onNodeWithTag("dayCounts").assertIsDisplayed()
                compose.onNodeWithText("Seminar", substring = true).assertIsDisplayed()
                capture("day-preview-", language, dark)
                compose.onNodeWithTag("dailyCreate").performClick()
                compose.waitUntil(10_000) { compose.onAllNodesWithTag("dailyOpen").fetchSemanticsNodes().isNotEmpty() }
            }
        }
    }

    private fun localizedString(language: String, id: Int, vararg args: Any): String {
        val config = Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) }
        return context.createConfigurationContext(config).getString(id, *args)
    }

    private fun capture(prefix: String, language: String, dark: Boolean, dialog: Boolean = false) {
        if (InstrumentationRegistry.getArguments().getString("lumenShots") == "true") {
            val mode = if (dark) "dark" else "light"
            val output = File(context.filesDir, "lumen-review/knowledge").apply { mkdirs() }
            val image = if (dialog) requireNotNull(InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot())
                else compose.onRoot().captureToImage().asAndroidBitmap()
            File(output, "$prefix$mode-$language.png").outputStream().use { assertTrue(image.compress(Bitmap.CompressFormat.PNG, 100, it)) }
        }
    }
}
