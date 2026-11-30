// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.R
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.tasks.CalendarTxtScreen
import org.inkstead.app.tasks.TodoTxtScreen
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.time.LocalDate
import java.time.format.DateTimeFormatter

/** Flow 9's owner-kept rows on the stub library: a missing todo.txt is made from its screen; calendar.txt's Go to a date. */
@RunWith(AndroidJUnit4::class)
class OwnerKeptTasksUiTest {
    @get:Rule
    val compose = createComposeRule()

    private val knowledge by lazy { KnowledgeSettings.forApp(InstrumentationRegistry.getInstrumentation().targetContext) }

    @Test
    fun aMissingTodoTxtIsCreated() {
        val repository = InkRepository.inMemory()
        compose.setContent { InksteadTheme { TodoTxtScreen(repository, "Lists/todo.txt", onBack = null, onOpenPath = { _, _ -> }) } }
        compose.waitForTag("todoMissing")
        compose.onNode(hasText(text(R.string.todo_create))).performClick()
        compose.waitForNoTag("todoMissing")
    }

    @Test
    fun aMissingTodoTxtCanBeInAnotherFolder() {
        val before = knowledge[KnowledgeSettings.TODO_PATH]
        try {
            compose.setContent { InksteadTheme { TodoTxtScreen(InkRepository.inMemory(), "Lists/todo.txt", onBack = null, onOpenPath = { _, _ -> }) } }
            // A folder gets todo.txt; a .txt is used as typed.
            listOf("Planner" to "Planner/todo.txt", "Planner/tasks.txt" to "Planner/tasks.txt").forEach { (typed, kept) ->
                compose.waitForTag("todoUseAnother")
                compose.onNodeWithTag("todoUseAnother").performClick()
                compose.waitForTag("promptField")
                compose.onNodeWithTag("promptField").performTextReplacement(typed)
                compose.onNodeWithTag("promptConfirm").performClick()
                compose.waitForNoTag("promptField")
                assertEquals(kept, knowledge[KnowledgeSettings.TODO_PATH])
            }
        } finally {
            knowledge.set(KnowledgeSettings.TODO_PATH, before)
        }
    }

    /** The system's date picker is outside the app's semantics, so the test answers in its place. */
    @Test
    fun theCalendarGoesToADate() {
        val before = knowledge[KnowledgeSettings.CALENDAR_VIEW]
        try {
            // Go to a date is in the week and month views.
            knowledge.set(KnowledgeSettings.CALENDAR_VIEW, "month")
            val date = LocalDate.of(2031, 3, 15)
            compose.setContent {
                InksteadTheme { CalendarTxtScreen(InkRepository.inMemory(), "calendar.txt", onBack = null, askDate = { _, _, onDate -> onDate(date) }) }
            }
            compose.waitForText(text(R.string.calendar_go_to_date))
            compose.onNode(hasText(text(R.string.calendar_go_to_date))).performClick()
            val locale = InstrumentationRegistry.getInstrumentation().targetContext.resources.configuration.locales[0]
            compose.waitForText(date.format(DateTimeFormatter.ofPattern("LLLL yyyy", locale)))
        } finally {
            knowledge.set(KnowledgeSettings.CALENDAR_VIEW, before)
        }
    }
}
