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
}
