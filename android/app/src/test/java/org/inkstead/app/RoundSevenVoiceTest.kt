// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import org.inkstead.app.speech.VoiceRead

class RoundSevenVoiceTest {
    @Test fun firstFailureIsDifferentFromRefresh() {
        assertEquals(VoiceRead.Failed, VoiceRead.Loading.afterFailure())
        assertEquals(VoiceRead.Loaded, VoiceRead.Loaded.afterFailure())
    }
}
