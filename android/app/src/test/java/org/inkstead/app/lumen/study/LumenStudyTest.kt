// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.study

import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.contrastRatio
import org.inkstead.app.study.heatColor
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.study.DeckInfo
import org.inkstead.app.ui.AppSettings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.LocalDate
import java.util.Locale

class LumenStudyTest {
    @Test fun shortcutsRespectTextScaleAndAvailableWidth() {
        assertEquals(4, shortcutColumns(500f, 1f, 4))
        assertEquals(2, shortcutColumns(350f, 1f, 4))
        assertEquals(1, shortcutColumns(350f, 1.5f, 4))
    }

    @Test fun emptyDaysStayEmptyAndActivityUsesFourLevels() {
        assertEquals(0, activityLevel(0, 0))
        assertEquals(listOf(0, 1, 2, 3, 4), listOf(0, 1, 5, 9, 16).map { activityLevel(it, 16) })
        // Tablet card width fills 13 weeks without capping at the narrow phone cell size.
        assertTrue(activityCellSide(380f, weeks = 13) > 22f)
        assertEquals(28f, activityCellSide(600f, weeks = 13), 0.01f)
    }

    @Test
    fun retentionCountsReviewsOnly() {
        val stats = org.inkstead.app.study.StudyStatsInfo(retentionPeriod = 83.6f, ratingsPeriod = 20)
        assertEquals(DeckRetention(null, 0), stats.deckRetention())
        assertEquals(DeckRetention(84, 6), stats.copy(reviewsPeriod = 6).deckRetention())
    }

    @Test
    fun studyHasItsOwnSwitch() {
        val flags = AppSettings.inMemory().lumen.apply { LumenArea.entries.forEach { set(it, false) } }
        assertFalse(flags.study)
        assertEquals(setOf(LumenArea.Study), LumenFlags.areasIn("lumen.study"))
        assertTrue(LumenArea.Study in LumenFlags.ALL_FOR_THIS_RUN)
        flags.set(LumenArea.Study, true)
        assertTrue(flags.study)
        assertFalse(flags.shell)
    }

    @Test
    fun titleAndSplitCountEachCardOnce() {
        val parent = DeckInfo("bio", "Bio", 0, 3, 2, 1, 30, "")
        val child = DeckInfo("bio/cell", "Cell", 1, 1, 1, 1, 8, "")
        val other = DeckInfo("chem", "Chem", 0, 0, 3, 0, 10, "")
        assertEquals(StudySummary(2, 40, 3, 5, 1), studySummary(listOf(parent, child, other)))
        assertEquals(StudySummary(0, 0, 0, 0, 0), studySummary(emptyList()))
    }

    @Test
    fun forecastStartsTodayAndNeverInventsDays() {
        val today = LocalDate.of(2026, 12, 31)
        val week = forecastDays((1..30).toList(), today, Locale.US)
        assertEquals(listOf("Thu", "Fri", "Sat", "Sun", "Mon", "Tue", "Wed"), week.map { it.first })
        assertEquals((1..7).toList(), week.map { it.second })
        assertEquals(listOf("Thu" to 0), forecastDays(listOf(0), today, Locale.US))
        assertTrue(forecastDays(emptyList(), today, Locale.US).isEmpty())
    }

    @Test
    fun emptyEdgesAndAllFourStudyLevelsStandOutOnTheCard() {
        for (ink in listOf(InkTokens.light, InkTokens.dark)) {
            val colors = activityColors(ink)
            assertEquals(ink.surfaceSunken, colors.first())
            colors.drop(1).forEach { fill ->
                assertTrue(contrastRatio(fill, ink.surfaceRaised) >= 3f)
                assertTrue(contrastRatio(fill, ink.surfaceSunken) >= 3f)
            }
            assertTrue(contrastRatio(ink.outlineStrong, ink.surfaceRaised) >= 3f)
            for (level in 1..4) {
                val fill = heatColor(level, ink, outlined = true)
                val ratio = contrastRatio(fill, ink.surfaceRaised)
                assertTrue("level $level contrast $ratio", ratio >= 3f)
                assertTrue(contrastRatio(fill, ink.surfaceSunken) >= 3f)
            }
        }
    }

    @Test fun activityHasFiveDistinctStepsAndTodayStandsOut() {
        for (ink in listOf(InkTokens.light, InkTokens.dark)) {
            val colors = softActivityColors(ink)
            assertEquals(5, colors.distinct().size)
            assertEquals(ink.accent, colors.last())
            assertTrue(contrastRatio(forecastTint(ink), ink.surfaceRaised) > 1.15f)
            assertTrue(contrastRatio(forecastTint(ink), ink.accent) > 1.5f)
        }
    }

    @Test
    fun overviewOnlyRendersLoadedData() {
        val source = File("src/main/java/org/inkstead/app/lumen/study/LumenStudy.kt").readText()
        for (api in listOf("InkRepository", "StudyLibrary", "StudyBridge", "StudyHome.load", ".studying", ".queue(",
            ".rate(", ".stats(", "CoreBridge", "uniffi", "java.io", "java.net", "okhttp", "KeyStore", "SecretStore")) {
            assertFalse(api, api in source)
        }
    }
}
