// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SpeechErrorsTest {
    @Test
    fun cleanDropsTheCorePrefixes() {
        assertEquals(
            "Speech recognition is off for Inkstead",
            SpeechErrors.clean("invalid argument: transcription: speech recognition is off for Inkstead"),
        )
        assertEquals("", SpeechErrors.clean(null))
    }

    @Test
    fun aMissingListTellsUnpublishedFromOffline() {
        assertTrue(SpeechErrors.isMissingList("detail=the model list is not available; connect and try again"))
        assertEquals(
            SpeechErrors.ModelList.NotOnline,
            SpeechErrors.modelList("detail=model manifest not available (https://example/manifest.json: HTTP 404)"),
        )
        assertEquals(SpeechErrors.ModelList.Unreachable, SpeechErrors.modelList("detail=model manifest not available (error sending request)"))
    }
}
