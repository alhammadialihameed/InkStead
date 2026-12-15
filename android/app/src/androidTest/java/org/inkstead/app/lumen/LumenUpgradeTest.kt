// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.markdown.EditorMode
import org.inkstead.app.ui.AppSettings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenUpgradeTest {
    @Test
    fun upgradeRemovesOnlyRolloutKeysAndPreservesPersonalChoicesOnRestart() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val name = "test.lumen.preferences"
        val prefs = context.getSharedPreferences(name, Context.MODE_PRIVATE)
        try {
            prefs.edit().clear().apply()
            val fresh = AppSettings(prefs)
            LumenArea.entries.forEach { assertTrue(it.key, fresh.lumen.isOn(it)) }
            assertEquals(EditorMode.Advanced, fresh.editorModes.deviceDefault)
            fresh.editorModes.deviceDefault = EditorMode.Simple
            fresh.editorModes.choose(EditorMode.Advanced, "Lab.md", forEveryNote = false)
            prefs.edit().putString("lumen.tray.position", "left").apply()
            val personal = prefs.all.toMap()
            prefs.edit().apply {
                LumenArea.entries.forEach { putString(it.key, "false") }
                putBoolean(LumenArea.Shell.key, false)
                putString(LumenArea.Search.key, "true")
            }.apply()
            repeat(2) {
                val settings = AppSettings(prefs)
                LumenArea.entries.forEach { assertTrue(it.key, settings.lumen.isOn(it)) }
                assertEquals(EditorMode.Simple, settings.editorModes.openMode("Other.md"))
                assertEquals(EditorMode.Advanced, settings.editorModes.openMode("Lab.md"))
                assertEquals(personal, prefs.all)
            }
        } finally {
            context.deleteSharedPreferences(name)
        }
    }
}
