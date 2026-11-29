// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import org.inkstead.app.audio.asksToKeepGoing
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Owner-kept rows, flow 5: searching voice notes, and the question after hours of recording. */
class OwnerKeptVoiceTest {
    private fun message(id: String, text: String, heading: String = "Nov 29, 2026, 09:14") = VoiceMessage(
        id, VoiceMessageKind.Voice, 0, heading, null, null, 0, "en", "", text, TranscriptState.Done, 0, "",
    )

    @Test
    fun searchKeepsTheMessagesWithEveryWord() {
        val all = listOf(message("a", "Buy graph paper for the lab"), message("b", "Call the library"), message("c", "Paper is due Friday"))
        assertEquals(all, VoiceSearch.filter(all, "  "))
        assertEquals(listOf("a", "c"), VoiceSearch.filter(all, "PAPER").map { it.id })
        assertEquals(listOf("a"), VoiceSearch.filter(all, "paper lab").map { it.id })
        // The heading (the day and time) counts too.
        assertEquals(1, VoiceSearch.filter(listOf(message("d", "", heading = "Dec 1, 2026")), "dec 1").size)
    }

    @Test
    fun aRecordingAsksOnceAfterFourHours() {
        assertFalse(asksToKeepGoing(3 * 3_600_000L, asked = false))
        assertTrue(asksToKeepGoing(4 * 3_600_000L, asked = false))
        assertFalse(asksToKeepGoing(5 * 3_600_000L, asked = true))
    }
}
