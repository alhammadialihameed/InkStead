// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.ai

import java.io.File
import org.inkstead.app.ai.AiState
import org.inkstead.app.ai.AiSwitch
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.ui.AppSettings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenAiTest {
    @Test
    fun aiIsIndependentAndIncludedInAll() {
        val flags = AppSettings.inMemory().lumen.apply { LumenArea.entries.forEach { set(it, false) } }
        assertFalse(flags.ai)
        flags.set(LumenArea.Ai, true)
        assertTrue(flags.ai)
        val defaults = AiState()
        assertFalse(defaults.enabled)
        assertFalse(AiSwitch.entries.any(defaults::shows))
        assertFalse(flags.library)
        assertFalse(flags.notebook)
        assertFalse(flags.pdf)
        assertEquals(setOf(LumenArea.Ai), LumenFlags.areasIn("lumen.ai"))
        assertTrue(LumenArea.Ai in LumenFlags.ALL_FOR_THIS_RUN)
    }

    @Test
    fun keepsTheSourceNumberTogetherInArabic() {
        assertEquals("\u206612\u2069", isolatedReference(12))
    }

    @Test
    fun presentationHasNoStorageEngineOrNetworkAccess() {
        val sources = File("src/main/java/org/inkstead/app/lumen/ai").walk().filter { it.extension == "kt" }.toList()
        assertTrue(sources.isNotEmpty())
        for (file in sources) {
            val text = file.readText()
            for (api in listOf("java.io", "InkRepository", "InkLibrary", "KeyStore", "SecretStore", "java.net", "uniffi",
                "AiService", "AiBridge", "AiPlan", "MathSupport", "SearchMathBridge", "MathPrefs", "SharedPreferences", "okhttp")) {
                assertFalse(api, api in text)
            }
        }
    }
}
