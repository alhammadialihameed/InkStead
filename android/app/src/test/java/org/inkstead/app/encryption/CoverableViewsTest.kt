// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * Every Android view that can sit in a notebook or a note hides under a lock cover: in these folders an AndroidView is
 * only ever a CoverableAndroidView, so the next one (like the zoom window's second ink surface) can't be missed.
 */
class CoverableViewsTest {
    private val src = File("src/main/java/org/inkstead/app")
    private val folders = listOf("editor", "canvas", "inkblock", "markdown")
    private val plain = Regex("""(?<![A-Za-z])AndroidView\s*\(""")

    @Test
    fun everyAndroidViewInANotebookIsCoverable() {
        val found = folders.flatMap { folder ->
            File(src, folder).walkTopDown().filter { it.extension == "kt" }.flatMap { file ->
                file.readLines().mapIndexedNotNull { i, line -> if (plain.containsMatchIn(line)) "${file.path}:${i + 1}" else null }
            }.toList()
        }
        assertTrue("use CoverableAndroidView instead: $found", found.isEmpty())
        // The zoom window's ink surface is one of them.
        assertTrue(File(src, "canvas/CanvasViews.kt").readText().contains("CoverableAndroidView("))
    }
}
