// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.tasks

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/** Phone-Tasks board: on a phone the inspector is the task's own page, not a bottom sheet. */
class TaskInspectorPageTest {
    private val source = File("src/main/java/org/inkstead/app/tasks/TaskInspector.kt").readText()

    @Test
    fun theLumenPhoneInspectorIsAFullPageWithBack() {
        val page = source.substringAfter("} else if (lumen) {").substringBefore("} else {")
        assertTrue(page.contains("BackHandler(onBack = onClose)"))
        assertTrue(page.contains("fillMaxSize()") && page.contains("testTag(\"taskInspector\")"))
        assertTrue(page.contains("R.drawable.ic_back") && page.contains("R.string.kb_task"))
        assertTrue(!page.contains("InkBottomSheet("))
    }

    @Test
    fun theLegacyPhoneSheetStays() {
        assertTrue(source.substringAfter("} else if (lumen) {").substringAfter("} else {").contains("InkBottomSheet("))
    }

    @Test
    fun theLumenInspectorRowsMatchBoardOrderAndControls() {
        val lumenBlock = source.substringAfter("if (lumen) {\n            LumenCard(").substringBefore("} else {\n            Column(Modifier.padding")
        val due = lumenBlock.indexOf("R.string.lumen_tasks_due")
        val remind = lumenBlock.indexOf("R.string.kb_remind_me")
        val repeat = lumenBlock.indexOf("R.string.kb_repeat")
        val flagged = lumenBlock.indexOf("LumenInspectorSwitchRow(")
        val open = lumenBlock.indexOf("taskInspectorOpen")
        val steps = lumenBlock.indexOf("steps()")
        assertTrue("Due, Remind me, Repeat, Flagged switch, Open the note, Steps in board order",
            due in 0 until remind && remind < repeat && repeat < flagged && flagged < open && open < steps)
        assertTrue(lumenBlock.contains("R.drawable.ic_kb_calendar"))
        assertTrue(lumenBlock.contains("R.drawable.ic_kb_bell"))
        assertTrue(lumenBlock.contains("R.drawable.ic_kb_repeat"))
        assertTrue(lumenBlock.contains("R.drawable.ic_kb_flag"))
        assertTrue(lumenBlock.contains("R.drawable.ic_note"))
        assertTrue(source.contains("InkSwitch(checked = checked, onCheckedChange = null)"))
    }
}
