// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.cloudfolder

import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

/** The stub core's cloud folders: what the app runs on without the native core. */
class StubCloudFolderTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private val core = StubCore()
    private val support = StubCloudFolder { core.openLibrary(it, null) }

    @Test
    fun opensInCloudFolderModeWithAnEmptyStatus() {
        val handle = support.open("memory", "keys", null)
        val library = support.library(handle)!!
        assertTrue(library.isCloudFolder)
        assertEquals(CloudFolderStatus.EMPTY, library.rescan())
        assertEquals(CloudFolderStatus.EMPTY, library.status())
        // Libraries opened the usual way are not in a cloud folder.
        assertFalse(support.library(core.openLibrary("other", null))!!.isCloudFolder)
    }

    @Test
    fun aMirrorRunPullsWhatIsNewOnceAndThenIsUpToDate() {
        val library = support.library(support.open("memory", "keys", null))!!
        val tree = FakeTree().apply {
            put("Notes/Plan.md", "# Plan")
            put("Scan.pdf", "pdf")
        }
        val mirror = FolderMirror(tree, library, tmp.root, "Pixel Tablet")

        val first = mirror.run()
        assertEquals(2, first.steps)
        assertEquals("# Plan", tmp.root.resolve("Notes/Plan.md").readText())

        val second = mirror.run()
        assertEquals(0, second.steps)

        tree.put("Scan.pdf", "pdf, second edition")
        assertEquals(1, mirror.run().steps)
        assertEquals(CloudFolderText.state(second.status, reachable = true), FolderState.UpToDate)
    }
}
