// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.app.Activity
import android.os.ParcelFileDescriptor
import androidx.appcompat.app.AppCompatDelegate
import androidx.core.view.WindowCompat
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.MainActivity
import org.inkstead.app.capture.QuickCaptureActivity
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

/** The clock and battery show on the app's own colors, also when the app and the system differ in light and dark. */
@RunWith(AndroidJUnit4::class)
class SystemBarIconsTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val prefs = AppSettings.prefs(instrumentation.targetContext)
    private val before = prefs.all
    private var systemNight = "no"

    private fun shell(command: String): String =
        ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(command))
            .use { it.readBytes().decodeToString() }

    @Before
    fun remember() {
        systemNight = if ("yes" in shell("cmd uimode night")) "yes" else "no"
    }

    @After
    fun restore() {
        prefs.edit().apply {
            for (key in listOf(THEME, EINK)) (before[key] as String?)?.let { putString(key, it) } ?: remove(key)
        }.commit()
        followSystem()
        shell("cmd uimode night $systemNight")
    }

    private fun followSystem() = instrumentation.runOnMainSync {
        AppCompatDelegate.setDefaultNightMode(AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM)
    }

    /** Starts [activity] as after a cold start with these stored settings; whether its status bar gets dark icons. */
    private fun <A : Activity> darkIcons(activity: Class<A>, systemDark: Boolean, theme: ThemeChoice, eink: Boolean, expected: Boolean): Boolean {
        shell("cmd uimode night ${if (systemDark) "yes" else "no"}")
        prefs.edit().putString(THEME, theme.name).putString(EINK, eink.toString()).commit()
        followSystem()
        return ActivityScenario.launch(activity).use { scenario ->
            var dark = !expected
            val end = System.currentTimeMillis() + 8_000
            while (dark != expected && System.currentTimeMillis() < end) {
                Thread.sleep(200)
                scenario.onActivity {
                    val bars = WindowCompat.getInsetsController(it.window, it.window.decorView)
                    dark = bars.isAppearanceLightStatusBars
                    assertEquals("the navigation bar differs", dark, bars.isAppearanceLightNavigationBars)
                }
            }
            dark
        }
    }

    private fun check(activity: Class<out Activity>, systemDark: Boolean, theme: ThemeChoice, eink: Boolean = false, expected: Boolean) =
        assertEquals(expected, darkIcons(activity, systemDark, theme, eink, expected))

    @Test
    fun aLightAppOnADarkSystemHasDarkIcons() = check(MainActivity::class.java, systemDark = true, ThemeChoice.Light, expected = true)

    @Test
    fun aDarkAppOnALightSystemHasLightIcons() = check(MainActivity::class.java, systemDark = false, ThemeChoice.Dark, expected = false)

    @Test
    fun einkModeOnADarkSystemHasDarkIcons() = check(MainActivity::class.java, systemDark = true, ThemeChoice.System, eink = true, expected = true)

    @Test
    fun lightQuickCaptureOnADarkSystemHasDarkIcons() = check(QuickCaptureActivity::class.java, systemDark = true, ThemeChoice.Light, expected = true)

    @Test
    fun darkQuickCaptureOnALightSystemHasLightIcons() = check(QuickCaptureActivity::class.java, systemDark = false, ThemeChoice.Dark, expected = false)

    private companion object {
        const val THEME = "theme"
        const val EINK = "ui.eink"
    }
}
