// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.design.InksteadTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Flow 11's owner-kept row: the welcome screen offers the app's languages, each in its own language. */
@RunWith(AndroidJUnit4::class)
class OwnerKeptWelcomeUiTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun theWelcomeOffersTheLanguages() {
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides AppSettings.inMemory()) {
                InksteadTheme { FirstRun(folderOffered = false) {} }
            }
        }
        compose.waitForTag("onboardingLanguage")
        compose.onNodeWithTag("onboardingLanguage").performScrollTo().performClick()
        // The menu, not a choice: picking one would change the test device's app language.
        compose.waitForTag("onboardingLanguage-Arabic")
        compose.waitForText("العربية")
        compose.waitForTag("onboardingLanguage-System")
    }

    /** The menu alone: through the app's settings, the choice would change the test device's app language. */
    @Test
    fun aLanguageCanBeChosen() {
        var picked: LanguageChoice? = null
        compose.setContent { InksteadTheme { WelcomeLanguageMenu(LanguageChoice.System) { picked = it } } }
        compose.onNodeWithTag("onboardingLanguage").performClick()
        compose.waitForTag("onboardingLanguage-Arabic")
        compose.onNodeWithTag("onboardingLanguage-Arabic").performClick()
        compose.runOnIdle { assertEquals(LanguageChoice.Arabic, picked) }
    }
}
