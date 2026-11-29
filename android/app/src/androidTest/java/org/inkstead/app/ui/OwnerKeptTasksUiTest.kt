// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.tasks.CalendarTxtScreen
import org.inkstead.app.tasks.TodoTxtScreen
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Flow 9's owner-kept rows on the stub library: a missing todo.txt is made from its screen; calendar.txt's Go to a date. */
@RunWith(AndroidJUnit4::class)
class OwnerKeptTasksUiTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun aMissingTodoTxtIsCreated() {
        val repository = InkRepository.inMemory()
        compose.setContent { InksteadTheme { TodoTxtScreen(repository, "Lists/todo.txt", onBack = null, onOpenPath = { _, _ -> }) } }
        compose.waitForTag("todoMissing")
        compose.onNode(hasText(text(R.string.todo_create))).performClick()
        compose.waitForNoTag("todoMissing")
    }

    @Test
    fun theCalendarGoesToADate() {
        val repository = InkRepository.inMemory()
        compose.setContent { InksteadTheme { CalendarTxtScreen(repository, "calendar.txt", onBack = null) } }
        compose.waitForTag("calendarScreen")
        // The chip opens the system's date picker, which is outside the app's semantics.
        compose.waitForText(text(R.string.calendar_go_to_date))
        compose.onNode(hasText(text(R.string.calendar_go_to_date))).performClick()
        compose.waitForIdle()
        compose.onNodeWithTag("calendarScreen").assertExists()
    }
}
