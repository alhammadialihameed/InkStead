// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import android.view.View
import android.view.Window
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.core.view.WindowCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The lock cover is a window of its own, drawn behind the system bars, as AppLockGate shows it. Its bar icons follow the
 * cover: dark on the light theme, light on the dark one, for the classic screen and the Lumen cover.
 */
@RunWith(AndroidJUnit4::class)
class LockCoverBarIconsTest {
    @get:Rule
    val compose = createComposeRule()

    private var window: Window? = null
    private var view: View? = null

    /** Remembers the window of the dialog it is in. */
    @Composable
    private fun WindowProbe() {
        val here = LocalView.current
        SideEffect {
            view = here
            window = (here.parent as? DialogWindowProvider)?.window
        }
    }

    /** Whether the cover's status and navigation bar icons are the dark ones (for a light background). */
    private fun coverIcons(dark: Boolean, lumen: Boolean): Pair<Boolean, Boolean> {
        val settings = AppSettings.inMemory().also { it.lumen.set(LumenArea.Settings, lumen) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme(darkTheme = dark) {
                    InkDialog(
                        onDismissRequest = {},
                        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
                        allowWhileLocked = true,
                    ) {
                        AppLockScreen(onUnlock = {})
                        WindowProbe()
                    }
                }
            }
        }
        compose.waitForIdle()
        var icons: Pair<Boolean, Boolean>? = null
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            val w = checkNotNull(window) { "the cover must be in its own window" }
            val controller = WindowCompat.getInsetsController(w, view!!)
            icons = controller.isAppearanceLightStatusBars to controller.isAppearanceLightNavigationBars
        }
        return icons!!
    }

    @Test
    fun theClassicLightCoverHasDarkIcons() = assertEquals(true to true, coverIcons(dark = false, lumen = false))

    @Test
    fun theClassicDarkCoverHasLightIcons() = assertEquals(false to false, coverIcons(dark = true, lumen = false))

    @Test
    fun theLumenLightCoverHasDarkIcons() = assertEquals(true to true, coverIcons(dark = false, lumen = true))

    @Test
    fun theLumenDarkCoverHasLightIcons() = assertEquals(false to false, coverIcons(dark = true, lumen = true))
}
