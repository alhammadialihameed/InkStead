// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.voice

import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.junit.Assert.*
import org.junit.Test
import java.io.File

class LumenVoiceTest {
    @Test
    fun voiceIsIndependentAndPartOfAll() {
        val flags = LumenFlags({ "false" }, { _, _ -> }, debugBuild = false)
        assertFalse(flags.voice)
        flags.set(LumenArea.Voice, true)
        assertTrue(flags.voice)
        assertFalse(flags.shell)
        assertEquals(setOf(LumenArea.Voice), LumenFlags.areasIn("voice,lumen.voice"))
        assertTrue(LumenArea.Voice in LumenFlags.ALL_FOR_THIS_RUN)
    }

    @Test
    fun theClockAndDurationStayTogetherInArabic() {
        assertEquals("\u2066١:٠٥ / ٢:٠٠:١٠\u2069", isolateTime("١:٠٥ / ٢:٠٠:١٠", true))
        assertEquals("\u20660:07\u2069", isolateTime("0:07", true))
        assertEquals("0:07", isolateTime("0:07", false))
    }

    @Test
    fun theViewsOnlyReceiveValuesAndCallbacks() {
        val files = File("src/main/java/org/inkstead/app/lumen/voice").listFiles { f -> f.extension == "kt" }.orEmpty()
        assertTrue(files.isNotEmpty())
        val forbidden = Regex("""VoiceNoteRecorder|VoicePlayer|AudioRecorder|AudioPlayer|MediaRecorder|MediaPlayer|MicEncoder|SpeechQueue|SpeechBridge|SpeechLibrary|InkRepository|java\.io|java\.net|android\.media|okhttp|KeyStore|SecretStore|SharedPreferences|waveform\(""")
        for (file in files) {
            val match = forbidden.find(file.readText())
            assertNull("${file.name} reaches ${match?.value}", match)
        }
    }
}
