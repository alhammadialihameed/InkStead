// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

class KnowledgeHelpersTest {
    private val at = ZonedDateTime.of(2026, 10, 25, 14, 32, 7, 0, ZoneId.of("UTC"))

    @Test
    fun momentTokensInThreeLanguages() {
        assertEquals("2026-10-25 14:32", MomentFormat.format("YYYY-MM-DD HH:mm", at, "en"))
        assertEquals("Sunday 25th October 2026", MomentFormat.format("dddd Do MMMM YYYY", at, "en"))
        assertEquals("zondag 25e oktober 2026", MomentFormat.format("dddd Do MMMM YYYY", at, "nl"))
        assertEquals("الأحد 25 أكتوبر 2026", MomentFormat.format("dddd Do MMMM YYYY", at, "ar"))
        assertEquals("Sun Oct 2:32 PM w43 Q4 [x]", MomentFormat.format("ddd MMM h:mm A [w]WW [Q]Q [[x]]", at, "en").replace("[x]", "[x]"))
        assertEquals("zo. okt. 26 7", MomentFormat.format("ddd MMM YY s", at, "nl"))
        assertEquals("م", MomentFormat.format("a", at, "ar"))
        assertEquals("0 Su 10 2026", MomentFormat.format("d dd M gggg", at, "en"))
    }

    @Test
    fun frontMatterSetKeepsOtherLines() {
        val text = "---\ntitle: A\ntags:\n  - x\n  - y\nkeep: me\n---\nBody"
        assertEquals("---\ntitle: A\ntags: [z]\nkeep: me\n---\nBody", FrontMatter.set(text, "tags", "[\"z\"]"))
        assertEquals("---\ntitle: A\ntags:\n  - x\n  - y\nkeep: me\nstatus: \"in progress: 2\"\n---\nBody", FrontMatter.set(text, "status", "in progress: 2"))
        assertEquals("---\nstatus: done\n---\nPlain", FrontMatter.set("Plain", "status", "done"))
    }

    @Test
    fun recurrenceNextDates() {
        val d = LocalDate.of(2026, 10, 30)
        assertEquals(LocalDate.of(2026, 11, 6), Recurrence.next(d, "every week"))
        assertEquals(LocalDate.of(2026, 11, 1), Recurrence.next(d, "every 2 days"))
        assertEquals(LocalDate.of(2026, 11, 2), Recurrence.next(d, "every weekday"))
        assertEquals(LocalDate.of(2026, 11, 2), Recurrence.next(d, "every Monday"))
        assertNull(Recurrence.next(d, "sometimes"))
    }

    @Test
    fun slidesSplitLikeObsidianSlides() {
        val text = "---\naspect: 4:3\n---\n# One\n\nnote: say hi\n\n---\n\n## Two\n```\n\n---\n\n```\nText\nSetext\n---\n%% secret %%\n"
        val deck = StubSlides.deck(text)
        assertEquals("4:3", deck.aspect)
        assertEquals(2, deck.slides.size)
        assertEquals("say hi", deck.slides[0].notes)
        assertEquals("secret", deck.slides[1].notes)
        assertTrue(deck.slides[1].html.contains("Two"))
        assertEquals(false, deck.rtl)
        assertEquals(true, StubSlides.deck("# مرحبا\n").rtl)
        assertEquals(1, StubSlides.deck("Just one").slides.size)
    }

    @Test
    fun naturalDates() {
        val now = LocalDate.of(2026, 10, 25).atTime(10, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        val en = StubKnowledge.parseNaturalDate("Call mom tomorrow 9:00", "en", now)!!
        assertEquals("2026-10-26", en.date)
        assertEquals("09:00", en.time)
        assertEquals("tomorrow 9:00", "Call mom tomorrow 9:00".substring(en.start, en.end))
        assertEquals("2026-10-30", StubKnowledge.parseNaturalDate("Bellen vrijdag", "nl", now)!!.date)
        assertEquals("2026-10-26", StubKnowledge.parseNaturalDate("اتصل غدا", "ar", now)!!.date)
        val every = StubKnowledge.parseNaturalDate("Water plants every Monday", "en", now)!!
        assertEquals("every monday", every.recurrence)
        assertEquals("2026-10-26", every.date)
        assertNull(StubKnowledge.parseNaturalDate("Nothing here", "en", now))
    }

    @Test
    fun stubLibraryTemplatesTasksAndCapture() {
        val lib = StubCore().openLibrary("/stub", null)
        val k = StubKnowledgeLibrary(lib)
        val ctx = TemplateContext("Meeting", "Work", at.toInstant().toEpochMilli(), "en", "clip")
        val r = k.expand("# {{title}} in {{folder}}\n{{date:dddd}} {{date+1d:YYYY-MM-DD}} {{cursor}}{{clipboard}} {{foo}} \\{{title}} {{prompt:Who?}}", ctx)
        assertEquals(listOf("Who?"), r.prompts.map { it.key })
        val answered = k.expand("{{prompt:Who?}} {{select:Mood|good,bad}}", ctx.copy(answers = mapOf("Who?" to "Ali", "Mood" to "good")))
        assertEquals("Ali good", answered.text)
        assertTrue(r.text.startsWith("# Meeting in Work\n"))
        assertTrue(r.text.contains("{{foo}} {{title}}"))
        assertNotNull(r.cursor)

        val note = lib.createNote("", "Lab")
        lib.openNote(note.path).apply {
            setText("- [ ] Water the plants 🔁 every week 📅 2026-10-27\n- [ ] Other")
            save()
        }
        val tasks = k.tasks(TaskFilter())
        assertTrue(tasks.any { it.text == "Water the plants" && it.recurrence == "every week" })
        k.setTaskDone("${note.path}#0", true)
        val lines = lib.openNote(note.path).text().split('\n')
        assertEquals("- [ ] Water the plants 🔁 every week 📅 2026-11-03", lines[0])
        assertTrue(lines[1].startsWith("- [x] Water the plants"))

        val captured = k.quickCapture("note", "widget")
        assertEquals("Inbox", captured.parent)
        assertTrue(Regex("\\d{4}-\\d{2}-\\d{2} \\d{2}\\.\\d{2}").matches(captured.name))
        val daily = k.dailyNote("2026-10-25")
        assertEquals("Daily notes/2026-10-25.md", daily.path)
        assertEquals(daily.path, k.dailyNote("2026-10-25").path)
        assertEquals(listOf("2026-10-25"), k.dailyNoteDates("2026-10"))
    }
    @Test
    fun folderDefaultTemplateNearestFolderCounts() {
        var json = FolderTemplates.with("{}", "/Work/", "Templates/Meeting.md")
        json = FolderTemplates.with(json, "", "Templates/Plain.md")
        assertEquals("Templates/Meeting.md", FolderTemplates.lookup(json, "Work"))
        assertEquals("Templates/Meeting.md", FolderTemplates.lookup(json, "Work/2026/Q4"))
        assertEquals("Templates/Plain.md", FolderTemplates.lookup(json, "Home"))
        json = FolderTemplates.with(json, "", null)
        assertNull(FolderTemplates.lookup(json, "Home"))
        assertNull(FolderTemplates.lookup("not json", "Work"))
        assertNull(FolderTemplates.lookup(null, "Work"))

        val settings = KnowledgeSettings.inMemory()
        val written = HashMap<String, String>()
        settings.syncWriter = { key, value -> written[key] = value }
        settings.setFolderTemplate("Work", "Templates/Meeting.md")
        assertEquals("Templates/Meeting.md", settings.folderTemplate("Work/Sub"))
        // Synced as a JSON object, as the core and the other apps read it.
        assertEquals("Templates/Meeting.md", org.json.JSONObject(written.getValue(KnowledgeSettings.FOLDER_TEMPLATES)).getString("Work"))
        settings.setFolderTemplate("Work", null)
        assertNull(settings.folderTemplate("Work"))
    }

    @Test
    fun stubNewNoteStartsFromFolderDefault() {
        val lib = StubCore().openLibrary("/stub", null)
        val k = StubKnowledgeLibrary(lib)
        lib.createFolder("", "Templates")
        lib.createFolder("", "Work")
        val template = lib.createNote("Templates", "Meeting")
        lib.openNote(template.path).apply {
            setText("# {{title}} in {{folder}}\n\n## Agenda\n")
            save()
        }
        lib.setSetting(KnowledgeSettings.FOLDER_TEMPLATES, FolderTemplates.with(null, "Work", template.path))
        val ctx = TemplateContext("x", "", at.toInstant().toEpochMilli(), "en")
        val note = k.createNoteFromTemplate("Work", "Standup", "", ctx)
        assertEquals("# Standup in Work\n\n## Agenda\n", lib.openNote(note.path).text())
        val plain = k.createNoteFromTemplate("", "Loose", "", ctx)
        assertEquals("# Loose\n", lib.openNote(plain.path).text())
    }
}
