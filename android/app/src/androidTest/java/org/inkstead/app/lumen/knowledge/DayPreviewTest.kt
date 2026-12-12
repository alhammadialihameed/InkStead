// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.knowledge

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import java.time.LocalDate
import org.inkstead.app.R
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.encryption.EncryptionBridge
import org.inkstead.app.knowledge.DailyNoteHeader
import org.inkstead.app.knowledge.knowledge
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FlowLibrary
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.text
import org.inkstead.app.ui.waitForTag
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

class DayPreviewTest {
    @get:Rule val compose = createComposeRule()
    private val fixture = FlowLibrary("day-preview")

    @After fun cleanUp() = fixture.delete()

    @Test fun exactRemovalMatchesPreviewAndLeavesChildrenAndLockedNotesAlone() {
        val library = fixture.repository.library
        fun tagged(name: String, tag: String): String {
            val path = library.createNote("", name).path
            library.openNote(path).apply { setText(tag); save() }
            return path
        }
        val exact = tagged("Book", "#reading")
        val child = tagged("Research", "#reading/research")
        val locked = tagged("Private", "#reading")
        val encryption = requireNotNull(EncryptionBridge.support?.service(library))
        encryption.setUp("correct horse battery staple", recoveryCode = false)
        val encrypted = encryption.encrypt(locked)
        encryption.lock()
        val preview = library.removeTagEverywhere("reading", subtree = false, preview = true)
        assertEquals(1, preview.matched)
        assertEquals(listOf(encrypted.path), preview.locked)
        val result = library.removeTagEverywhere("reading", subtree = false, preview = false)
        assertEquals(preview.matched, result.changed.size)
        assertEquals(listOf(exact), result.changed)
        assertEquals(preview.locked, result.locked)
        assertEquals("#reading/research", library.openNote(child).text())
    }

    @Test fun nextDayKeepsTheAgendaWhenTheNoteIsLocked() {
        val repository = fixture.repository
        val today = LocalDate.now()
        val tomorrow = today.plusDays(1).toString()
        val current = repository.knowledge.dailyNote(today.toString())
        val next = repository.knowledge.dailyNote(tomorrow)
        repository.library.openNote(next.path).apply { setText("Private entry"); save() }
        repository.knowledge.calendarAdd("calendar.txt", tomorrow, "09:00 Seminar")
        val encryption = requireNotNull(EncryptionBridge.support?.service(repository.library))
        encryption.setUp("correct horse battery staple", recoveryCode = false)
        encryption.encrypt(next.path)
        encryption.lock()
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Knowledge, true) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme {
                    Column { DailyNoteHeader(repository, current.path, today) { error("Preview should not navigate") } }
                }
            }
        }
        compose.onNodeWithTag("dailyNext").performClick()
        compose.waitForTag("dayCounts")
        compose.onNodeWithText(text(R.string.lk_day_locked)).assertIsDisplayed()
        compose.onNodeWithText("Seminar", substring = true).assertIsDisplayed()
        compose.onNodeWithText("Private entry", substring = true).assertDoesNotExist()
        compose.onNodeWithTag("dailyCreate").assertDoesNotExist()
        compose.onNodeWithTag("dailyOpen").assertDoesNotExist()
    }
}
