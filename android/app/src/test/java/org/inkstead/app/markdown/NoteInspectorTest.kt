// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import org.inkstead.app.library.NoteProperty
import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.Locale

class NoteInspectorTest {
    @Test
    fun lumenPropertiesExcludeTagsRowCaseInsensitively() {
        val props = listOf(
            NoteProperty("status", "Drafting"),
            NoteProperty("due", "2027-02-01"),
            NoteProperty("Tags", "[\"thesis\", \"outline\"]"),
            NoteProperty("supervisor", "Dr. Okafor"),
        )
        assertEquals(
            listOf("status", "due", "supervisor"),
            lumenInspectorProperties(props).map { it.key },
        )
    }

    @Test
    fun lumenTagsMergeNoteAndFrontMatterTagsWithoutDuplicates() {
        val info = NoteInfo(
            properties = listOf(
                NoteProperty("status", "Drafting"),
                NoteProperty("tags", "[\"thesis\", \"outline\", \"draft\"]"),
            ),
            tags = listOf("#thesis", "physics", "outline"),
            backlinks = emptyList(),
            mentions = emptyList(),
            path = "Thesis/Thesis outline.md",
        )
        assertEquals(
            listOf("thesis", "physics", "outline", "draft"),
            lumenInspectorTags(info),
        )
    }

    @Test
    fun lumenWordCountFormatsRealValuesWithLocaleGrouping() {
        assertEquals("1,284", lumenWordCountText(1284, Locale.US))
        assertEquals("67", lumenWordCountText(67, Locale.US))
        assertEquals("0", lumenWordCountText(0, Locale.US))
    }

    @Test
    fun propertyTextAndDateFormattingKeepRealValues() {
        assertEquals("thesis, outline", propertyText("[\"thesis\", \"outline\"]"))
        assertEquals("Feb 1, 2027", propertyLabel("2027-02-01", Locale.US))
        assertEquals("Dr. Okafor", propertyLabel("Dr. Okafor", Locale.US))
    }
}
