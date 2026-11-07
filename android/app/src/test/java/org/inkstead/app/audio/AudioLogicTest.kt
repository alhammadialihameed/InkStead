// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import org.inkstead.app.ink.InkRect
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Locale

class AudioLogicTest {

    @Test
    fun adtsHeaderForA48kMonoFrame() {
        val h = Adts.header(payload = 200, sampleRate = 48_000, channels = 1)
        assertEquals(7, h.size)
        // Sync word, MPEG-4, no CRC.
        assertEquals(0xFF, h[0].toInt() and 0xFF)
        assertEquals(0xF1, h[1].toInt() and 0xFF)
        // AAC LC (object type 2 written as 1), 48 kHz is index 3, one channel.
        assertEquals(1, (h[2].toInt() and 0xFF) ushr 6)
        assertEquals(3, ((h[2].toInt() and 0xFF) ushr 2) and 0xF)
        val channels = (((h[2].toInt() and 1) shl 2) or ((h[3].toInt() and 0xFF) ushr 6))
        assertEquals(1, channels)
        assertEquals(207, Adts.frameLength(h))
        // Buffer fullness 0x7FF and a single raw data block.
        assertEquals(0x1F, h[5].toInt() and 0x1F)
        assertEquals(0xFC, h[6].toInt() and 0xFF)
    }

    @Test
    fun adtsLengthsRoundTrip() {
        for (n in listOf(0, 1, 255, 256, 1024, 2048, 8000)) {
            assertEquals(n + 7, Adts.frameLength(Adts.header(n, 44_100, 2)))
        }
        assertEquals(-1, Adts.frameLength(byteArrayOf(0, 0, 0, 0, 0, 0, 0)))
        assertEquals(48_000, Adts.sampleRateOf(Adts.frequencyIndex(48_000)))
    }

    @Test(expected = IllegalArgumentException::class)
    fun adtsRefusesUnknownRates() {
        Adts.header(10, 50_000, 1)
    }

    @Test
    fun timesUseMinutesThenHours() {
        assertEquals("0:00", AudioTime.format(0))
        assertEquals("0:09", AudioTime.format(9_999))
        assertEquals("12:34", AudioTime.format(754_120))
        assertEquals("1:00:00", AudioTime.format(3_600_000))
        assertEquals("2:05:07", AudioTime.format((2 * 3600 + 5 * 60 + 7) * 1000L))
        assertEquals("0:00", AudioTime.format(-5))
    }

    @Test
    fun arabicIndicDigitsOnlyWhenAsked() {
        assertEquals("١٢:٣٤", AudioTime.format(754_120, arabicDigits = true))
        assertFalse(AudioTime.wantsArabicDigits(Locale.forLanguageTag("ar")))
        assertTrue(AudioTime.wantsArabicDigits(Locale.forLanguageTag("ar-u-nu-arab")))
        assertFalse(AudioTime.wantsArabicDigits(Locale.forLanguageTag("nl-NL")))
    }

    @Test
    fun speedStepsCycleUpAndWrap() {
        assertEquals(listOf(0.5f, 0.75f, 1f, 1.25f, 1.5f, 1.75f, 2f, 3f), PlaybackSpeeds.steps)
        assertEquals(1.25f, PlaybackSpeeds.next(1f))
        assertEquals(3f, PlaybackSpeeds.next(2f))
        assertEquals(0.5f, PlaybackSpeeds.next(3f))
        assertEquals(1f, PlaybackSpeeds.nearest(1.1f))
        assertEquals("1×", PlaybackSpeeds.label(1f))
        assertEquals("1.25×", PlaybackSpeeds.label(1.25f))
        assertEquals("0.5×", PlaybackSpeeds.label(0.5f))
    }

    @Test
    fun chunksTurnOverAfterChunkMsOfAudio() {
        // 1024 samples at 48 kHz is 21.33 ms; one second of audio is 46 frames.
        val clock = ChunkClock(chunkMs = 1_000, sampleRate = 48_000)
        val turns = (1..100).count { clock.frame() }
        assertEquals(2, turns)
        assertEquals(100 - 2 * 46, clock.framesInChunk.toInt())
        // 30 minutes as the core asks.
        val long = ChunkClock(30L * 60 * 1000)
        assertEquals(84_374, (1..84_374).count { !long.frame() })
        assertTrue(long.frame())
    }

    @Test
    fun timelineShowsMarksAndPageTurns() {
        val rec = Recording(
            id = "r_1", title = "Lecture", file = "r_1.m4a", started = "2026-10-25T09:00:00.000Z", durationMs = 100_000,
            events = listOf(
                RecordingEvent(0, RecordingEvent.KIND_PAGE, "p-1"),
                RecordingEvent(10_000, RecordingEvent.KIND_MARKER, ""),
                RecordingEvent(20_000, RecordingEvent.KIND_PAGE, "p-1"),
                RecordingEvent(50_000, RecordingEvent.KIND_PAGE, "p-2"),
                RecordingEvent(60_000, RecordingEvent.KIND_ROUTE, "bluetooth"),
                RecordingEvent(120_000, RecordingEvent.KIND_MARKER, "Exam"),
            ),
        )
        val m = AudioTimeline.markers(rec)
        assertEquals(listOf(0.1f, 0.5f, 1f), m.map { it.fraction })
        assertEquals(listOf("marker", "page", "marker"), m.map { it.event.kind })
        assertEquals(listOf(rec.events[1], rec.events[5]), rec.marks)
        assertEquals("m4a", rec.ext)
        assertTrue(AudioTimeline.markers(rec, 0).isEmpty())
    }

    @Test
    fun marksAreNumberedInTheOrderTheyHappened() {
        val late = RecordingEvent(40_000, RecordingEvent.KIND_MARKER, "Exam")
        val early = RecordingEvent(10_000, RecordingEvent.KIND_MARKER, "")
        val rec = Recording(
            id = "r_1", title = "Lecture", file = "r_1.m4a", started = "2026-10-25T09:00:00.000Z", durationMs = 60_000,
            // Out of order in the file: the numbers still follow the time.
            events = listOf(late, RecordingEvent(20_000, RecordingEvent.KIND_PAGE, "p-1"), early),
        )
        assertEquals(mapOf(early to 1, late to 2), AudioTimeline.markNumbers(rec.events))
        assertEquals(listOf(1, 2), AudioTimeline.markers(rec).filter { it.event.isMark }.sortedBy { it.fraction }.map { it.number })
        assertEquals(listOf(1 to early), AudioTimeline.marksBetween(rec, 0, 20_000))
        assertEquals(listOf(2 to late), AudioTimeline.marksBetween(rec, 20_000, Long.MAX_VALUE))
        assertTrue(AudioTimeline.marksBetween(rec, 41_000, 50_000).isEmpty())
    }

    @Test
    fun followPagePicksTheLastMomentAtOrBefore() {
        val moments = listOf(PageMoment(0, "p-1"), PageMoment(5_000, "p-2"), PageMoment(9_000, "p-1"))
        assertEquals("p-1", AudioTimeline.followPage(moments, 0))
        assertEquals("p-1", AudioTimeline.followPage(moments, 4_999))
        assertEquals("p-2", AudioTimeline.followPage(moments, 5_000))
        assertEquals("p-1", AudioTimeline.followPage(moments, 60_000))
        assertNull(AudioTimeline.followPage(listOf(PageMoment(10, "p-1")), 5))
    }

    @Test
    fun skipsStayInsideTheRecording() {
        assertEquals(0, AudioTimeline.skip(5_000, -15_000, 60_000))
        assertEquals(60_000, AudioTimeline.skip(50_000, 15_000, 60_000))
        assertEquals(35_000, AudioTimeline.skip(20_000, 15_000, 60_000))
        assertEquals(0, AudioTimeline.playFrom(1_500, 2_000))
        assertEquals(752_120, AudioTimeline.playFrom(754_120, 2_000))
    }

    @Test
    fun tapLinesJoinStrokesOfOneLineOfWriting() {
        val boxes = listOf(
            // "Damped oscillations" on one line, written in three strokes with small gaps.
            InkRect(100f, 100f, 40f, 20f),
            InkRect(150f, 98f, 60f, 24f),
            InkRect(222f, 102f, 30f, 18f),
            // The next line.
            InkRect(100f, 140f, 80f, 22f),
            // Far to the right on the first line: its own group.
            InkRect(500f, 100f, 40f, 20f),
        )
        val lines = TapLines.group(boxes)
        assertEquals(3, lines.size)
        val first = lines.first { it.top < 110f && it.left == 100f }
        assertEquals(252f, first.right)
        assertEquals(122f, first.bottom)
        assertTrue(lines.any { it.left == 500f })
        assertTrue(lines.any { it.top == 140f })
        assertTrue(TapLines.group(emptyList()).isEmpty())
    }

    @Test
    fun qualityAndChoices() {
        assertEquals(AudioQuality.Standard, AudioQuality.of(null))
        assertEquals(128_000, AudioQuality.of("high").bitrate)
        assertEquals(48_000, AudioQuality.of("speech").bitrate)
        assertEquals(listOf(0, 1, 2, 3, 5, 10), AudioChoices.leadIns)
        assertEquals(TapMarks.Dotted, TapMarks.of("unknown"))
        assertEquals(MicSource.BuiltIn, MicSource.of("builtin"))
        assertArrayEquals(intArrayOf(5, 10, 15, 30), AudioChoices.skipSteps.toIntArray())
    }
}
