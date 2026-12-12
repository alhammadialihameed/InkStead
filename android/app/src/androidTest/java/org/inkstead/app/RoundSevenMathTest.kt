// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import org.inkstead.app.design.InksteadTheme
import org.junit.Rule
import android.content.res.Configuration
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalResources
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.math.failureText
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings

class RoundSevenMathTest {
    @get:Rule val compose = createComposeRule()

    @Test fun translatedFallback() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val language = InstrumentationRegistry.getArguments().getString("mathLanguage") ?: "ar"
        val config = Configuration(context.resources.configuration).apply { setLocale(java.util.Locale.forLanguageTag(language)) }
        val resources = context.createConfigurationContext(config).resources
        val settings = AppSettings.inMemory().apply { lumen.set(LumenArea.Math, true) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalConfiguration provides config, LocalResources provides resources) {
                InksteadTheme { androidx.compose.material3.Text(failureText("parse", "Unexpected token")) }
            }
        }
        compose.onNodeWithText(resources.getString(R.string.math_check_formula)).assertExists()
        compose.onNodeWithText("Unexpected token", substring = true).assertDoesNotExist()
        holdRoundSevenShot("formula")
    }
}
