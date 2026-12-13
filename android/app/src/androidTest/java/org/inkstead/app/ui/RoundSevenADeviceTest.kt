// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.graphics.Bitmap
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.input.key.Key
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
import org.inkstead.app.lumen.waitForDrawnText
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

    @OptIn(ExperimentalTestApi::class)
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
            if (tab == "Study" || tab == "Voice") {
                compose.waitForTag("frameMore")
                compose.onNodeWithTag("frameMore").performClick()
            }
            // Compact Tasks hosts its own search action above the overview.
            val search = if (tab == "Tasks" && TestWindow.compact) "tasksSearch" else "topSearch"
            compose.waitForTag(search)
            compose.onNodeWithTag(search).performClick()
            compose.waitForTag("searchField")
            shot("search-from-$tab")
            origin.assertIsSelected()
            compose.onNodeWithTag("searchBack").performClick()
            compose.waitForNoTag("searchField")
            origin.assertIsSelected()
            origin.performKeyInput {
                keyDown(Key.CtrlLeft)
                pressKey(Key.F)
                keyUp(Key.CtrlLeft)
            }
            compose.waitForTag("searchField")
            origin.assertIsSelected()
            compose.onNodeWithTag("searchBack").performClick()
            compose.waitForNoTag("searchField")
            origin.assertIsSelected()
        }
    }

    @Test fun undoTodayTask() {
        val today = java.time.LocalDate.now()
        runBlocking {
            library.repository.io {
                val note = openNote(createNote("", "Lab").path)
                note.replace(0, note.text().length, "- [ ] Read \uD83D\uDCC5 $today (@${today.plusDays(1)} 14:00)")
                note.save()
            }
        }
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
            runBlocking { library.repository.know { reminders(System.currentTimeMillis(), 20).any { it.path == "Lab.md" } } }
        }
    }

    @Test fun failedTodaySourceOffersRetry() {
        val retrying = androidx.compose.runtime.mutableStateOf(false)
        compose.setContent {
            InksteadTheme {
                Column(Modifier.fillMaxSize().background(org.inkstead.app.design.LocalInkColors.current.surfaceGrouped)
                    .systemBarsPadding().padding(16.dp)) {
                    org.inkstead.app.lumen.today.TodayReadStatus(R.string.lumen_today_tasks, retrying.value, "Tasks") {
                        retrying.value = true
                    }
                }
            }
        }
        compose.onNodeWithTag("todayRetryTasks").assertIsDisplayed()
        compose.onNodeWithText(text(R.string.round7_reading)).assertDoesNotExist()
        compose.waitForDrawnText(compose.onNodeWithText(text(R.string.kb_action_failed)))
        shot("today-tasks-failed")
        compose.onNodeWithTag("todayRetryTasks").performClick()
        compose.waitForDrawnText(compose.onNodeWithText(text(R.string.round7_reading)))
        shot("today-tasks-reading")
    }

    @Test fun todayFilterCountsOnlyMatchingNotes() {
        val today = java.time.LocalDate.now()
        runBlocking {
            library.repository.io {
                listOf("Read" to today, "Review" to today.plusDays(1)).forEach { (name, day) ->
                    val note = openNote(createNote("", name).path)
                    note.replace(0, note.text().length, "- [ ] $name \uD83D\uDCC5 $day")
                    note.save()
                }
            }
        }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { org.inkstead.app.tasks.TasksScreen(library.repository, { _, _ -> }) }
            }
        }
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        // The Lumen tablet title has no count line (board Tablet-Tasks): there the rows are counted.
        val wide = settings.lumen.tasks && context.resources.configuration.screenWidthDp >= 600
        fun rows(n: Int) = compose.waitUntil(10_000) { compose.onAllNodes(hasTagStarting("task-t-")).fetchSemanticsNodes().size == n }
        // Lumen counts in a plural; the overview's eyebrow in capitals, a list's bar as written (board Phone-Tasks).
        fun count(n: Int, eyebrow: Boolean = false) = if (settings.lumen.tasks) {
            context.resources.getQuantityString(R.plurals.lumen_tasks_open_from_sources, n, n, n)
                .let { if (eyebrow) it.uppercase(context.resources.configuration.locales[0]) else it }
        } else {
            context.getString(R.string.kb_open_from_sources, n, n)
        }
        if (wide) rows(2) else compose.waitForText(count(2, eyebrow = true))
        compose.onNodeWithTag("taskTileToday").performClick()
        if (wide) rows(1) else compose.waitForText(count(1))
        shot("tasks-today-count")
    }

    @Test fun coldLibraryRead() {
        compose.setContent { InksteadTheme { LibraryProgress() } }
        compose.onNodeWithTag("libraryReading").assertIsDisplayed()
        compose.onNodeWithText(text(R.string.library_loading)).assertIsDisplayed()
        shot("library-reading")
    }

    @Test fun shareHomeOffersRealCopyFormats() {
        val repo = library.repository
        runBlocking {
            repo.start()
            repo.io { createNote("", "Lab") }
        }
        val actions = org.inkstead.app.collab.CollabActions(checkNotNull(org.inkstead.app.collab.CollabBridge.support))
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme { org.inkstead.app.collab.LibrariesScreen(repo, actions, {}, {}) }
            }
        }
        compose.waitForTag("sendCopy")
        shot("share-home")
        compose.onNodeWithTag("sendCopy").performScrollTo().performClick()
        compose.waitForTag("sendCopy-Lab.md")
        compose.onNodeWithTag("sendCopy-Lab.md").performScrollTo().performClick()
        compose.onNodeWithTag("export-Markdown").assertIsDisplayed()
        shot("share-copy")
    }

    @Test fun savedNotebookUndoStaysInItsLibrary() {
        val repo = library.repository
        runBlocking {
            val item = repo.io { createNotebookIn("", "Boxes") }
            val book = repo.library.openNotebook(item.notebookId!!)
            val page = book.pages().first().id
            val handle = book.openPage(page)
            val canvas = checkNotNull(org.inkstead.app.canvas.CanvasBridge.support.page(handle))
            val box = canvas.addObject("""{"type":"checkbox","x":72,"y":96,"w":18,"h":18,"rot":0,"checked":false,"label":[]}""")
            handle.save()
            val task = org.inkstead.app.knowledge.TaskItem("box", item.path, "notebook", 0, page, "Read", objectId = box.id)
            val write = org.inkstead.app.tasks.TaskWrite(repo.library, task) {}
            fun checked(): Boolean {
                val reopened = checkNotNull(org.inkstead.app.canvas.CanvasBridge.support.page(book.openPage(page)))
                return org.inkstead.app.ink.Json.obj(reopened.objects().single { it.id == box.id }.json)["checked"] == true
            }
            write.save(true)
            check(checked())
            repo.openExisting(File(library.dir, "Other").apply { mkdirs() }.path)
            write.undo({}) { error("Undo failed") }
            check(!checked())
            check(repo.libraryRoot != library.root.path)
        }
    }
}
