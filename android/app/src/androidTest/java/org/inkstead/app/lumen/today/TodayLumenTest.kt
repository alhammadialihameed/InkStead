// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.today

import android.content.res.Configuration
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.layout.LastBaseline
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.Locale
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Today switches on its Lumen flag: on, the Lumen Today; off, the Today screen as it was. */
@RunWith(AndroidJUnit4::class)
class TodayLumenTest {
    @get:Rule
    val compose = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val dir = File(context.filesDir, "today-lumen-${System.nanoTime()}").apply { mkdirs() }

    @After
    fun tearDown() {
        dir.deleteRecursively()
    }

    private fun show(lumen: Boolean, language: String = "en", bar: TodayBar? = null) {
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val settings = AppSettings.inMemory().apply { this.lumen.set(LumenArea.Today, lumen) }
        compose.setContent {
            val configuration = Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) }
            val localized = context.createConfigurationContext(configuration)
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalTodayBar provides bar,
                LocalConfiguration provides configuration,
                LocalResources provides localized.resources,
                LocalLayoutDirection provides if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                InksteadTheme {
                    Column {
                        Row { bar?.actions?.invoke() }
                        TodayPlace(repository, onOpenPath = { _, _ -> })
                    }
                }
            }
        }
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
    }

    @Test
    fun flagOnShowsTheLumenTodayWithItsEmptyState() {
        show(lumen = true)
        waitForTag("todayLumen")
        // A new library has nothing to continue, no note, no task and no agenda.
        waitForTag("todayLumenEmpty")
        assertTrue(compose.onAllNodesWithTag("todayScreen").fetchSemanticsNodes().isEmpty())
    }

    @Test
    fun flagOffKeepsTheTodayScreen() {
        show(lumen = false)
        waitForTag("todayScreen")
        assertTrue(compose.onAllNodesWithTag("todayLumen").fetchSemanticsNodes().isEmpty())
    }

    /** The calendar icon stands on the title's baseline; the Arabic line is taller and used to push it down. */
    private fun iconStandsOnTheBaseline(language: String) {
        show(lumen = true, language)
        waitForTag("todayLumenTitle")
        val title = compose.onNodeWithTag("todayLumenTitle", useUnmergedTree = true).fetchSemanticsNode()
        val button = compose.onNodeWithTag("todayGoToDate").fetchSemanticsNode()
        val baseline = title.positionInRoot.y + title.getAlignmentLinePosition(LastBaseline)
        // The 24 dp icon is in the middle of the button, whatever the size of its touch target.
        val iconBottom = button.positionInRoot.y + button.size.height / 2f + with(compose.density) { 12.dp.toPx() }
        assertEquals(baseline, iconBottom, 2f)
    }

    @Test
    fun theTitlesIconsStandOnItsBaseline() = iconStandsOnTheBaseline("en")

    @Test
    fun theTitlesIconsStandOnItsBaselineInArabic() = iconStandsOnTheBaseline("ar")

    @Test
    fun theWeekStripHasOnlyTheCalendarButtonAndItsDialogTheOptions() {
        show(lumen = true)
        waitForTag("todayGoToDate")
        assertTrue(compose.onAllNodesWithTag("todayMenu").fetchSemanticsNodes().isEmpty())
        compose.onNodeWithTag("todayGoToDate").performClick()
        waitForTag("todayShowCalendar")
        waitForTag("todayOpenCalendar")
        compose.onNodeWithTag("todayOpenCalendar").performScrollTo().performClick()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("todayOpenCalendar").fetchSemanticsNodes().isEmpty() }
    }

    /** The phone's bar keeps these two in its More menu, so the dialog does not show them a second time. */
    @Test
    fun withThePhonesBarTheDialogHasNoOptions() {
        val bar = TodayBar()
        show(lumen = true, bar = bar)
        waitForTag("todayMenu")
        compose.onNodeWithTag("todayGoToDate").performClick()
        compose.waitUntil(5_000) {
            compose.onAllNodesWithText(context.getString(R.string.cancel)).fetchSemanticsNodes().isNotEmpty()
        }
        assertTrue(compose.onAllNodesWithTag("todayShowCalendar").fetchSemanticsNodes().isEmpty())
        assertTrue(compose.onAllNodesWithTag("todayOpenCalendar").fetchSemanticsNodes().isEmpty())
    }
}
