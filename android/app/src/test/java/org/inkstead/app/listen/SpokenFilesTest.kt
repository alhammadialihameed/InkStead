// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.listen

import java.nio.file.Files
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AUD-26 "Save as recording": when the spoken version fails halfway, the pieces written so far
 * are deleted, since they hold the note's text as audio, outside any encryption.
 */
class SpokenFilesTest {
    @Test
    fun aFailedSaveLeavesNoPieces() {
        val dir = Files.createTempDirectory("spoken").toFile()
        val files = (0..2).map { java.io.File(dir, "spoken-$it.wav") }
        files[0].writeText("first piece")
        files[1].writeText("half a piece")
        var failure: Throwable? = null
        NoteSpeaker.failed(files, IllegalStateException("tts failed")) { failure = it.exceptionOrNull() }
        assertTrue(failure is IllegalStateException)
        for (f in files) assertFalse("${f.name} stayed", f.exists())
        dir.deleteRecursively()
    }
}
