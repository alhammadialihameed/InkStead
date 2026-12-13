// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import android.view.ContextThemeWrapper
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import java.time.LocalDate
import java.util.Locale
import kotlinx.coroutines.runBlocking
import org.inkstead.app.knowledge.TaskFilter
import org.inkstead.app.knowledge.know
import org.inkstead.app.lumen.today.TodayPlace
import org.inkstead.app.lumen.today.weekOf
import org.inkstead.app.study.StudyScreen
import org.inkstead.app.tasks.Reminders
import org.inkstead.app.tasks.TasksScreen
import org.inkstead.app.ui.AppLayout
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.LocalNewAsFab
import org.inkstead.app.ui.LocalNewInRail
import org.inkstead.app.ui.SearchScreen
import org.inkstead.app.ui.SearchState
import org.inkstead.app.ui.TestWindow
import org.inkstead.app.ui.waitForTag
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class DailyDesignTest {
    @get:Rule val compose = createComposeRule()
    private val fixture = FlowLibrary("daily-design")
    private val repository = fixture.repository
    private val today = LocalDate.now()
    private val tomorrow = today.plusDays(1)

    private val pendingPermission = Reminders.askPermissions

    @After fun cleanUp() {
        // This isolated Tasks screen has no permission host to consume the first reminder request.
        compose.runOnIdle { Reminders.askPermissions = pendingPermission }
        fixture.delete()
    }

    private fun shots(area: LumenArea, ready: String, check: (ReadingShot) -> Unit = {}) {
        val settings = AppSettings.inMemory().also { it.lumen.set(area, true) }
        var mode by mutableStateOf(ReadingShot.Light)
        compose.setContent {
            val tablet = TestWindow.layout == AppLayout.Sidebar
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalNewAsFab provides !tablet,
                LocalNewInRail provides tablet,
            ) {
                key(mode) {
                    mode.Theme {
                        // The real frame owns the system insets and the New action.
                        Box(Modifier.systemBarsPadding()) {
                            when (area) {
                                LumenArea.Tasks -> {
                                    // Task dates also read strings from the host context.
                                    val host = LocalContext.current
                                    val config = LocalConfiguration.current
                                    val localized = remember(host, config) {
                                        ContextThemeWrapper(host, 0).apply { applyOverrideConfiguration(config) }
                                    }
                                    CompositionLocalProvider(LocalContext provides localized) {
                                        TasksScreen(repository, onOpenPath = { _, _ -> })
                                    }
                                }
                                LumenArea.Today -> TodayPlace(repository, onOpenPath = { _, _ -> })
                                LumenArea.Search -> SearchScreen(repository, remember { SearchState("physics") }, onOpenHit = {}, onOpen = {})
                                LumenArea.Study -> StudyScreen(repository, remember { SnackbarHostState() }, {}, { _, _ -> })
                                else -> error("Unexpected screen")
                            }
                        }
                    }
                }
            }
        }
        for (shot in ReadingShot.entries) {
            compose.runOnIdle { mode = shot }
            if (area == LumenArea.Tasks) {
                compose.waitUntil(30_000) {
                    compose.onAllNodesWithTag("taskTileGrid").fetchSemanticsNodes().isNotEmpty() ||
                        compose.onAllNodesWithTag(ready).fetchSemanticsNodes().isNotEmpty()
                }
                if (compose.onAllNodesWithTag("taskTileGrid").fetchSemanticsNodes().isNotEmpty()) {
                    compose.waitForTag("taskTileToday")
                    compose.onNodeWithTag("taskTileToday").performScrollTo().performClick()
                }
            }
            compose.waitForTag(ready, 30_000)
            check(shot)
            compose.waitForIdle()
            // Wait for this frame to reach the surface before taking the whole window.
            compose.onRoot().captureToImage()
            shot.save("daily", area.name.lowercase())
        }
    }

    @Test fun quickTask() {
        runBlocking { repository.know { todoAdd("todo.txt", "(A) Check data +Physics due:$today rem:${today}T16:30") } }
        shots(LumenArea.Tasks, "quickTaskText") { shot ->
            val text = if (shot == ReadingShot.Arabic) "غدا اتصل بسارة 9:00 ! +Physics @lab" else "Tomorrow call Sara 9:00 ! +Physics @lab"
            if (shot == ReadingShot.Arabic) compose.onNodeWithText("Today").assertDoesNotExist()
            val field = compose.onNodeWithTag("quickTaskText")
            field.performTextInput("$text due:$today")
            compose.onNodeWithTag("quickTaskAdd").assertIsNotEnabled()
            field.performTextClearance()
            field.performTextInput(text)
            compose.onNodeWithTag("quickTaskPreview").assertTextContains(tomorrow.toString(), substring = true)
                .assertTextContains("09:00", substring = true).assertTextContains("@lab", substring = true)
        }
        compose.onNodeWithTag("quickTaskText").performImeAction()
        compose.waitUntil(10_000) {
            runBlocking { repository.know { tasks(TaskFilter()).any { it.due == tomorrow.toString() } } }
        }
        val added = runBlocking { repository.know { tasks(TaskFilter()).single { it.due == tomorrow.toString() } } }
        assertEquals(1, added.priority)
        assertEquals("$tomorrow 09:00", added.reminder)
        assertTrue(added.text.contains("اتصل بسارة"))
    }

    @Test fun dailyNote() {
        shots(LumenArea.Today, "todayLumenEmpty") { shot ->
            val locale = if (shot == ReadingShot.Arabic) Locale.forLanguageTag("ar") else Locale.ENGLISH
            val other = weekOf(today, locale).first { it != today }
            compose.onNodeWithTag("week-$other").performScrollTo().performClick()
            compose.onNodeWithTag("week-$today").performScrollTo().performClick()
            compose.waitForTag("todayLumenEmpty")
            compose.onNodeWithTag("dailyLine").performTextInput("Physics lab")
        }
        runBlocking { assertTrue(repository.know { dailyNoteDates(today.toString().take(7)) }.isEmpty()) }
        compose.onNodeWithTag("dailyAppend").performScrollTo().performClick()
        compose.waitForTag("openDaily")
        val item = runBlocking { repository.know { dailyNote(today.toString()) } }
        assertTrue(repository.library.openNote(item.path).text().endsWith("Physics lab\n"))
    }

    @Test fun study() {
        val note = repository.library.createNote("", "Physics")
        repository.library.openNote(note.path).apply {
            setText("#flashcards/Physics\n\nWork::Force times distance\n\nPower::Work per unit time\n")
            save()
        }
        shots(LumenArea.Study, "studyStart") { compose.onNodeWithTag("studyPractice").assertExists() }
        compose.onNodeWithTag("studyPractice").performScrollTo().performClick()
    }

    @Test fun search() {
        val folder = repository.library.createFolder("", "Course")
        val note = repository.library.createNote(folder.path, "Physics")
        repository.library.openNote(note.path).apply { setText("Physics lab #experiment"); save() }
        shots(LumenArea.Search, "lumenSearchCount") {
            compose.waitForTag("filter-folder")
            compose.onNodeWithTag("filter-date").assertExists()
        }
    }
}
