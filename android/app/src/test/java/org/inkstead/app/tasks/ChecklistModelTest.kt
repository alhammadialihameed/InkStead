// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.junit.Assert.assertEquals
import org.junit.Test

class ChecklistModelTest {
    private val list = """
        ---
        type: checklist
        ---
        # Groceries

        - [ ] Milk
        - [ ] Bread
          - [ ] Whole wheat
        - [ ] Eggs
        - [x] Coffee
    """.trimIndent()

    private fun line(text: String, item: String) = text.split('\n').indexOfFirst { it.endsWith(item) }

    @Test
    fun checkingMovesToTheBottomWithSubitems() {
        val out = ChecklistModel.toggle(list, line(list, "Bread"))
        assertEquals(
            listOf("- [ ] Milk", "- [ ] Eggs", "- [x] Coffee", "- [x] Bread", "  - [ ] Whole wheat"),
            out.split('\n').drop(5),
        )
    }

    @Test
    fun uncheckingGoesToTheEndOfTheOpenItems() {
        val out = ChecklistModel.toggle(list, line(list, "Coffee"))
        assertEquals(
            listOf("- [ ] Milk", "- [ ] Bread", "  - [ ] Whole wheat", "- [ ] Eggs", "- [ ] Coffee"),
            out.split('\n').drop(5),
        )
    }

    @Test
    fun subitemsFlipInPlace() {
        val out = ChecklistModel.toggle(list, line(list, "Whole wheat"))
        assertEquals("  - [x] Whole wheat", out.split('\n')[line(list, "Whole wheat")])
        assertEquals(list.split('\n').size, out.split('\n').size)
    }

    @Test
    fun checkingTheLastOpenItemKeepsTheOrder() {
        val text = "- [ ] A\n- [x] B"
        assertEquals("- [x] B\n- [x] A", ChecklistModel.toggle(text, 0))
        assertEquals("- [ ] A\n- [ ] B", ChecklistModel.toggle(text, 1))
    }

    @Test
    fun moveIndentAndCleanup() {
        val moved = ChecklistModel.move(list, line(list, "Eggs"), line(list, "Milk"))
        assertEquals("- [ ] Eggs", moved.split('\n')[5])
        val indented = ChecklistModel.indent(list, line(list, "Eggs"), outdent = false)
        assertEquals("  - [ ] Eggs", indented.split('\n')[line(list, "Eggs")])
        assertEquals(4, ChecklistModel.items(ChecklistModel.deleteChecked(list)).size)
        assertEquals(0, ChecklistModel.items(ChecklistModel.uncheckAll(list)).count { it.checked })
        val pasted = ChecklistModel.pasteLines(list, line(list, "Milk"), "Butter\nCheese\n")
        assertEquals(listOf("- [ ] Butter", "- [ ] Cheese"), pasted.split('\n').subList(6, 8))
    }

    @Test
    fun reorderKeepsSubitemsWithTheirItem() {
        val text = "# L\n- [ ] A\n  - [ ] a1\n- [ ] B\n- [ ] C\n\nAfter"
        val r = ChecklistModel.reorder(text, listOf(4, 1, 3))
        assertEquals("# L\n- [ ] C\n- [ ] A\n  - [ ] a1\n- [ ] B\n\nAfter", r)
    }

    @Test
    fun editInsertAndDeleteItems() {
        val text = "- [ ] A\n  - [x] a1\n- [ ] B"
        assertEquals("- [ ] Apples\n  - [x] a1\n- [ ] B", ChecklistModel.setItemText(text, 0, "Apples"))
        val (inserted, at) = ChecklistModel.insertAfter(text, 0, "New")
        assertEquals(2, at)
        assertEquals("- [ ] A\n  - [x] a1\n- [ ] New\n- [ ] B", inserted)
        assertEquals("- [ ] B", ChecklistModel.delete(text, 0))
        val (fresh, line) = ChecklistModel.insertAfter("# Title\n", 5)
        assertEquals("# Title\n- [ ] \n", fresh)
        assertEquals(1, line)
    }
}
