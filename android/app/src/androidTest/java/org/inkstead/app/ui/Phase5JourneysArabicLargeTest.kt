// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.res.Configuration
import android.view.ContextThemeWrapper
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.display.EinkMotion
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.runner.RunWith
import java.util.Locale

/**
 * Phase 5's three journeys again (checklist 61: Arabic, large text, reduced motion), as Apple runs them at
 * AccessibilityXXXL in Arabic with Reduce Motion on: the app in Arabic, right to left, at Android's largest font size
 * (200 %), with animations removed (the system's animator scale 0, as Settings › Accessibility › Remove animations sets
 * it). On each screen the journeys cross, the control at the start edge (Back, the rail's place) sits on the right.
 */
@RunWith(AndroidJUnit4::class)
class Phase5JourneysArabicLargeTest : Phase5JourneysTest() {
    private val target get() = InstrumentationRegistry.getInstrumentation().targetContext

    private val arabic: Configuration by lazy {
        Configuration(target.resources.configuration).apply {
            setLocale(Locale.forLanguageTag("ar"))
            setLayoutDirection(Locale.forLanguageTag("ar"))
            fontScale = FONT_SCALE
        }
    }

    private val arabicContext by lazy { target.createConfigurationContext(arabic) }

    private var animatorScale: String = "1"
    private var appScale = 1f

    @Before
    fun removeAnimations() {
        animatorScale = shell("settings get global animator_duration_scale").trim().takeUnless { it.isEmpty() || it == "null" } ?: "1"
        shell("settings put global animator_duration_scale 0")
        appScale = EinkMotion.systemScale
        EinkMotion.systemScale = 0f
    }

    @After
    fun restoreAnimations() {
        shell("settings put global animator_duration_scale $animatorScale")
        EinkMotion.systemScale = appScale
    }

    override fun str(id: Int): String = arabicContext.getString(id)

    @Composable
    override fun Wrap(content: @Composable () -> Unit) {
        val base = LocalContext.current
        val density = LocalDensity.current
        // A wrapper of the activity, so code that looks for the activity behind the context still finds it.
        val context = remember(base) { ContextThemeWrapper(base, 0).apply { applyOverrideConfiguration(arabic) } }
        CompositionLocalProvider(
            LocalContext provides context,
            LocalConfiguration provides arabic,
            LocalResources provides context.resources,
            LocalLayoutDirection provides LayoutDirection.Rtl,
            LocalDensity provides Density(density.density, FONT_SCALE),
        ) { content() }
    }

    /** Right to left: the control at the start edge is in the right half of the window. */
    override fun checkpoint(startTag: String) {
        val node = compose.onAllNodes(hasTestTag(startTag), useUnmergedTree = true).fetchSemanticsNodes().firstOrNull() ?: return
        val width = compose.activity.window.decorView.width
        val middle = node.boundsInWindow.center.x
        assertTrue("$startTag is at x $middle of $width: not on the right in right to left", middle > width / 2f)
    }

    private fun shell(command: String): String =
        InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand(command).let { pfd ->
            android.os.ParcelFileDescriptor.AutoCloseInputStream(pfd).use { it.readBytes().decodeToString() }
        }

    private companion object {
        /** Android's largest font size. */
        const val FONT_SCALE = 2f
    }
}
