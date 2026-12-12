// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.res.Configuration
import android.graphics.Bitmap
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.ui.Modifier
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onRoot
import org.inkstead.app.lumen.ReadingShot
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.Locale
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import java.time.LocalDate
import kotlinx.coroutines.runBlocking
import org.inkstead.app.R
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.knowledge.know
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.tasks.TasksScreen
import org.inkstead.app.tasks.TaskViews
import org.inkstead.app.tasks.TaskGroups
import org.inkstead.app.knowledge.TaskFilter
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenTasksTest : org.inkstead.app.lumen.knowledge.OrganiseOrientation() {
    @get:Rule val compose = createComposeRule()
    private val restoration by lazy { StateRestorationTester(compose) }
    private val library = FlowLibrary("lumen-tasks")

    @After
    fun cleanUp() = library.delete()

    private fun show(lumen: Boolean, language: String? = null, dark: Boolean = false, scale: Float? = null) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val config = Configuration(context.resources.configuration)
        if (language != null) config.setLocale(Locale.forLanguageTag(language))
        val resources = context.createConfigurationContext(config).resources
        val settings = AppSettings.inMemory().also { it.lumen.set(LumenArea.Tasks, lumen) }
        restoration.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings, LocalNewAsFab provides true,
                LocalDensity provides Density(LocalDensity.current.density, scale ?: LocalDensity.current.fontScale),
                LocalConfiguration provides config, LocalResources provides resources,
                LocalLayoutDirection provides if (config.layoutDirection == 1) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = dark) { TasksScreen(library.repository, onOpenPath = { _, _ -> }, modifier = Modifier.systemBarsPadding()) }
            }
        }
        compose.waitForTag("tasksScreen")
    }

    @Test
    fun flagOffKeepsTheOriginalHeaderAndDialog() {
        show(false)
        compose.onNodeWithTag("tasksSubtitle").assertIsDisplayed()
        compose.onNodeWithTag("lumenTasks").assertDoesNotExist()
        compose.onNodeWithTag("quickTaskText").assertDoesNotExist()
        compose.onNodeWithTag("newButton").performClick()
        compose.waitForTag("newTaskText")
    }

    @Test
    fun filtersFitWithoutHorizontalScrolling() {
        show(true)
        compose.waitForTag("taskTileToday")
        val pane = compose.onNodeWithTag("taskList").fetchSemanticsNode().boundsInRoot
        compose.onNodeWithTag("taskFilters").performScrollTo().performClick()
        for (tag in listOf("filterSource", "filterFolder", "filterTag", "filterPriority", "showDone", "taskSort")) {
            val chip = compose.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode()
            val left = chip.positionInRoot.x
            assertTrue(tag, left >= pane.left && left + chip.size.width <= pane.right)
        }
    }

    @Test
    fun quickAddAndCompletionUseTheSameLibrary() {
        show(true)
        compose.waitForTag("taskTileToday")
        compose.onNodeWithTag("quickTaskAdd").performScrollTo().assertIsNotEnabled()
        val add = compose.onNodeWithTag("quickTaskAdd").fetchSemanticsNode().boundsInRoot
        val new = compose.onNodeWithTag("newButton").fetchSemanticsNode().boundsInRoot
        assertTrue(add.bottom <= new.top)
        val title = "Collect lab notes"
        compose.onNodeWithTag("quickTaskText").performScrollTo().performTextInput(title)
        compose.onNodeWithTag("quickTaskText").performImeAction()
        compose.waitUntil(10_000) {
            compose.onAllNodes(hasTestTag("taskTileAll") and hasText("1")).fetchSemanticsNodes().isNotEmpty()
        }
        compose.onNodeWithTag("showDone").performScrollTo().performClick()
        val checkbox = hasContentDescription(title)
        compose.onNodeWithTag("taskList").performScrollToNode(checkbox)
        compose.onNode(checkbox and SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, text(R.string.kb_task_open)))
            .assertIsOff().performClick()
        compose.waitForText(text(R.string.kb_checked_off))
        compose.waitForTag("taskTileToday")
        compose.onNodeWithTag("taskList").performScrollToNode(checkbox)
        compose.onNode(checkbox and SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, text(R.string.kb_task_done)))
            .assertIsOn()
    }

    @Test
    fun overdueHasWordsAndTheDateOpensThePicker() {
        val day = LocalDate.now().minusDays(1)
        runBlocking { library.repository.know { todoAdd("todo.txt", "Return library books due:$day") } }
        show(true)
        compose.waitForTag("taskTileToday")
        compose.onNodeWithTag("taskList").performScrollToNode(hasTestTag("editTask"))
        compose.onNodeWithTag("editTask").assertTextContains(text(R.string.kb_overdue), substring = true).performScrollTo().performClick()
        compose.waitForTag("taskPicker")
    }

    @Test fun largeArabicTilesMirrorWithinThePhonePane() {
        show(true, "ar", scale = 2f)
        compose.waitForTag("taskTileToday")
        if (compose.onAllNodesWithTag("taskTileGrid").fetchSemanticsNodes().isEmpty()) return
        val pane = compose.onNodeWithTag("taskList").fetchSemanticsNode().boundsInRoot
        val tiles = listOf("Today", "Upcoming", "Flagged", "All", "Done").map { name ->
            val tile = compose.onNodeWithTag("taskTile$name").fetchSemanticsNode()
            val origin = tile.positionInRoot
            assertTrue(name, origin.x >= pane.left && origin.x + tile.size.width <= pane.right)
            origin
        }
        assertTrue(tiles[0].x > tiles[1].x && tiles[0].y == tiles[1].y)
        assertTrue(tiles[2].x == tiles[0].x && tiles[3].x == tiles[1].x && tiles[2].y == tiles[3].y)
        assertTrue(tiles[4].x == tiles[0].x && tiles[4].y > tiles[2].y && tiles[2].y > tiles[0].y)
    }

    @Test fun markdownStepsFollowRenamesAndKeepNestedLines() {
        val repo = library.repository
        val note = repo.library.createNote("", "Lab")
        repo.library.openNote(note.path).apply {
            setText("- [ ] Spectrum [due:: ${LocalDate.now()}]\n  - [ ] Plot\n    Keep this line\n")
            save()
        }
        show(true, "en")
        compose.waitForTag("taskTileToday")
        compose.onNodeWithTag("taskList").performScrollToNode(hasText("Spectrum", substring = true))
        compose.onNodeWithText("Spectrum", substring = true).performClick()
        compose.waitForTag("stepToggle")
        compose.onNodeWithTag("stepToggle").performScrollTo().assertIsOff()
        org.inkstead.app.lumen.ReadingShot.Light.save("tasks", "markdown-steps")
        compose.onNodeWithTag("stepRename").performScrollTo().performClick()
        compose.onNodeWithTag("promptField").performTextReplacement("Draw")
        compose.onNodeWithTag("promptConfirm").performClick()
        compose.waitUntil(10_000) {
            compose.onAllNodesWithTag("stepToggle").fetchSemanticsNodes().any {
                it.config.getOrNull(SemanticsProperties.Text).orEmpty().any { text -> text.text == "Draw" }
            }
        }
        compose.onNodeWithTag("stepToggle").performScrollTo().performClick()
        compose.waitUntil(10_000) {
            compose.onAllNodesWithTag("stepToggle").fetchSemanticsNodes().singleOrNull()?.config
                ?.getOrNull(SemanticsProperties.ToggleableState) == androidx.compose.ui.state.ToggleableState.On
        }
        compose.onNodeWithTag("stepRemove").performScrollTo().performClick()
        compose.onNodeWithTag("confirm").performClick()
        compose.waitForNoTag("stepToggle")
        compose.waitForTag("stepAdd")
        compose.onNodeWithTag("stepAdd").performScrollTo().performClick()
        compose.onNodeWithTag("promptField").performTextInput("Publish")
        compose.onNodeWithTag("promptConfirm").performClick()
        compose.waitForTag("stepToggle")
        compose.onNodeWithTag("stepToggle").assertTextContains("Publish")
        assertTrue(repo.library.openNote(note.path).text().contains("Keep this line"))
    }

    @Test fun failedReadDoesNotPublishZeroCounts() {
        // The native task reader rejects a non-native library handle.
        val handler = android.os.Handler(android.os.Looper.getMainLooper())
        val repo = org.inkstead.app.editor.InkRepository(org.inkstead.app.ink.StubCore(),
            library.root.path, null, { null }, { handler.post(it) })
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Tasks, true) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { TasksScreen(repo, { _, _ -> }, Modifier.systemBarsPadding()) }
            }
        }
        compose.waitForText(text(R.string.kb_action_failed))
        compose.onNodeWithTag("tasksSubtitle").assertTextContains(text(R.string.kb_action_failed))
        compose.onNodeWithTag("retryTasks").assertIsDisplayed()
        compose.onNodeWithTag("taskTileAll").assertDoesNotExist()
        compose.onNodeWithTag("taskShortcutReminders").assertDoesNotExist()
        compose.onNodeWithTag("taskWeek").assertDoesNotExist()
        compose.onNodeWithTag("lumenTasksEmpty").assertDoesNotExist()
        compose.runOnIdle { assertTrue(TaskViews.openCount == null && TaskViews.counts.isEmpty()) }
        if (InstrumentationRegistry.getArguments().getString("lumenShots") == "true") {
            compose.onRoot().captureToImage()
            ReadingShot.Light.save("round-8", "tasks-failed")
        }
    }

    @Test fun weekLight() = week(ReadingShot.Light)
    @Test fun weekDark() = week(ReadingShot.Dark)
    @Test fun weekArabic() = week(ReadingShot.Arabic)
    @Test fun weekLargeText() = week(ReadingShot.Light, 2f)

    private fun week(shot: ReadingShot, scale: Float = 1f) {
        val today = LocalDate.now()
        runBlocking {
            library.repository.know {
                todoAdd("todo.txt", "Review notes due:$today")
                todoAdd("todo.txt", "Read chapter due:${today.plusDays(1)} rem:${today.plusDays(1)}T09:00")
            }
        }
        show(true, if (shot == ReadingShot.Arabic) "ar" else "en", shot == ReadingShot.Dark, scale)
        compose.waitForTag("taskTileToday")
        fun capture(name: String) {
            if (InstrumentationRegistry.getArguments().getString("lumenShots") != "true") return
            compose.onRoot().captureToImage()
            shot.save("round-8", if (scale == 2f) "$name-200" else name)
        }
        val list = compose.onNodeWithTag("taskList")
        if (compose.onAllNodesWithTag("taskTileGrid").fetchSemanticsNodes().isEmpty()) {
            compose.onNodeWithTag("taskWeek").assertDoesNotExist()
            compose.onNodeWithTag("taskShortcutReminders").assertDoesNotExist()
            capture("tasks")
            return
        }
        capture("tasks-summary")
        compose.onNodeWithTag("quickTaskAdd").performScrollTo()
        val add = compose.onNodeWithTag("quickTaskAdd").fetchSemanticsNode().boundsInRoot
        val new = compose.onNodeWithTag("newButton").fetchSemanticsNode().boundsInRoot
        assertTrue(add.bottom <= new.top)
        capture("tasks-quick-add")
        val day = compose.onNodeWithTag("taskDay$today")
        // Scroll one control past the week so the floating Add button cannot intercept a day.
        fun revealWeek() {
            compose.onNodeWithTag("quickTaskText").performScrollTo()
            day.performScrollTo().assertIsDisplayed()
        }
        revealWeek()
        day.assertIsNotSelected()
        capture("tasks")
        day.performClick().assertIsSelected()
        capture("tasks-day")
        list.performScrollToNode(hasText("Review notes", substring = true))
        compose.onNodeWithText("Read chapter", substring = true).assertDoesNotExist()
        list.performScrollToIndex(0)
        revealWeek()
        day.performClick().assertIsNotSelected()
        list.performScrollToNode(hasText("Read chapter", substring = true))
        list.performScrollToIndex(0)
        val reminders = compose.onNodeWithTag("taskShortcutReminders")
        revealWeek()
        reminders.performScrollTo().performClick().assertIsSelected()
        day.assertIsNotSelected()
        capture("tasks-reminders")
        list.performScrollToNode(hasText("Read chapter", substring = true))
        compose.onNodeWithText("Review notes", substring = true).assertDoesNotExist()
    }

    @Test fun lightEnglish() = review("en", false)
    @Test fun darkEnglish() = review("en", true)
    @Test fun lightArabic() = review("ar", false)

    private fun review(language: String, dark: Boolean) {
        val today = LocalDate.now()
        runBlocking {
            library.repository.know {
                todoAdd("todo.txt", "(A) Review notes due:$today")
                todoAdd("todo.txt", "Read chapter due:${today.plusDays(1)}")
            }
        }
        show(true, language, dark)
        compose.waitForTag("taskTileToday")
        fun capture(name: String) {
            if (InstrumentationRegistry.getArguments().getString("lumenShots") != "true") return
            compose.waitForIdle()
            // The phone inspector is presented in a separate window.
            android.os.SystemClock.sleep(450)
            val device = InstrumentationRegistry.getInstrumentation()
            val folder = File(device.targetContext.filesDir, "lumen-review/tasks").apply { mkdirs() }
            val mode = if (dark) "dark" else "light"
            File(folder, "$name-$mode-$language.png").outputStream().use {
                assertTrue(requireNotNull(device.uiAutomation.takeScreenshot()).compress(Bitmap.CompressFormat.PNG, 100, it))
            }
        }
        compose.onNodeWithTag("taskTileAll").assertTextContains("2")
        capture("summary")
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        if (compose.onAllNodesWithTag("taskShortcutTodo").fetchSemanticsNodes().isNotEmpty()) {
            val before = TaskViews.saved
            try {
                compose.runOnIdle { TaskViews.store(context, listOf(TaskGroups.SavedView("Reading", TaskFilter(query = "Read")))) }
                compose.onNodeWithTag("taskShortcutCalendar").performScrollTo().assertIsDisplayed()
                compose.onNodeWithTag("taskShortcutView").assertIsDisplayed()
                capture("shortcuts")
                compose.onNodeWithTag("taskShortcutView").performClick()
                compose.waitUntil(5_000) { TaskViews.current == "Reading" }
            } finally {
                compose.runOnIdle {
                    TaskViews.current = null
                    TaskViews.store(context, before)
                }
            }
        }
        compose.onNodeWithTag("taskTileUpcoming").assertTextContains("1").performScrollTo().performClick()
        compose.onNodeWithTag("taskList").performScrollToIndex(0)
        compose.onNodeWithTag("taskTileUpcoming").assertIsSelected()
        compose.onNodeWithTag("taskList").performScrollToNode(hasText("Read chapter", substring = true))
        compose.onNodeWithText("Read chapter", substring = true).performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("Review notes", substring = true).assertDoesNotExist()
        compose.onNodeWithText("Read chapter", substring = true).performClick()
        compose.waitForTag("taskInspector")
        compose.onNodeWithTag("taskInspectorText").assertTextContains("Read chapter", substring = true)
        restoration.emulateSavedInstanceStateRestore()
        compose.waitForTag("taskInspectorText")
        compose.onNodeWithTag("taskInspectorText").assertTextContains("Read chapter", substring = true)
        compose.onNodeWithTag("taskInspectorSource").assertExists()
        compose.onNodeWithTag("taskInspectorDone").assertIsDisplayed()
        if (language == "ar") {
            compose.onNodeWithTag("taskInspectorDate").assertTextContains("غدًا", substring = true)
        }
        capture("inspector")
        if (compose.onAllNodesWithTag("taskInspectorClose").fetchSemanticsNodes().isNotEmpty()) {
            val list = compose.onNodeWithTag("taskList").fetchSemanticsNode().boundsInRoot
            val inspector = compose.onNodeWithTag("taskInspector").fetchSemanticsNode().boundsInRoot
            assertTrue(list.right <= inspector.left || inspector.right <= list.left)
            compose.onNodeWithTag("taskTileToday").performScrollTo().performClick()
            compose.waitForNoTag("taskInspector")
        }
    }
}
