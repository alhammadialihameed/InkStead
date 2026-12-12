// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.graphics.Bitmap
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import kotlinx.coroutines.runBlocking
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.knowledge.know
import org.inkstead.app.lumen.LumenArea
import org.junit.After
import org.junit.Rule
import org.junit.Test

class RoundSevenADeviceTest {
    @get:Rule val compose = createComposeRule()
    private val library = FlowLibrary("round-seven-a")
    private val settings = AppSettings.inMemory().apply { LumenArea.entries.forEach { lumen.set(it, true) } }

    @After fun cleanUp() = library.delete()

    private fun shot(name: String) {
        if (InstrumentationRegistry.getArguments().getString("lumenShots") != "true") return
        compose.waitForIdle()
        val device = InstrumentationRegistry.getInstrumentation()
        val dir = File(device.targetContext.filesDir, "lumen-review/round-7a").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use {
            device.uiAutomation.takeScreenshot().compress(Bitmap.CompressFormat.PNG, 100, it)
        }
    }

    @Test fun searchReturnsToOrigin() {
        runBlocking { library.repository.know { todoAdd("todo.txt", "Read") } }
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides library.repository, LocalAppSettings provides settings) {
                InksteadTheme { AppFrame(AppLayout.BottomBar) { CoreBridge.Version("9.9.9", isNative = true) } }
            }
        }
        for (tab in listOf("Tasks", "Study", "Voice", "Today")) {
            compose.waitForTag("tab-$tab")
            val origin = compose.onNodeWithTag("tab-$tab")
            origin.performClick()
            compose.waitForTag("topSearch")
            compose.onNodeWithTag("topSearch").performClick()
            compose.waitForTag("searchField")
            shot("search-from-$tab")
            compose.onNodeWithTag("placeBack").performClick()
            compose.waitForNoTag("searchField")
            origin.assertIsSelected()
        }
    }

    @Test fun undoTodayTask() {
        val today = java.time.LocalDate.now()
        runBlocking { library.repository.know { todoAdd("todo.txt", "Read due:$today") } }
        compose.setContent {
            InksteadTheme { org.inkstead.app.lumen.today.TodayLumen(library.repository, { _, _ -> }) }
        }
        compose.waitForText("Read")
        val checkbox = compose.onNode(hasContentDescription("Read") and isToggleable())
        checkbox.performScrollTo().performClick()
        compose.waitForText(text(R.string.undo))
        shot("today-undo")
        compose.onNodeWithText(text(R.string.undo)).performClick()
        compose.waitUntil(10000) {
            runBlocking { library.repository.know { tasks(org.inkstead.app.knowledge.TaskFilter()).any { it.text == "Read" } } }
        }
    }

    @Test fun failedTodaySourceOffersRetry() {
        val retrying = androidx.compose.runtime.mutableStateOf(false)
        compose.setContent {
            InksteadTheme {
                org.inkstead.app.lumen.today.TodayReadStatus(R.string.lumen_today_tasks, retrying.value, "Tasks") {
                    retrying.value = true
                }
            }
        }
        shot("today-tasks-failed")
        compose.onNodeWithTag("todayRetryTasks").performClick()
        compose.onNodeWithText(text(R.string.round7_reading)).assertIsDisplayed()
        shot("today-tasks-reading")
    }

    @Test fun todayFilterCountsOnlyMatchingNotes() {
        val today = java.time.LocalDate.now()
        runBlocking {
            library.repository.know {
                todoAdd("todo.txt", "Read due:$today")
                todoAdd("todo.txt", "Review due:${today.plusDays(1)}")
            }
        }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { org.inkstead.app.tasks.TasksScreen(library.repository, { _, _ -> }) }
            }
        }
        compose.waitForTag("taskTileToday")
        compose.onNodeWithTag("taskTileToday").performClick()
        val expected = InstrumentationRegistry.getInstrumentation().targetContext.getString(R.string.kb_open_from_sources, 1, 1)
        compose.waitForText(expected)
        shot("tasks-today-count")
    }

    @Test fun coldLibraryRead() {
        compose.setContent { InksteadTheme { LibraryProgress() } }
        compose.onNodeWithTag("libraryReading").assertIsDisplayed()
        compose.onNodeWithText(text(R.string.library_loading)).assertIsDisplayed()
        shot("library-reading")
    }
}
