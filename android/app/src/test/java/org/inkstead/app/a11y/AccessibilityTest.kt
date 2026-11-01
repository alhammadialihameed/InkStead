// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.a11y

import org.inkstead.app.R
import org.inkstead.app.library.SyncText.Line
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The page description and when TalkBack hears about saving and sync (UI-20, design/accessibility.md). */
class AccessibilityTest {
    @Test
    fun handwritingLinesBecomeSentences() {
        assertEquals("Shopping list. milk", PageDescription.spoken("Shopping list\n  milk \n\n"))
        assertEquals("", PageDescription.spoken(" \n "))
    }

    @Test
    fun longHandwritingIsCutAtAWord() {
        val spoken = PageDescription.spoken(List(400) { "word" }.joinToString(" "), limit = 50)
        assertTrue(spoken.length <= 51)
        assertTrue(spoken, spoken.endsWith("word…"))
    }

    @Test
    fun savedIsSaidAtMostOnceAMinute() {
        val now = 1_000_000L
        assertTrue(AnnouncementPolicy.announcesSaved(null, now))
        assertFalse(AnnouncementPolicy.announcesSaved(now - 10_000, now))
        assertTrue(AnnouncementPolicy.announcesSaved(now - 61_000, now))
    }

    @Test
    fun syncSaysTroubleAndItsEndOnly() {
        // Every edit goes through Syncing: not news.
        assertNull(AnnouncementPolicy.sync(null, Line.Syncing))
        assertNull(AnnouncementPolicy.sync(null, Line.UpToDate))
        assertNull(AnnouncementPolicy.sync(null, Line.Connecting))
        // Going offline is, once, with or without changes waiting.
        assertEquals(AnnouncementPolicy.SyncNews.Offline, AnnouncementPolicy.sync(null, Line.Offline))
        assertNull(AnnouncementPolicy.sync(Line.Offline, Line.OfflineWaiting))
        // Back up to date after trouble is.
        assertEquals(AnnouncementPolicy.SyncNews.UpToDate, AnnouncementPolicy.sync(Line.OfflineWaiting, Line.UpToDate))
        assertEquals(AnnouncementPolicy.SyncNews.UpToDate, AnnouncementPolicy.sync(Line.Attention, Line.UpToDate))
        // A problem is, but not twice.
        assertEquals(AnnouncementPolicy.SyncNews.Attention, AnnouncementPolicy.sync(Line.UpToDate, Line.Attention))
        assertNull(AnnouncementPolicy.sync(Line.Attention, Line.Attention))
    }

    @Test
    fun colorsHaveNamesAndOthersTheClosestOne() {
        assertEquals(R.string.a11y_color_blue, ColorNames.of("#1F5FBFFF"))
        assertEquals(R.string.a11y_color_red, ColorNames.of("#d62828"))
        // A custom color near the palette's red.
        assertEquals(R.string.a11y_color_red, ColorNames.of("#C02020FF"))
        assertEquals(R.string.a11y_color_yellow, ColorNames.of("#FFE14DFF"))
    }
}
