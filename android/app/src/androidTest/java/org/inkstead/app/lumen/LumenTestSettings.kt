// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.ui.AppSettings
import org.junit.Assert.assertTrue

/** Both entry paths must render Lumen without setting a single area on. */
internal fun lumenTestSettings(cleanInstall: Boolean): AppSettings {
    if (cleanInstall) return AppSettings.inMemory()
    val context = InstrumentationRegistry.getInstrumentation().targetContext
    val prefs = context.getSharedPreferences("test.lumen.upgrade", Context.MODE_PRIVATE)
    prefs.edit().apply {
        clear()
        LumenArea.entries.forEach { putString(it.key, "false") }
    }.apply()
    return AppSettings(prefs).also { settings ->
        LumenArea.entries.forEach {
            assertTrue(it.key, settings.lumen.isOn(it) && !prefs.contains(it.key))
        }
    }
}
