// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import java.io.File
import org.inkstead.app.R
import org.inkstead.app.editor.HoldToShape
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The Stylus group of the pen settings: only settings the app already applies, no dead controls. */
class StylusPreferencesTest {
    @Test
    fun everyHoldToShapeChoiceHasItsOwnLabel() {
        assertEquals(HoldToShape.entries.size, HoldToShape.entries.map(::holdLabel).toSet().size)
        assertEquals(R.string.cv_off, holdLabel(HoldToShape.Off))
    }

    @Test
    fun theGroupWritesTheSettingsTheEditorReads() {
        val source = File("src/main/java/org/inkstead/app/lumen/notebook/LumenPenControls.kt").readText()
        val group = source.substringAfter("private fun StylusPreferences()").substringBefore("internal fun holdLabel")
        // CanvasPrefsStore.changed reaches the open page; the palm size is the app setting the touch rules use.
        assertTrue(group.contains("CanvasPrefsStore.changed(next)"))
        assertTrue(group.contains("sideButtonHold") && group.contains("holdToShape") && group.contains("updatePalm"))
        assertTrue(source.substringAfter("internal fun PenPreferences").contains("StylusPreferences()"))
        for (dir in listOf("values", "values-nl", "values-ar")) {
            val strings = File("src/main/res/$dir/strings_lumen_pens.xml").readText()
            for (name in listOf("lumen_pen_stylus", "lumen_pen_side_button", "lumen_pen_side_button_hint", "lumen_pen_palm", "lumen_pen_palm_hint")) {
                assertTrue("$dir $name", strings.contains("name=\"$name\""))
            }
        }
    }
}
