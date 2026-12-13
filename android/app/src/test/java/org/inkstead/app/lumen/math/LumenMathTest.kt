// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.math

import java.io.File
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.ui.AppSettings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenMathTest {
    @Test
    fun mathIsIndependentAndIncludedInAll() {
        val flags = AppSettings.inMemory().lumen.apply { LumenArea.entries.forEach { set(it, false) } }
        assertFalse(flags.math)
        flags.set(LumenArea.Math, true)
        assertTrue(flags.math)
        assertFalse(flags.library)
        assertFalse(flags.notebook)
        assertFalse(flags.pdf)
        assertEquals(setOf(LumenArea.Math), LumenFlags.areasIn("lumen.math"))
        assertTrue(LumenArea.Math in LumenFlags.ALL_FOR_THIS_RUN)
    }

    @Test
    fun isolatesSignsAndVariablesInArabic() {
        assertEquals("\u2066x = −3.5\u2069", isolatedFormula("x = −3.5"))
    }

    @Test
    fun presentationHasNoStorageEngineOrNetworkAccess() {
        val sources = File("src/main/java/org/inkstead/app/lumen/math").walk().filter { it.extension == "kt" }.toList()
        assertTrue(sources.isNotEmpty())
        for (file in sources) {
            val text = file.readText()
            for (api in listOf("java.io", "InkRepository", "InkLibrary", "KeyStore", "SecretStore", "java.net", "uniffi",
                "AiService", "AiBridge", "AiPlan", "MathSupport", "SearchMathBridge", "MathPrefs", "SharedPreferences", "okhttp")) {
                assertFalse(api, api in text)
            }
        }
    }

    @Test
    fun inkMathSheetDoesNotAutoPopKeyboardOverActions() {
        val math = File("src/main/java/org/inkstead/app/lumen/math/LumenMathSheet.kt").readText()
        assertTrue(math.contains("LocalSoftwareKeyboardController.current"))
        assertTrue(math.contains("if (handwriting != null)"))
        assertTrue(math.contains("keyboard?.hide()"))
        val sheet = File("src/main/java/org/inkstead/app/lumen/reader/ReaderSheet.kt").readText()
        assertTrue(sheet.contains(".imePadding()"))
    }
}
