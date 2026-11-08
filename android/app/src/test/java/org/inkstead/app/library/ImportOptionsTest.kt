// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Finishing ORG-19: the sheet's options, backups, and OneNote through a Microsoft account. */
class ImportOptionsTest {

    @Test
    fun optionsArePerAppAndStartAsThePrototype() {
        assertEquals(listOf(ImportOption.Folders, ImportOption.Ink, ImportOption.Recognize), ImportApp.Goodnotes.options)
        assertEquals(ImportOption.entries, ImportApp.Notability.options)
        assertEquals(ImportOption.entries, ImportApp.OneNote.options)
        assertEquals(ImportApp.Goodnotes.options, ImportApp.StarNote.options)
        assertTrue(ImportApp.Obsidian.options.isEmpty())
        val choices = ImportChoices()
        assertEquals(listOf(true, true, true, false), ImportOption.entries.map { it.isOn(choices) })
        val flat = ImportOption.Ink.toggled(choices)
        assertFalse(flat.keepInk)
        assertTrue(flat.keepFolders)
        assertTrue(ImportOption.Recognize.toggled(choices).recognizeNow)
    }

    @Test
    fun backupsAndSignIn() {
        assertTrue(ImportApp.OneNote.signsIn)
        assertFalse(ImportApp.Evernote.signsIn)
        assertEquals(
            listOf(ImportApp.Goodnotes, ImportApp.Notability, ImportApp.Noteful, ImportApp.StarNote),
            ImportApp.entries.filter { it.takesBackup },
        )
        assertTrue(BackupFiles.isBackup("Noteful Backup.NBK"))
        assertTrue(BackupFiles.isBackup("export.zip"))
        assertFalse(BackupFiles.isBackup("Biology.pdf"))
        assertTrue(BackupFiles.isPdf("Biology.PDF"))
    }

    @Test
    fun oneNoteClientIdAndRedirect() {
        assertEquals("abc", OneNoteConfig.clientId("abc", "drive"))
        // Without its own id the OneDrive app registration is used.
        assertEquals("drive", OneNoteConfig.clientId(" ", "drive"))
        assertFalse(OneNoteConfig.isConfigured(OneNoteConfig.clientId("", "")))
        assertEquals("org.inkstead.app://onenote", OneNoteConfig.REDIRECT_URI)
        assertTrue(OneNoteConfig.isRedirect(OneNoteConfig.REDIRECT_URI + "?code=x&state=y"))
        assertTrue(OneNoteConfig.isRedirect("org.inkstead.app:/onenote?code=x&state=y"))
        assertFalse(OneNoteConfig.isRedirect("org.inkstead.app://oauth?code=x&state=y"))
        assertFalse(OneNoteConfig.isRedirect("org.inkstead.app:/oauth?code=x&state=y"))
        assertFalse(OneNoteConfig.isRedirect("https://evil.example/onenote?code=x"))
        assertFalse(OneNoteConfig.isRedirect(null))
    }

    @Test
    fun theBridgeIsNullWithoutTheCore() {
        assertNull(ImportOptionsBridge.load("org.inkstead.app.core.NativeImportOptions", coreIsNative = false))
        assertNull(ImportOptionsBridge.load("org.inkstead.app.core.Missing", coreIsNative = true))
    }

    @Test
    fun aStubAccountImportsTheChosenNotebook() {
        val library = StubCore().openLibrary("memory", null)
        val service = StubOneNoteService()
        val session = service.signInFinish("org.inkstead.app:/onenote?code=x&state=stub")
        assertEquals(listOf("School", "Home"), session.notebooks().map { it.name })
        val report = session.import(library, listOf("nb-school"), "", ImportChoices())
        assertEquals("School", report.folder)
        assertEquals(2, report.notes)
        val progress = session.progress()
        assertEquals(2, progress.pages)
        assertEquals(2, progress.pagesDone)
        assertTrue(library.listFolder("School", SortOrder.Default).any { it.name == "Chemistry" })
        session.signOut()
        assertTrue(runCatching { session.notebooks() }.isFailure)
    }

    @Test
    fun withoutFoldersEverythingGoesIntoOneFolder() {
        val library = StubCore().openLibrary("memory", null)
        val session = StubOneNoteService().signInFinish("x")
        val report = session.import(library, listOf("nb-school", "nb-home"), "", ImportChoices(keepFolders = false))
        assertEquals("OneNote", report.folder)
        assertEquals(0, report.folders)
        assertEquals(3, library.listFolder("OneNote", SortOrder.Default).size)
    }
}
