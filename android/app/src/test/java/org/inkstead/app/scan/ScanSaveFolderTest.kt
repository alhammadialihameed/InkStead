// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Saving failed: Pick another folder (owner-kept rows, flow 10), only where there is a folder to pick. */
class ScanSaveFolderTest {
    private val library = ScanOrigin.Library("")
    private val notebook = ScanOrigin.Notebook("n1", "Lab.ink", "Lab", 2)

    private fun form(destination: ScanDestination) = SaveForm(destination, "Scan", "", recognize = false)

    @Test
    fun aPdfAndANewNotebookHaveAFolder() {
        assertTrue(ScanSave.hasFolder(form(ScanDestination.Pdf), library))
        assertTrue(ScanSave.hasFolder(form(ScanDestination.Pdf), notebook))
        assertTrue(ScanSave.hasFolder(form(ScanDestination.NotebookPages), library))
    }

    @Test
    fun anOpenNotebookAndANoteHaveNone() {
        assertFalse(ScanSave.hasFolder(form(ScanDestination.NotebookPages), notebook))
        assertFalse(ScanSave.hasFolder(form(ScanDestination.NoteAttachment), library))
    }
}
