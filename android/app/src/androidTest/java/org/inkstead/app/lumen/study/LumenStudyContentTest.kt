// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.study

import android.content.res.Configuration
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.study.DeckInfo
import org.inkstead.app.study.StudyHome
import org.inkstead.app.study.StudyOverviewInfo
import org.inkstead.app.study.StudyStatsInfo
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.util.Locale

/** Exercise all four heat levels and the labels for a deck with two zero counts. */
@RunWith(AndroidJUnit4::class)
class LumenStudyContentTest : org.inkstead.app.lumen.knowledge.OrganiseOrientation() {
    @get:Rule
    val compose = createComposeRule()

    private val home = StudyHome(
        retention = mapOf("Biology" to DeckRetention(84, 6), "Organic chemistry" to DeckRetention(null, 0)),
        overview = StudyOverviewInfo(
            decks = listOf(
                DeckInfo("Biology", "Biology", 0, 4, 0, 0, 5, ""),
                DeckInfo("Organic chemistry", "Organic chemistry", 0, 1, 4, 8, 184, ""),
                DeckInfo("German B1 verbs", "German B1 verbs", 0, 0, 0, 6, 213, ""),
            ),
            streak = 12, bestStreak = 18, studiedToday = 6, dailyGoal = 20,
        ),
        stats = StudyStatsInfo(
            heatmap = List(91) { if (it < 79 && it % 4 == 0) 0 else 1 + it * 7 % 16 },
            forecast = listOf(23, 31, 18, 26, 12, 9, 20),
            msPerCard = 23_000,
        ),
    )

    private fun checkOverview(language: String, dark: Boolean, firstDeck: String) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val config = Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) }
        val localized = context.createConfigurationContext(config)
        val direction = if (language == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr
        var action = ""
        compose.setContent {
            CompositionLocalProvider(
                LocalContext provides localized, LocalResources provides localized.resources, LocalLayoutDirection provides direction,
            ) {
                LumenTestTheme(darkTheme = dark) {
                    LumenStudy(
                        home, showStreak = true, onStart = { action = "start" }, onPractice = { action = "practice" },
                        onDeck = { action = it.deck }, onSettings = {}, onStatistics = {}, onTimer = {},
                        onQuiz = {}, onNewDeck = {}, onMakeCards = {}, onFromNote = { action = "note" },
                    )
                }
            }
        }
        compose.onNodeWithTag("studyGoal").assertIsDisplayed()
        compose.onNodeWithTag("studyStreak").assertIsDisplayed()
        if (InstrumentationRegistry.getArguments().getString("lumenShots") == "true" && language != "nl") {
            val shot = when {
                dark -> org.inkstead.app.lumen.ReadingShot.Dark
                language == "ar" -> org.inkstead.app.lumen.ReadingShot.Arabic
                else -> org.inkstead.app.lumen.ReadingShot.Light
            }
            val device = if (config.smallestScreenWidthDp >= 600) "tablet" else "phone"
            val output = context.filesDir.resolve("lumen-review/study").apply { mkdirs() }
            val image = compose.onRoot().captureToImage().asAndroidBitmap()
            output.resolve("$device-${shot.file}-overview.png").outputStream().use {
                check(image.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it))
            }
        }
        compose.onNodeWithTag("studyPractice").performClick()
        compose.runOnIdle { assertEquals("practice", action) }
        compose.onNodeWithTag("studyStart").assertIsDisplayed().performClick()
        compose.runOnIdle { assertEquals("start", action) }
        compose.onNodeWithTag("studyCardsFromNote").performScrollTo().performClick()
        compose.runOnIdle { assertEquals("note", action) }
        compose.onNodeWithText(firstDeck, useUnmergedTree = true).assertExists()
        if (language == "en" && !dark) {
            compose.onNodeWithText("No reviews in the last 30 days", useUnmergedTree = true).assertExists()
            compose.onNodeWithTag("studyRetention:Biology", useUnmergedTree = true).performScrollTo().assertIsDisplayed()
            if (InstrumentationRegistry.getArguments().getString("lumenShots") == "true") org.inkstead.app.lumen.ReadingShot.Light.save("study", "deck-retention")
        }
        compose.onNodeWithTag("studyDeck:Biology").performScrollTo().performClick()
        compose.runOnIdle { assertEquals("Biology", action) }
    }

    @Test
    fun lightEnglish() = checkOverview("en", false, "4 new · 5 cards")

    @Test
    fun darkEnglish() = checkOverview("en", true, "4 new · 5 cards")

    @Test
    fun lightDutch() = checkOverview("nl", false, "4 nieuw · 5 kaarten")

    @Test
    fun lightArabic() = checkOverview("ar", false, String.format(Locale.forLanguageTag("ar"), "%d بطاقات جديدة · %d بطاقات", 4, 5))
}
