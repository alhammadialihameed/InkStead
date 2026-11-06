// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The view settings written into a `.base` file, as the iPad's MarkdownFlow3Tests check them. */
class BaseFileTest {
    private val base = """
        filters:
          and:
            - file.inFolder("School/Lab notes")
        views:
          - type: table
            name: Table
            order:
              - file.name
              - course
              - status
          - type: kanban
            name: Kanban
            groupBy: status
            order: [file.name, course]
        
    """.trimIndent()

    @Test
    fun viewsAndTheirKeys() {
        val file = BaseFile(base)
        assertEquals(2, file.viewSpans.size)
        assertEquals("Table", file.viewName(0))
        assertEquals("Kanban", file.viewName(1))
        assertEquals(listOf("file.name", "course", "status"), file.order(0))
        assertEquals(listOf("file.name", "course"), file.order(1))
        assertEquals("status", file.groupBy(1))
        assertNull(file.groupBy(0))
        assertEquals(emptyList<String>(), file.filterExpressions(0))
        assertEquals(1, file.viewIndex("Kanban"))
    }

    @Test
    fun sortIsWrittenIntoTheView() {
        val file = BaseFile(base)
        file.setSort(0, "status", descending = true)
        assertEquals("status" to true, file.sort(0))
        // The other view and the base's own filter stay as they were.
        assertEquals(listOf("file.name", "course"), file.order(1))
        assertTrue(file.text.startsWith("filters:\n  and:\n    - file.inFolder(\"School/Lab notes\")\n"))
        file.setSort(0, null, descending = false)
        assertNull(file.sort(0))
        assertEquals(base, file.text)
    }

    @Test
    fun filtersAreChips() {
        val file = BaseFile(base)
        val course = BaseFilterChip("course", BaseFilterChip.Operation.Equals, "Physics 2")
        val status = BaseFilterChip("status", BaseFilterChip.Operation.NotEquals, "Planned")
        file.setFilterExpressions(0, listOf(course.expression, status.expression))
        assertEquals(listOf("course == \"Physics 2\"", "status != \"Planned\""), file.filterExpressions(0))
        assertEquals(course, BaseFilterChip.parse(course.expression))
        assertEquals(status, BaseFilterChip.parse(status.expression))
        val tag = BaseFilterChip("tags", BaseFilterChip.Operation.Contains, "lab")
        assertEquals("tags.contains(\"lab\")", tag.expression)
        assertEquals(tag, BaseFilterChip.parse(tag.expression))
        assertNull(BaseFilterChip.parse("file.inFolder(\"x\") || a > 2"))
        file.setFilterExpressions(0, emptyList())
        assertEquals(base, file.text)
        // An "or" is left alone.
        assertNull(BaseFile("views:\n  - type: table\n    filters:\n      or:\n        - a == 1\n        - b == 2\n").filterExpressions(0))
    }

    @Test
    fun columnsAndGrouping() {
        val file = BaseFile(base)
        file.setOrder(0, listOf("file.name", "status"))
        assertEquals(listOf("file.name", "status"), file.order(0))
        file.setGroupBy(0, "course")
        assertEquals("course", file.groupBy(0))
        file.setGroupBy(0, null)
        assertNull(file.groupBy(0))
        // Keys Inkstead does not know stay where they were.
        val other = BaseFile("views:\n  - type: table\n    name: T\n    image: cover\n    limit: 5\n")
        other.setSort(0, "date", descending = false)
        assertEquals(
            "views:\n  - type: table\n    name: T\n    image: cover\n    limit: 5\n    sort:\n      - property: date\n        direction: ASC\n",
            other.text,
        )
    }

    @Test
    fun keyOnTheDashLine() {
        val file = BaseFile("views:\n- name: Board\n  type: kanban\n  groupBy: status\n")
        assertEquals("Board", file.viewName(0))
        file.set(0, "name", BaseYaml.Scalar("Lab board"))
        assertEquals("views:\n- name: Lab board\n  type: kanban\n  groupBy: status\n", file.text)
        file.set(0, "name", null)
        assertEquals("views:\n- type: kanban\n  groupBy: status\n", file.text)
        assertEquals("status", file.groupBy(0))
    }

    @Test
    fun quotingReadsBack() {
        assertEquals("'Physics: 2'", BaseFile.quoted("Physics: 2"))
        assertEquals("'yes'", BaseFile.quoted("yes"))
        assertEquals("file.name", BaseFile.quoted("file.name"))
        assertEquals("it's", BaseFile.unquote("'it''s'"))
    }
}
