// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import org.junit.Assert.assertNull
import org.junit.Test

class AudioBridgeTest {
    @Test
    fun missingAdapterMeansNoAudio() {
        // Without bindings that carry the M5 API, NativeAudio is not compiled and the editor
        // shows no microphone button.
        assertNull(AudioBridge.load("org.inkstead.app.core.NoSuchAudio"))
        assertNull(AudioBridge.load("java.lang.String"))
    }
}
