// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TemplateGalleryTest {
    @Test
    fun savesTheCurrentTextAsASeparateTemplateInTheConfiguredFolder() {
        val library = org.inkstead.app.ink.StubCore().openLibrary("test", null)
        val note = library.createNote("", "Notes")
        val copy = library.saveNoteAsTemplate("School/Templates", note.name, "# Current draft\n{{date}}")
        assertEquals("School/Templates/Notes.md", copy.path)
        assertEquals("# Current draft\n{{date}}", library.openNote(copy.path).text())
        assertEquals("# Notes\n", library.openNote(note.path).text())
    }

    @Test
    fun builtInStartersHaveDistinctNamesAndInsertTheNoteTitleLiterally() {
        assertEquals(
            listOf("Daily", "Cornell", "Meeting", "Book", "Weekly", "Project"),
            BuiltInStarter.entries.map { it.name },
        )
        assertEquals(6, BuiltInStarter.entries.map { it.label }.toSet().size)
        assertEquals("# A {{date}} note\n\n## Plan\n", BuiltInStarter.Daily.source("A {{date}} note", "## Plan"))
    }
    private val lab = """
        ---
        course: {{prompt:Course}}
        date: {{date}}
        status: draft
        tags: [lab]
        ---
        # {{title}}

        > [!note] Goal
        > {{cursor}}

        ## Method
        - [ ] Set up

        ## Data
        | Value | Run 1 |
        |---|---|
        Written on {{date:YYYY-MM-DD}} \{{not a field}}
    """.trimIndent()

    @Test
    fun fieldsAreMarkedWithTheirNames() {
        val fields = TemplateGallery.fields(lab)
        assertEquals(listOf("Course", "date", "title", "cursor", "date"), fields.map { it.name })
        assertEquals("{{prompt:Course}}", lab.substring(fields[0].start, fields[0].end))
        assertEquals(4, TemplateGallery.fieldCount(lab))
        assertEquals("Rating", TemplateGallery.fieldName("select:Rating|1,2,3"))
        assertEquals("date", TemplateGallery.fieldName("date+7d:YYYY"))
        assertEquals("time", TemplateGallery.fieldName("time:HH:mm"))
        assertEquals("uuid", TemplateGallery.fieldName(" uuid "))
    }

    @Test
    fun categoriesAreSubfoldersOfTheTemplatesFolder() {
        val paths = listOf("Templates/Daily note.md", "Templates/Study/Lab report.md", "Templates/Work/Meeting.md", "Templates/study/Deep/X.md")
        assertNull(TemplateGallery.category(paths[0], "Templates"))
        assertEquals("Study", TemplateGallery.category(paths[1], "Templates/"))
        assertNull(TemplateGallery.category("Other/Study/X.md", "Templates"))
        assertEquals("Study", TemplateGallery.category("Study/X.md", ""))
        assertEquals(listOf("Study", "study", "Work"), TemplateGallery.categories(paths, "Templates"))
    }

    @Test
    fun cardLineAndPreviewComeFromTheBody() {
        assertEquals("Method, Data", TemplateGallery.summary(lab))
        assertEquals("Plan the day", TemplateGallery.summary("---\na: 1\n---\nPlan the day\n- [ ] {{cursor}}"))
        val kinds = TemplateGallery.preview(lab).map { it.kind }
        assertEquals(
            listOf(PreviewLine.Kind.Heading, PreviewLine.Kind.Quote, PreviewLine.Kind.Quote, PreviewLine.Kind.Heading, PreviewLine.Kind.Task, PreviewLine.Kind.Heading, PreviewLine.Kind.Table),
            kinds,
        )
    }

    @Test
    fun thePickersPreviewLeavesTheFieldsOut() {
        val source = "---\ntags: meeting\n---\n# Meeting {{date:MMM D}}\n\n{{cursor}}\n\n## Attendees\n- {{title}}\n---\nNotes"
        // No raw {{date:MMM D}} or {{cursor}}; a line that was only fields and marks is gone.
        assertEquals("# Meeting · ## Attendees · Notes", TemplateGallery.plainPreview(source))
        assertEquals("", TemplateGallery.plainPreview("{{cursor}}\n- {{date}}"))
    }
}
