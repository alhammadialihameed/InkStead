// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.settings

import org.inkstead.app.lumen.lumenTestSettings
import org.inkstead.app.lumen.share.reviewShot
import org.inkstead.app.lumen.share.ReviewTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.runBlocking
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.AppLockSettings
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.SettingsScreen
import org.inkstead.app.ui.ThemeChoice
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Lumen Settings (LumenArea.Settings). With the flag on: the list of groups with Developer and its Extra places switch,
 * and the theme choices and Lock after save the classic values. Settings
 * is composed at any window width, so this runs on the phone and the tablet emulator.
 */
@RunWith(AndroidJUnit4::class)
class LumenSettingsScreenTest {
    companion object {
        @JvmField @org.junit.ClassRule val orientation = org.inkstead.app.lumen.share.ExchangeOrientation()
    }

    @get:Rule
    val compose = createAndroidComposeRule<androidx.activity.ComponentActivity>()

    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private val lock get() = AppLockController.of(context)
    private val version = CoreBridge.Version("9.9.9", isNative = true)
    private lateinit var before: AppLockSettings

    @Before
    fun keep() {
        before = lock.settings
    }

    @After
    fun putBack() {
        onMain { runBlocking { lock.unlock { true } } }
        onMain { lock.save(before) }
    }

    private fun onMain(block: () -> Unit) = InstrumentationRegistry.getInstrumentation().runOnMainSync(block)

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun waitForTag(tag: String) = compose.waitUntil(10_000) { exists(tag) }

    private fun settings(cleanInstall: Boolean): AppSettings = lumenTestSettings(cleanInstall)

    private fun showSettings(settings: AppSettings) {
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                ReviewTheme { SettingsScreen(settings, version, onBack = {}) }
            }
        }
    }

    @Test
    fun theLumenListHasEveryGroupAndDeveloperWithExtraPlaces() {
        val settings = settings(cleanInstall = true)
        showSettings(settings)
        waitForTag("lumenSettingsList")
        for (group in LumenSettingsRoot.sections.flatten()) assertTrue(group.name, exists("settingsGroup-${group.name}"))
        compose.onNodeWithTag("settingsDeveloper").performScrollTo().performClick()
        waitForTag("lumenDeveloper")
        for (area in LumenDeveloper.areas) assertTrue(area.key, exists("lumenFlag-${area.key}"))
        assertTrue(settings.lumen.isOn(LumenArea.ExtraPlaces))
        compose.onNodeWithTag("lumenFlag-${LumenArea.ExtraPlaces.key}").performScrollTo().performClick()
        compose.waitUntil(5_000) { !settings.lumen.showsExtraPlaces }
        compose.onNodeWithTag("lumenFlag-${LumenArea.ExtraPlaces.key}").performScrollTo().performClick()
        compose.waitUntil(5_000) { settings.lumen.isOn(LumenArea.ExtraPlaces) }
        assertTrue(settings.lumen.showsExtraPlaces)
    }

    @Test
    fun upgradedSettingsScreenUsesLumen() {
        showSettings(settings(cleanInstall = false))
        waitForTag("lumenSettingsList")
        waitForTag("settingsGroup-Privacy")
        assertTrue(exists("lumenSettingsList"))
        assertTrue(exists("settingsDeveloper"))
    }

    @Test
    fun theLumenThemeChoicesSaveTheClassicThemes() {
        val settings = settings(cleanInstall = true)
        onMain { settings.updateTheme(ThemeChoice.Light) }
        showSettings(settings)
        waitForTag("settingsGroup-Appearance")
        compose.onNodeWithTag("settingsGroup-Appearance").performScrollTo().performClick()
        waitForTag("lumenTheme-Dark")
        compose.onNodeWithTag("lumenAppIcons").assertExists()
        compose.onNodeWithTag("lumenTheme-Dark").performClick()
        compose.waitUntil(5_000) { settings.theme == ThemeChoice.Dark }
        compose.onNodeWithTag("lumenTheme-Light").performClick()
        compose.waitUntil(5_000) { settings.theme == ThemeChoice.Light }
        // Light's warm look is the classic Paper theme.
        waitForTag("lumenWarmPaper")
        compose.onNodeWithTag("lumenWarmPaper").performClick()
        compose.waitUntil(5_000) { settings.theme == ThemeChoice.Paper }
    }

    @Test
    fun lumenLockAfterIsTheClassicRowAndSavesTheClassicSetting() {
        onMain { lock.save(AppLockSettings(on = true, afterMinutes = 5)) }
        showSettings(settings(cleanInstall = true))
        waitForTag("settingsGroup-Privacy")
        compose.onNodeWithTag("settingsGroup-Privacy").performScrollTo().performClick()
        waitForTag("appLockAfter")
        compose.onNodeWithTag("appLockAfter").performScrollTo().performClick()
        // A shorter time is a stronger lock: saved at once, no check.
        val oneMinute = InstrumentationRegistry.getInstrumentation().targetContext.getString(R.string.enc_lock_1)
        compose.waitUntil(5_000) { compose.onAllNodesWithText(oneMinute).fetchSemanticsNodes().isNotEmpty() }
        compose.onAllNodesWithText(oneMinute).onLast().performClick()
        compose.waitUntil(5_000) { lock.settings.afterMinutes == 1 }
        assertTrue(lock.settings.on)
    }

    @Test fun categoriesShareOneList() {
        val settings = settings(cleanInstall = true)
        onMain { settings.updateTheme(ThemeChoice.Light) }
        val library = org.inkstead.app.ui.FlowLibrary("settings-review")
        try {
            kotlinx.coroutines.runBlocking { library.repository.start() }
            compose.setContent {
                CompositionLocalProvider(
                    LocalAppSettings provides settings,
                    org.inkstead.app.editor.LocalInkRepository provides library.repository,
                ) { ReviewTheme { SettingsScreen(settings, version, onBack = {}) } }
            }
            waitForTag("settingsCategories")
            for (group in LumenSettingsRoot.sections.flatten()) {
                compose.onNode(
                    androidx.compose.ui.test.hasTestTag("settingsGroup-${group.name}") and
                        androidx.compose.ui.test.hasAnyAncestor(androidx.compose.ui.test.hasTestTag("settingsCategories")),
                    useUnmergedTree = true,
                ).assertExists()
            }
            if (exists("settingsPage-General")) {
                compose.onNodeWithTag("settingsGroup-Appearance").performClick()
                waitForTag("lumenTheme-Light")
            }
            compose.reviewShot("Settings")
            if (!exists("lumenTheme-Light")) {
                compose.onNodeWithTag("settingsGroup-Appearance").performScrollTo().performClick()
                waitForTag("lumenTheme-Light")
            }
            compose.reviewShot("Appearance")
        } finally {
            library.delete()
        }
    }
}
