// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.a11y

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.toColorScheme
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.PageRecognition
import org.inkstead.app.recognize.InkLines
import org.inkstead.app.recognize.TracePoint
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
    fun toolIsSaidWhenItChangesOnly() {
        assertFalse(AnnouncementPolicy.announcesTool(null, EditorTool.Ballpoint))
        assertFalse(AnnouncementPolicy.announcesTool(EditorTool.Ballpoint, EditorTool.Ballpoint))
        assertTrue(AnnouncementPolicy.announcesTool(EditorTool.Ballpoint, EditorTool.Eraser))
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
        assertNull(AnnouncementPolicy.sync(null, Line.NoDeviceNearby))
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

    @Test
    fun libraryItemsHaveTheirMenuAsActions() {
        assertEquals(
            listOf(ItemA11yAction.Open, ItemA11yAction.Pin, ItemA11yAction.Rename, ItemA11yAction.Move, ItemA11yAction.Delete),
            ItemA11yAction.forItem(pinned = false, canPin = true),
        )
        assertTrue(ItemA11yAction.Unpin in ItemA11yAction.forItem(pinned = true, canPin = true))
        assertFalse(ItemA11yAction.forItem(pinned = false, canPin = false).any { it == ItemA11yAction.Pin || it == ItemA11yAction.Unpin })
    }

    @Test
    fun textBoxesAndImagesAreTheirOwnElements() {
        assertEquals("Title. bold", PageObjectA11y.of(ObjectKind.Text, """{"md":"# Title\n**bold**"}""")?.text)
        assertNull("an empty text box is left out", PageObjectA11y.of(ObjectKind.Text, """{"md":"  "}"""))
        assertEquals(PageObjectA11y(isImage = true, text = "A cat"), PageObjectA11y.of(ObjectKind.Image, """{"alt":" A cat "}"""))
        assertEquals(PageObjectA11y(isImage = true, text = ""), PageObjectA11y.of(ObjectKind.Image, "{}"))
        assertNull(PageObjectA11y.of(ObjectKind.Connector, "{}"))
    }

    @Test
    fun pageObjectsReadByLineFromTheLeadingSide() {
        val rects = listOf(
            InkRect(300f, 10f, 100f, 40f), // top right
            InkRect(20f, 300f, 100f, 40f), // bottom
            InkRect(20f, 20f, 100f, 40f), // top left, a bit lower: same line
        )
        assertEquals(listOf(2, 0, 1), PageObjectA11y.readingOrder(rects, rightToLeft = false))
        assertEquals(listOf(0, 2, 1), PageObjectA11y.readingOrder(rects, rightToLeft = true))
    }

    @Test
    fun recognizeThisPageSaysWhatHappened() {
        assertEquals(R.string.a11y_recognizing_page, PageDescription.recognitionMessage(PageRecognition.Started("p")))
        assertEquals(R.string.a11y_page_recognized, PageDescription.recognitionMessage(PageRecognition.Finished("p", "milk")))
        assertEquals(R.string.a11y_no_handwriting, PageDescription.recognitionMessage(PageRecognition.Finished("p", null)))
        assertEquals(R.string.a11y_recognize_failed, PageDescription.recognitionMessage(PageRecognition.Failed("p")))
    }

    @Test
    fun handwritingIsReadLineByLine() {
        fun stroke(x: Float, y: Float, h: Float = 10f) = listOf(TracePoint(x, y, 0), TracePoint(x + 5, y + h, 10))
        // Written out of order: the second line's first word, then the first line, then the rest.
        val a2 = stroke(0f, 40f)
        val a1 = stroke(0f, 0f)
        val b1 = stroke(20f, 2f)
        val b2 = stroke(20f, 41f)
        // A tall stroke (a "l") whose middle lies in the first line belongs to it.
        val tall = stroke(40f, -4f, 18f)
        val lines = InkLines.group(listOf(a2, a1, b1, b2, tall, emptyList()))
        assertEquals(listOf(listOf(a1, b1, tall), listOf(a2, b2)), lines)

        val words = InkLines.words(listOf("hello world", "hallo world", "hello"), line = 1, conf = 0.9)
        assertEquals(listOf("hello", "world"), words.map { it.text })
        assertEquals(listOf("hallo"), words[0].alt)
        assertTrue(words[1].alt.isEmpty())
        assertTrue(words.all { it.line == 1 })
        assertTrue(InkLines.words(emptyList(), line = 0, conf = 0.9).isEmpty())
    }

    @Test
    fun textColorsMeetTheContrastMinimumInEveryTheme() {
        // The Material roles that text uses, on the surfaces it sits on (UI-22). The token pairs
        // themselves are checked by tools/tokens/test_contrast.py.
        for (theme in InkTokens.Theme.entries) {
            val dark = theme == InkTokens.Theme.DARK || theme == InkTokens.Theme.HC_DARK
            val scheme = theme.colors.toColorScheme(dark)
            val minimum = if (theme == InkTokens.Theme.HC_LIGHT || theme == InkTokens.Theme.HC_DARK) 7.0 else 4.5
            val pairs = listOf(
                "onSurface" to (scheme.onSurface to scheme.surface),
                "onSurfaceVariant" to (scheme.onSurfaceVariant to scheme.surface),
                "onSurfaceVariant on container" to (scheme.onSurfaceVariant to scheme.surfaceContainer),
                "onSurfaceVariant on variant" to (scheme.onSurfaceVariant to scheme.surfaceVariant),
                "primary" to (scheme.primary to scheme.surface),
                "onPrimary" to (scheme.onPrimary to scheme.primary),
                "onPrimaryContainer" to (scheme.onPrimaryContainer to scheme.primaryContainer),
                "error" to (scheme.error to scheme.surface),
            )
            for ((name, pair) in pairs) {
                val ratio = contrast(pair.first, pair.second)
                assertTrue("${theme.id} $name is ${"%.2f".format(ratio)}:1", ratio >= minimum)
            }
        }
    }

    @Test
    fun newContentIsSaidAtMostEveryThirtySeconds() {
        val now = 1_000_000L
        assertEquals(30_000L, AnnouncementPolicy.REMOTE_INTERVAL_MS)
        assertTrue(AnnouncementPolicy.announcesRemote(null, now))
        assertFalse(AnnouncementPolicy.announcesRemote(now - 29_000, now))
        assertTrue(AnnouncementPolicy.announcesRemote(now - 30_000, now))
    }

    @Test
    fun newContentNamesTheOtherDevice() {
        val status = org.inkstead.app.library.SyncStatus.Off.copy(
            state = org.inkstead.app.library.SyncState.Online, lastChangeDevice = "b", lastChangeMs = 5,
        )
        val devices = listOf(
            org.inkstead.app.library.DeviceInfo("a", "This tablet", "android", 0, thisDevice = true),
            org.inkstead.app.library.DeviceInfo("b", "Galaxy Tab", "android", 0, thisDevice = false),
        )
        assertEquals("Galaxy Tab", org.inkstead.app.library.SyncWays.lastChangeFrom(status, devices)?.name)
        assertNull(org.inkstead.app.library.SyncWays.lastChangeFrom(status.copy(lastChangeDevice = "a"), devices))
    }

    @Test
    fun theLargeToolbarLabelShowsPastOneAndAHalf() {
        assertFalse(AnnouncementPolicy.showsLargeToolbarLabel(1f))
        assertFalse(AnnouncementPolicy.showsLargeToolbarLabel(1.5f))
        assertTrue(AnnouncementPolicy.showsLargeToolbarLabel(2f))
    }

    @Test
    fun theAnnouncementSettingsStartOnAndFollowYou() {
        val settings = org.inkstead.app.ui.AppSettings(null)
        assertTrue(settings.announceToolChanges)
        assertTrue(settings.announceRemoteChanges)
        settings.updateAnnounceToolChanges(false)
        settings.updateAnnounceRemoteChanges(false)
        assertFalse(settings.announceToolChanges)
        assertTrue(org.inkstead.app.ui.AppSettings.KEY_ANNOUNCE_TOOL in org.inkstead.app.ui.AppSettings.SYNCED_KEYS)
        assertTrue(org.inkstead.app.ui.AppSettings.KEY_ANNOUNCE_REMOTE in org.inkstead.app.ui.AppSettings.SYNCED_KEYS)
        settings.restoreDefaults(org.inkstead.app.ui.SettingsGroup.Accessibility)
        assertTrue(settings.announceToolChanges)
        assertTrue(settings.announceRemoteChanges)
    }

    private fun contrast(a: Color, b: Color): Double {
        val (hi, lo) = listOf(a.luminance().toDouble(), b.luminance().toDouble()).sortedDescending()
        return (hi + 0.05) / (lo + 0.05)
    }
}
