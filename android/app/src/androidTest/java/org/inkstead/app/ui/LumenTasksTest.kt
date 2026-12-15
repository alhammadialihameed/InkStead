// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.res.Configuration
import android.graphics.Bitmap
import androidx.activity.BackEventCompat
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.time.LocalDate
import java.util.Locale
import kotlinx.coroutines.runBlocking
import org.inkstead.app.R
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.know
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.ReadingShot
import org.inkstead.app.tasks.Reminders
import org.inkstead.app.tasks.TaskGroups
import org.inkstead.app.tasks.TaskViews
import org.inkstead.app.tasks.TasksScreen
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenTasksTest : org.inkstead.app.lumen.knowledge.OrganiseOrientation() {
    // The v2 rule resumes coroutines on the main thread, as the app does. The first rule resumes them on the
    // background thread, where a fast read can finish while its part of the screen is still being composed.
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private lateinit var focus: FocusManager
    private val restoration by lazy { StateRestorationTester(compose) }
    private val library = FlowLibrary("lumen-tasks")

    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private var previousViews: List<TaskGroups.SavedView>? = null

    @After
    fun cleanUp() {
        compose.runOnIdle {
            TaskViews.current = null
            previousViews?.let { TaskViews.store(context, it) }
        }
        library.delete()
    }

    private fun seedViews(views: List<TaskGroups.SavedView>) {
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            TaskViews.load(context)
            previousViews = TaskViews.saved
            TaskViews.store(context, views)
        }
    }

    private fun has(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun openAll() {
        compose.waitForTag("taskTileToday")
        if (has("taskTileGrid")) compose.onNodeWithTag("taskTileAll").performScrollTo().performClick()
        compose.waitForTag("quickTaskText")
    }

    private fun show(lumen: Boolean, language: String? = null, dark: Boolean = false, scale: Float? = null) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val config = Configuration(context.resources.configuration)
        if (language != null) config.setLocale(Locale.forLanguageTag(language))
        val resources = context.createConfigurationContext(config).resources
        val settings = AppSettings.inMemory().also { it.lumen.set(LumenArea.Tasks, lumen) }
        val window = compose.activity.window
        restoration.setContent {
            CompositionLocalProvider(
                LocalAppSettings provides settings, LocalNewAsFab provides true,
                LocalDensity provides Density(LocalDensity.current.density, scale ?: LocalDensity.current.fontScale),
                LocalConfiguration provides config, LocalResources provides resources,
                LocalLayoutDirection provides if (config.layoutDirection == 1) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme(darkTheme = dark) {
                    SystemBarIcons(window)
                    focus = LocalFocusManager.current
                    TasksScreen(library.repository, onOpenPath = { _, _ -> },
                        modifier = Modifier.background(LocalInkColors.current.surfaceGrouped).systemBarsPadding())
                }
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
        openAll()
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
        openAll()
        compose.onNodeWithTag("quickTaskAdd").performScrollTo().assertIsNotEnabled()
        val add = compose.onNodeWithTag("quickTaskAdd").fetchSemanticsNode().boundsInRoot
        if (has("taskListBar")) compose.onNodeWithTag("newButton").assertDoesNotExist()
        else assertTrue(add.bottom <= compose.onNodeWithTag("newButton").fetchSemanticsNode().boundsInRoot.top)
        val title = "Collect lab notes"
        compose.onNodeWithTag("quickTaskText").performScrollTo().performTextInput(title)
        compose.onNodeWithTag("quickTaskText").performImeAction()
        compose.waitForTag("editTask")
        // The filters sit behind their button where the bar has no room for them (phone list, tablet top bar).
        if (has("taskListBar") || !has("showDone")) compose.onNodeWithTag("taskFilters").performClick()
        compose.waitForTag("showDone")
        compose.onNodeWithTag("showDone").performScrollTo().performClick()
        val checkbox = hasContentDescription(title)
        compose.onNodeWithTag("taskList").performScrollToNode(checkbox)
        compose.onNode(checkbox and SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, text(R.string.kb_task_open)))
            .assertIsOff().performClick()
        compose.waitForText(text(R.string.kb_checked_off))
        compose.waitForTag("editTask")
        compose.onNodeWithTag("taskList").performScrollToNode(checkbox)
        compose.onNode(checkbox and SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, text(R.string.kb_task_done)))
            .assertIsOn()
    }

    @Test
    fun overdueHasWordsAndTheDateOpensThePicker() {
        val day = LocalDate.now().minusDays(1)
        runBlocking { library.repository.know { todoAdd("todo.txt", "Return library books due:$day") } }
        show(true)
        openAll()
        compose.onNodeWithTag("taskList").performScrollToNode(hasTestTag("editTask"))
        compose.onNodeWithTag("editTask").assertTextContains(text(R.string.kb_overdue), substring = true).performScrollTo().performClick()
        compose.waitForTag("taskPicker")
    }

    @Test fun largeArabicTilesMirrorWithinThePhonePane() {
        show(true, "ar", scale = 2f)
        compose.waitForTag("taskTileToday")
        if (compose.onAllNodesWithTag("taskTileGrid").fetchSemanticsNodes().isEmpty()) return
        val pane = compose.onNodeWithTag("taskOverview").fetchSemanticsNode().boundsInRoot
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

    @Test fun summaryTilesNeverOverlapAtDoubleText() = tilesStayApart(2f)
    @Test fun summaryTilesNeverOverlap() = tilesStayApart(null)

    /** Every summary tile stays inside the list, apart from the others, and its count never covers its icon. */
    private fun tilesStayApart(scale: Float?) {
        show(true, scale = scale)
        compose.waitForTag("taskTileToday")
        // The phone overview shows them as a grid; wider panes as rows above the list.
        val paneTag = if (has("taskTileGrid")) "taskOverview" else "taskList"
        if (paneTag == "taskList") compose.onNodeWithTag("taskList").performScrollToNode(hasTestTag("taskTileRow"))
        val pane = compose.onNodeWithTag(paneTag).fetchSemanticsNode().boundsInRoot
        val names = listOf("Today", "Upcoming", "Flagged", "All", "Done")
        val tiles = names.map { name ->
            val tile = compose.onNodeWithTag("taskTile$name").fetchSemanticsNode().boundsInRoot
            assertTrue("$name inside the list", tile.left >= pane.left - 1f && tile.right <= pane.right + 1f)
            val icon = compose.onNodeWithTag("taskTileIcon$name", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
            val count = compose.onNodeWithTag("taskTileCount$name", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
            assertTrue("$name count over its icon", !icon.overlaps(count))
            assertTrue("$name count inside its tile", count.left >= tile.left - 1f && count.right <= tile.right + 1f)
            // At normal text the phone's count sits beside the icon, so the tile is as low as the board's (one line).
            if (scale == null && paneTag == "taskOverview") {
                assertTrue("$name count beside its icon", count.top < icon.bottom && count.left > icon.right)
                val density = compose.onNodeWithTag("taskTile$name").fetchSemanticsNode().layoutInfo.density.density
                assertTrue("$name tile ${tile.height / density} dp high", tile.height / density <= 104f)
            }
            tile
        }
        for (i in tiles.indices) for (j in i + 1 until tiles.size) {
            assertTrue("${names[i]} overlaps ${names[j]}", !tiles[i].overlaps(tiles[j]))
        }
    }

    /** Beside the list only when the pane keeps the list its room; otherwise a page with Back, at any orientation. */
    @Test fun inspectorPlacementFollowsThePaneWidth() {
        runBlocking { library.repository.know { todoAdd("todo.txt", "Read chapter due:${LocalDate.now()}") } }
        show(true)
        openAll()
        compose.onNodeWithTag("taskList").performScrollToNode(hasText("Read chapter", substring = true))
        compose.onNodeWithText("Read chapter", substring = true, useUnmergedTree = true).performScrollTo().performClick()
        compose.waitForTag("taskInspector")
        val node = compose.onNodeWithTag("tasksScreen").fetchSemanticsNode()
        val density = node.layoutInfo.density
        val paneDp = node.size.width / density.density
        val beside = paneDp >= 360f + 480f * density.fontScale
        val pane = node.boundsInRoot
        val inspector = compose.onNodeWithTag("taskInspector").fetchSemanticsNode().boundsInRoot
        if (beside) {
            val list = compose.onNodeWithTag("taskList").fetchSemanticsNode().boundsInRoot
            assertTrue(list.right <= inspector.left || inspector.right <= list.left)
        } else {
            assertTrue("full page", inspector.width >= pane.width - 1f)
            compose.onNodeWithTag("taskInspectorClose").assertIsDisplayed().performClick()
            compose.waitForNoTag("taskInspector")
        }
    }

    @Test fun markdownStepsFollowRenamesAndKeepNestedLines() {
        val repo = library.repository
        val note = repo.library.createNote("", "Lab")
        repo.library.openNote(note.path).apply {
            setText("- [ ] Spectrum [due:: ${LocalDate.now()}]\n  - [ ] Plot\n    Keep this line\n")
            save()
        }
        show(true, "en")
        openAll()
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
        val window = compose.activity.window
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme(darkTheme = false) {
                    SystemBarIcons(window)
                    TasksScreen(repo, { _, _ -> }, Modifier.background(LocalInkColors.current.surfaceGrouped).systemBarsPadding())
                }
            }
        }
        // The eyebrow shows it in upper case, as the board's `m-over`.
        compose.waitForTag("retryTasks")
        compose.onNodeWithTag("tasksSubtitle").assertTextContains(text(R.string.kb_action_failed), ignoreCase = true)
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

    @Test fun overviewPositionSurvivesCancelledAndCompletedBack() {
        seedViews((1..12).map { TaskGroups.SavedView("Reading $it", TaskFilter(query = "Chapter $it")) })
        show(true)
        compose.waitForTag("taskTileToday")
        if (!has("taskTileGrid")) return
        val overview = compose.onNodeWithTag("taskOverview")
        overview.performScrollToNode(hasTestTag("taskShortcutReminders"))
        val row = compose.onNodeWithTag("taskShortcutReminders").performScrollTo()
        val before = row.fetchSemanticsNode().positionInRoot.y
        row.performClick()
        compose.waitForTag("taskActiveShortcut")
        compose.onNodeWithTag("taskOverview").assertDoesNotExist()
        val dispatcher = compose.activity.onBackPressedDispatcher
        fun startBack() {
            compose.runOnIdle { dispatcher.dispatchOnBackStarted(BackEventCompat(0f, 60f, 0f, BackEventCompat.EDGE_LEFT)) }
            compose.runOnIdle { dispatcher.dispatchOnBackProgressed(BackEventCompat(80f, 60f, .5f, BackEventCompat.EDGE_LEFT)) }
        }
        startBack()
        compose.runOnIdle { dispatcher.dispatchOnBackCancelled() }
        compose.onNodeWithTag("taskListBar").assertIsDisplayed()
        startBack()
        compose.runOnIdle { dispatcher.onBackPressed() }
        compose.waitForTag("taskShortcutReminders")
        assertEquals(before, row.fetchSemanticsNode().positionInRoot.y, 1f)
        row.performClick()
        compose.waitForTag("taskListBar")
        compose.runOnIdle { dispatcher.onBackPressed() }
        compose.waitForTag("taskShortcutReminders")
        assertEquals(before, row.fetchSemanticsNode().positionInRoot.y, 1f)
    }

    @Test fun textFilesReturnToTheOverview() {
        show(true)
        compose.waitForTag("taskTileToday")
        if (!has("taskTileGrid")) return
        for ((entry, screen) in listOf("taskShortcutTodo" to "todoScreen", "taskShortcutCalendar" to "calendarScreen")) {
            compose.onNodeWithTag("taskOverview").performScrollToNode(hasTestTag(entry))
            compose.onNodeWithTag(entry).performScrollTo().performClick()
            compose.waitForTag(screen)
            compose.onNodeWithTag("taskListBack").performClick()
            compose.waitForTag("taskOverview")
        }
    }

    @Test fun onlyPendingMutedRemindersShowTheDismissibleNotice() {
        val today = LocalDate.now()
        runBlocking { library.repository.know { todoAdd("todo.txt", "Old rem:${today.minusDays(1)}T08:30") } }
        show(true)
        openAll()
        compose.onNodeWithTag("notificationsOff").assertDoesNotExist()
        runBlocking { library.repository.know { todoAdd("todo.txt", "Visit due:$today rem:${today.plusDays(1)}T08:30") } }
        compose.runOnIdle { library.repository.changed() }
        compose.waitForText("Visit")
        val channel = context.getSystemService(android.app.NotificationManager::class.java)?.getNotificationChannel(Reminders.CHANNEL)
        if (KnowledgeSettings.forApp(context).bool(KnowledgeSettings.REMIND_HERE) &&
            (!Reminders.notificationsOn(context) || channel?.importance == android.app.NotificationManager.IMPORTANCE_NONE)) {
            compose.waitForTag("notificationsOff")
            compose.onNodeWithTag("openNotificationSettings").assertExists()
            compose.onNodeWithTag("closeNotificationsOff").performScrollTo().performClick()
            compose.waitForNoTag("notificationsOff")
            restoration.emulateSavedInstanceStateRestore()
            compose.waitForTag("quickTaskText")
            compose.onNodeWithTag("notificationsOff").assertDoesNotExist()
        } else compose.onNodeWithTag("notificationsOff").assertDoesNotExist()
    }

    private fun week(shot: ReadingShot, scale: Float = 1f) {
        val today = LocalDate.now()
        val arabic = shot == ReadingShot.Arabic
        val first = if (arabic) "مراجعة الملاحظات" else "Review notes"
        val next = if (arabic) "قراءة الفصل" else "Read chapter"
        seedViews(listOf(TaskGroups.SavedView(if (arabic) "القراءة" else "Reading", TaskFilter(query = next))))
        runBlocking {
            library.repository.know {
                todoAdd("todo.txt", "(A) $first due:$today")
                todoAdd("todo.txt", "$next due:${today.plusDays(1)} rem:${today.plusDays(1)}T09:00")
                todoAdd("todo.txt", (if (arabic) "تسليم التقرير" else "Hand in lab report") + " due:$today")
                todoAdd("todo.txt", (if (arabic) "حجز المكتبة" else "Reserve a study room") + " due:$today")
                todoAdd("todo.txt", (if (arabic) "دفع رسوم الطباعة" else "Pay the lab printing fee") + " due:$today")
                calendarAdd("calendar.txt", today.toString(), if (arabic) "اجتماع المختبر" else "Lab meeting")
            }
        }
        show(true, if (arabic) "ar" else "en", shot == ReadingShot.Dark, scale)
        compose.waitForTag("taskTileToday")
        fun capture(name: String) {
            if (InstrumentationRegistry.getArguments().getString("lumenShots") != "true") return
            compose.waitForIdle()
            compose.onRoot().captureToImage()
            shot.save("round-8", if (scale == 2f) "$name-200" else name)
        }
        val list = compose.onNodeWithTag("taskList")
        val phone = has("taskTileGrid")
        if (phone) {
            compose.onNodeWithTag("quickTaskAdd").assertDoesNotExist()
            compose.onNodeWithTag("taskWeek").assertDoesNotExist()
            capture("tasks-summary")
        }
        compose.onNodeWithTag("taskTileToday").performScrollTo().performClick()
        compose.waitForTag("quickTaskText")
        if (phone) {
            compose.onNodeWithTag("taskTileGrid").assertDoesNotExist()
            compose.onNodeWithTag("taskChipToday").assertIsDisplayed()
            compose.onNodeWithText(first).assertIsDisplayed()
            compose.onNodeWithTag("newButton").assertDoesNotExist()
        }
        capture("tasks")
        compose.onNodeWithTag("quickTaskText").performTextInput(if (arabic) "اتصل غدا 9:00 !" else "Call the dentist tomorrow 9:00 !")
        compose.waitForTag("quickTaskPreview")
        compose.runOnIdle { focus.clearFocus(force = true) }
        val decor = compose.activity.window.decorView
        compose.waitUntil(5_000) {
            androidx.core.view.ViewCompat.getRootWindowInsets(decor)
                ?.isVisible(androidx.core.view.WindowInsetsCompat.Type.ime()) != true
        }
        list.performScrollToIndex(0)
        capture("tasks-quick-add")
        if (!phone) {
            compose.onNodeWithTag("tasksSubtitle").assertDoesNotExist()
            compose.onNodeWithTag("taskWeek").assertDoesNotExist()
            compose.onNodeWithTag("taskShortcutReminders").assertDoesNotExist()
            return
        }
        compose.onNodeWithTag("quickTaskText").performTextReplacement("")
        compose.runOnIdle { focus.clearFocus(force = true) }
        compose.onNodeWithTag("taskScopes").performScrollToNode(hasTestTag("taskChipUpcoming"))
        compose.onNodeWithTag("taskChipUpcoming").performClick()
        compose.onNodeWithTag("taskWeekToggle").performScrollTo().performClick()
        val day = compose.onNodeWithTag("taskDay$today")
        day.performScrollTo().performClick()
        compose.waitForTag("taskActiveShortcut")
        compose.onNodeWithTag("taskWeek").assertDoesNotExist()
        capture("tasks-day")
        restoration.emulateSavedInstanceStateRestore()
        compose.waitForTag("taskActiveShortcut")
        list.performScrollToNode(hasText(first, substring = true))
        compose.onNodeWithText(next, substring = true).assertDoesNotExist()
        compose.onNodeWithTag("taskListBack").performClick()
        compose.waitForTag("taskOverview")
        compose.onNodeWithTag("taskOverview").performScrollToNode(hasTestTag("taskShortcutReminders"))
        compose.onNodeWithTag("taskShortcutReminders").performScrollTo().performClick()
        compose.waitForTag("taskActiveShortcut")
        capture("tasks-reminders")
        list.performScrollToNode(hasText(next, substring = true))
        compose.onNodeWithText(first, substring = true).assertDoesNotExist()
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
        seedViews(listOf(TaskGroups.SavedView("Reading", TaskFilter(query = "Read"))))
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
        val numbers = java.text.NumberFormat.getIntegerInstance(Locale.forLanguageTag(language))
        compose.onNodeWithTag("taskTileAll").assertTextContains(numbers.format(2))
        capture("summary")
        val phone = has("taskTileGrid")
        if (phone) {
            val overview = compose.onNodeWithTag("taskOverview")
            overview.performScrollToNode(hasTestTag("taskShortcutView"))
            compose.onNodeWithTag("taskShortcutView").performScrollTo().assertIsDisplayed()
            capture("shortcuts")
            compose.onNodeWithTag("taskShortcutView").performClick()
            compose.waitUntil(5_000) { TaskViews.current == "Reading" }
            compose.waitForTag("taskListBar")
            compose.onNodeWithTag("taskList").performScrollToNode(hasText("Read chapter", substring = true))
            compose.onNodeWithTag("taskListBack").performClick()
            compose.waitForTag("taskOverview")
            overview.performScrollToIndex(0)
        }
        compose.onNodeWithTag("taskTileUpcoming").assertTextContains(numbers.format(1)).performScrollTo().performClick()
        compose.onNodeWithTag("taskList").performScrollToIndex(0)
        if (phone) compose.onNodeWithTag("taskChipUpcoming").assertIsDisplayed()
        else compose.onNodeWithTag("taskTileUpcoming").assertIsSelected()
        compose.onNodeWithTag("taskList").performScrollToNode(hasText("Read chapter", substring = true))
        compose.onNodeWithText("Read chapter", substring = true).performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("Review notes", substring = true).assertDoesNotExist()
        // The middle of the merged row can fall on its separate date action.
        compose.onNodeWithText("Read chapter", substring = true, useUnmergedTree = true)
            .performScrollTo().assertIsDisplayed().performClick()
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
        if (phone && compose.onAllNodesWithTag("taskInspectorClose").fetchSemanticsNodes().isNotEmpty()) {
            // The phone shows the inspector as a page of its own; Close goes back to the list.
            compose.onNodeWithTag("taskInspectorClose").performClick()
            compose.waitForNoTag("taskInspector")
            compose.waitForTag("taskList")
        } else if (compose.onAllNodesWithTag("taskInspectorClose").fetchSemanticsNodes().isNotEmpty()) {
            val pane = compose.onNodeWithTag("tasksScreen").fetchSemanticsNode().boundsInRoot
            val inspector = compose.onNodeWithTag("taskInspector").fetchSemanticsNode().boundsInRoot
            if (inspector.width >= pane.width - 1f) {
                // A pane too narrow for list and inspector side by side (tablet portrait) shows the task as a page.
                compose.onNodeWithTag("taskInspectorClose").performClick()
                compose.waitForNoTag("taskInspector")
                compose.waitForTag("taskList")
            } else {
                val list = compose.onNodeWithTag("taskList").fetchSemanticsNode().boundsInRoot
                assertTrue(list.right <= inspector.left || inspector.right <= list.left)
                compose.onNodeWithTag("taskTileToday").performScrollTo().performClick()
                compose.waitForNoTag("taskInspector")
            }
        }
    }
}
