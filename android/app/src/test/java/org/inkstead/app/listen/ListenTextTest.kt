// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.listen

import org.inkstead.app.ai.AiListenService
import org.inkstead.app.ai.AiPlan
import org.inkstead.app.ai.ListenVoices
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** AUD-26: Listen to a note, as Apple's ListenTests (#868) and HarmonyOS's ListenText.test (#883). */
class ListenTextTest {
    private fun words(n: Int) = ListenUtterance(List(n) { "word" }.joinToString(" "), "en")

    @Test
    fun timesAreEstimatedAt160WordsAMinute() {
        assertEquals(60.0, ListenText.seconds(listOf(words(100), words(60)), 1f), 0.001)
        assertEquals(40.0, ListenText.seconds(listOf(words(160)), 1.5f), 0.001)
        assertEquals(0.0, ListenText.seconds(emptyList(), 1f), 0.0)
    }

    @Test
    fun theClockIsMinutesAndSeconds() {
        assertEquals("1:55", ListenText.clock(115.0))
        assertEquals("0:00", ListenText.clock(-3.0))
        assertEquals("10:05", ListenText.clock(604.6))
    }

    @Test
    fun speedsAndLanguages() {
        assertEquals(listOf("1×", "1.25×", "1.5×"), ListenText.SPEEDS.map(ListenText::speedLabel))
        assertEquals("ar", ListenText.language("ar", "en"))
        assertEquals("en", ListenText.language("", "en"))
    }

    /** Without the core: the best voice of the language, and a pair for a conversation. */
    private val stub = object : AiListenService {
        override fun listenScript(path: String): List<ListenUtterance> = emptyList()
        override fun prepareListenConversation(path: String, key: String?): AiPlan = throw UnsupportedOperationException()
        override fun conversationScript(plan: AiPlan, noteLang: String): List<ListenUtterance> = emptyList()
    }

    @Test
    fun theBestVoiceOfTheLanguageIsPicked() {
        val voices = listOf(ListenVoice("en-a", "en-US", 1), ListenVoice("en-b", "en-GB", 3), ListenVoice("ar-a", "ar", 2))
        assertEquals("en-b", stub.pickVoice("en", voices, null, "NL"))
        assertEquals("en-a", stub.pickVoice("en", voices, "en-a", "NL"))
        assertNull(stub.pickVoice("nl", voices, null, "NL"))
        assertEquals(listOf("en-b", "en-a"), stub.conversationVoices("en", voices, "NL"))
        assertEquals(listOf("ar-a", "ar-a"), stub.conversationVoices("ar", voices, "NL"))
        assertTrue(stub.conversationVoices("nl", voices, "NL").isEmpty())
        assertTrue(ListenVoices.sameLanguage("en_GB", "en"))
    }

    @Test
    fun aViewIsReadByParagraphWithoutMarks() {
        val script = stub.listenScriptOf("## Key points\n\n- The **period** depends on length.\n\nNot on mass.", "en")
        assertEquals(listOf("Key points", "The period depends on length.", "Not on mass."), script.map { it.text })
        assertTrue(script.first().heading)
    }
}
