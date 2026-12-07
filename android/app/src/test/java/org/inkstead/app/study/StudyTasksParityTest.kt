// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.inkstead.app.ink.InkRect
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.knowledge.TodayCalendarEvents
import org.inkstead.app.library.NoteHandle
import org.inkstead.app.library.RemoteTextEdit
import org.inkstead.app.planner.PlannerEvent
import org.inkstead.app.tasks.CalendarTxt
import org.inkstead.app.tasks.TextFiles
import org.inkstead.app.tasks.TodoGroupBy
import org.inkstead.app.tasks.TodoSort
import org.inkstead.app.tasks.TodoTxt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

class StudyTasksParityTest {

    // 1. Flow 6 — Deck presets: order, rating buttons, Revert to defaults
    @Test
    fun deckPresetsOrderButtonsAndRevertToDefaults() {
        val study = StubStudyLibrary()
        val initial = study.presets()
        assertEquals(1, initial.size)
        assertEquals(StudyPresetInfo.DEFAULT_PRESET, initial.first().name)
        assertEquals(StudyPresetInfo.ORDER_REVIEWS_FIRST, initial.first().order)
        assertEquals(4, initial.first().buttons)
        assertTrue(initial.first().isDefaultConfig)

        // Update order to mixed and rating buttons to 2
        val edited = DeckPresetSettings.withButtons(
            DeckPresetSettings.withOrder(initial.first(), StudyPresetInfo.ORDER_MIXED),
            2,
        )
        assertFalse(edited.isDefaultConfig)
        study.setPreset(edited)

        val reloaded = DeckPresetSettings.presetFor(study.presets(), StudyPresetInfo.DEFAULT_PRESET)
        assertEquals(StudyPresetInfo.ORDER_MIXED, reloaded.order)
        assertEquals(2, reloaded.buttons)

        // Preview honors the 2-button preset (Again + Good)
        val previews = study.preview("c_1", 1_000L)
        assertEquals(listOf(1, 3), previews.map { it.rating })

        // Revert to defaults resets order and buttons while preserving name & decks
        val custom = StudyPresetInfo(
            name = "Biology",
            decks = listOf("biology"),
            order = StudyPresetInfo.ORDER_NEW_FIRST,
            buttons = 2,
            newPerDay = 40,
        )
        study.setPreset(custom)
        val reverted = DeckPresetSettings.revertToDefaults(custom)
        assertEquals("Biology", reverted.name)
        assertEquals(listOf("biology"), reverted.decks)
        assertEquals(StudyPresetInfo.ORDER_REVIEWS_FIRST, reverted.order)
        assertEquals(4, reverted.buttons)
        assertEquals(20, reverted.newPerDay)
        assertTrue(reverted.isDefaultConfig)
    }

    // 2. Flow 6 — Card mark on the page: Review now
    @Test
    fun cardMarkReviewNowTargetsExactCardBlock() {
        val mark = CardMarkInfo(
            id = "c_2",
            line = 3,
            endLine = 3,
            form = "inline",
            deck = "biology/cell",
            sides = 1,
            warning = null,
        )
        val request = reviewRequestFor("Biology.md", mark)
        assertEquals("biology/cell", request.deck)
        assertEquals(MadeCards("Biology.md", "c_2", 1), request.only)

        val study = StubStudyLibrary()
        val queue = study.queue(request.deck, OnlyMade.EXTRA_NEW, 1_000L)
        val filtered = OnlyMade.filter(queue.cards, request.only!!)
        assertEquals(listOf("c_2"), filtered.map { it.id })
    }

    // 3. Flow 6 — Handwriting can't be read: Question as text
    @Test
    fun handwritingUnreadFallbackAndQuestionAsText() {
        val side = LassoSide(
            InkSelectionInfo("nb1", "p1", listOf("s1"), InkRect(0f, 0f, 100f, 40f)),
            image = null,
        )
        val draft = CardDraft(question = side, answerMode = CardDraft.AnswerMode.Type, answerText = "ATP")
        assertTrue(draft.ready(written = false))

        // Enabling conversion with empty recognition triggers unread fallback
        val unread = draft.copy(convertQuestion = true).acceptQuestionRecognition("   ")
        assertTrue(unread.questionUnread)
        assertFalse(unread.ready(written = false))

        // Tapping "Question as text" clears unread state and lets user type
        val manual = unread.useQuestionAsText()
        assertFalse(manual.questionUnread)
        assertTrue(manual.convertQuestion)
        assertFalse(manual.ready(written = false))

        val typed = manual.copy(questionText = "What makes ATP?")
        assertTrue(typed.ready(written = false))

        // Non-empty recognition populates questionText without unread state
        val recognized = draft.copy(convertQuestion = true).acceptQuestionRecognition("  Cell nucleus  ")
        assertFalse(recognized.questionUnread)
        assertEquals("Cell nucleus", recognized.questionText)
        assertTrue(recognized.ready(written = false))
    }

    // 4. Flow 6 — Study timer presets (Focus 25, Break 5, Long 15, Stopwatch)
    @Test
    fun studyTimerPresetsStartMatchingCorePhases() {
        val settings = TimerSettingsInfo(focusMin = 25, shortMin = 5, longMin = 15)
        assertEquals(
            listOf("Focus 25", "Break 5", "Long 15", "Stopwatch"),
            StudyTimerPreset.entries.map { it.label(settings) },
        )
        assertEquals(
            listOf("focus", "short-break", "long-break", "stopwatch"),
            StudyTimerPreset.entries.map { it.phase },
        )

        val study = StubStudyLibrary()
        val now = 10_000L
        for (preset in StudyTimerPreset.entries) {
            val state = study.timerStart(preset.phase, "Biology", now)
            assertTrue(state.running)
            assertEquals(preset.phase, state.phase)
            assertEquals("Biology", state.subject)
            when (preset) {
                StudyTimerPreset.Focus -> assertEquals(25 * 60_000L, state.durationMs)
                StudyTimerPreset.ShortBreak -> assertEquals(5 * 60_000L, state.durationMs)
                StudyTimerPreset.LongBreak -> assertEquals(15 * 60_000L, state.durationMs)
                StudyTimerPreset.Stopwatch -> assertEquals(0L, state.durationMs)
            }
        }
    }

    // 5. Flow 9 — todo.txt list: Group, sort and filter (Priority, Due date, File order, project/context)
    @Test
    fun todoTxtSortGroupAndFilter() {
        val raw = """
            (B) Buy microscope +lab @errands due:2026-12-15
            (A) Draft essay +thesis @desk due:2026-12-20
            Submit form +admin @errands due:2026-12-10
            x 2026-12-06 Finished reading +thesis
        """.trimIndent()
        val tasks = TodoTxt.parse(raw)
        val today = LocalDate.of(2026, 12, 7)

        // Default priority sort (done excluded)
        val byPriority = TodoTxt.organize(tasks, sort = TodoSort.Priority, today = today).single().tasks
        assertEquals(listOf(1, 0, 2), byPriority.map { it.line })

        // Due date sort
        val byDue = TodoTxt.organize(tasks, sort = TodoSort.DueDate, today = today).single().tasks
        assertEquals(listOf(2, 0, 1), byDue.map { it.line })

        // File order sort
        val byFile = TodoTxt.organize(tasks, sort = TodoSort.FileOrder, today = today).single().tasks
        assertEquals(listOf(0, 1, 2), byFile.map { it.line })

        // Project filter
        val onlyThesis = TodoTxt.organize(tasks, project = "thesis", showDone = true, today = today).single().tasks
        assertEquals(listOf(1, 3), onlyThesis.map { it.line })

        // Group by project
        val groupedByProject = TodoTxt.organize(tasks, sort = TodoSort.FileOrder, groupBy = TodoGroupBy.Project, today = today)
        assertEquals(listOf("+admin", "+lab", "+thesis"), groupedByProject.map { it.key })

        // Group by due date
        val groupedByDue = TodoTxt.organize(tasks, sort = TodoSort.DueDate, groupBy = TodoGroupBy.DueDate, today = today)
        assertEquals(listOf("2026-12-10", "2026-12-15", "2026-12-20"), groupedByDue.map { it.key })
    }

    // 6. Flow 9 — Create todo.txt / Use another folder
    @Test
    fun todoTxtMissingCreatesOnlyWhenCertainlyMissingAndResolvesFolders() {
        assertEquals("todo.txt", TodoTxt.pathInFolder(""))
        assertEquals("Work/todo.txt", TodoTxt.pathInFolder("Work"))
        assertEquals("Work/Q4/todo.txt", TodoTxt.pathInFolder("/Work/Q4/"))

        var createdPath: String? = null
        val fakeStore = object : TextFiles.Store {
            override fun open(path: String): NoteHandle = throw java.io.FileNotFoundException(path)
            override fun certainlyMissing(path: String): Boolean = path == "Work/todo.txt"
            override fun create(path: String): NoteHandle {
                createdPath = path
                return FakeNoteHandle()
            }
        }
        assertEquals(TextFiles.Read.Missing, TextFiles.read(fakeStore, "Work/todo.txt"))
        assertTrue(TextFiles.read(fakeStore, "Other/todo.txt") is TextFiles.Read.Unreadable)

        TextFiles.openForEditing(fakeStore, "Work/todo.txt")
        assertEquals("Work/todo.txt", createdPath)
    }

    // 7. Flow 9 — calendar.txt: Go to today, Go to a date…, month view
    @Test
    fun calendarTxtParsesAndDetectsUnsortedDatesForJumpNavigation() {
        val sorted = """
            2026-12-07 Mon 09:00-10:00 Lab meeting
            2026-12-15 Tue Exam review
        """.trimIndent()
        val days = CalendarTxt.days(sorted)
        assertEquals(listOf("2026-12-07", "2026-12-15"), days.map { it.date })
        assertFalse(CalendarTxt.needsSort(sorted))

        val unsorted = """
            2026-12-15 Tue Exam review
            2026-12-07 Mon 09:00-10:00 Lab meeting
        """.trimIndent()
        assertTrue(CalendarTxt.needsSort(unsorted))
    }

    // 8. Flow 9 — Today: Show events from Calendar, Open calendar.txt
    @Test
    fun todayShowCalendarSettingAndEventFormatting() {
        val settings = KnowledgeSettings(null)
        assertFalse(settings.bool(KnowledgeSettings.TODAY_SHOW_CALENDAR))
        assertEquals("calendar.txt", settings[KnowledgeSettings.CALENDAR_PATH])

        settings.set(KnowledgeSettings.TODAY_SHOW_CALENDAR, true)
        assertTrue(settings.bool(KnowledgeSettings.TODAY_SHOW_CALENDAR))

        val zone = ZoneId.of("UTC")
        val date = LocalDate.of(2026, 12, 7)
        val (startMs, endMs) = TodayCalendarEvents.dayRangeMs(date, zone)
        assertEquals(86_400_000L, endMs - startMs)

        val timed = PlannerEvent(
            id = 1L,
            title = "Lecture",
            startMs = startMs + 9 * 3_600_000L,
            endMs = startMs + 10 * 3_600_000L + 30 * 60_000L,
            allDay = false,
            color = 0,
        )
        assertEquals("09:00–10:30", TodayCalendarEvents.timeLabel(timed, zone, "All day"))

        val allDay = PlannerEvent(
            id = 2L,
            title = "Holiday",
            startMs = startMs,
            endMs = endMs,
            allDay = true,
            color = 0,
        )
        assertEquals("All day", TodayCalendarEvents.timeLabel(allDay, zone, "All day"))
    }

    private class FakeNoteHandle(private val notePath: String = "Work/todo.txt") : NoteHandle {
        private var content = ""
        override fun path(): String = notePath
        override fun title(): String = notePath.substringAfterLast('/')
        override fun text(): String = content
        override fun setText(text: String) { content = text }
        override fun replace(start: Int, len: Int, text: String) {
            content = content.substring(0, start) + text + content.substring(start + len)
        }
        override fun undo(): Boolean = false
        override fun redo(): Boolean = false
        override fun canUndo(): Boolean = false
        override fun canRedo(): Boolean = false
        override fun save() = Unit
        override fun takeRemoteEdits(): List<RemoteTextEdit> = emptyList()
    }
}
