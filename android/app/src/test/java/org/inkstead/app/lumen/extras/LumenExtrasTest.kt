// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.extras

import java.io.File
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LumenExtrasTest {
    @Test fun restoreSkipsLockedItemsAndWholeMixedFolders() {
        val entry = org.inkstead.app.library.TrashEntry("a", "One", org.inkstead.app.library.ItemKind.Note, "", 0, 3)
        val locked = entry.copy(id = "b", locked = true)
        val mixed = locked.copy(id = "c", kind = org.inkstead.app.library.ItemKind.Folder)
        assertEquals(listOf("a"), org.inkstead.app.ui.restoreCandidates(listOf(locked, entry, mixed)))
        assertTrue(org.inkstead.app.ui.restoreCandidates(listOf(locked, mixed)).isEmpty())
    }

    @Test
    fun theFlagIsIndependentAndIncludedInAll() {
        val flags = LumenFlags({ "false" }, { _, _ -> }, debugBuild = true)
        assertFalse(flags.extrasEnabled)
        flags.set(LumenArea.ExtraPlaces, true)
        assertFalse(flags.extrasEnabled)
        flags.set(LumenArea.Extras, true)
        assertTrue(flags.extrasEnabled)
        assertTrue(LumenArea.Extras in LumenFlags.ALL_FOR_THIS_RUN)
        assertEquals(setOf(LumenArea.Extras), LumenFlags.areasIn("lumen.extras"))
    }

    @Test
    fun aMixedScriptLocationAndItsDatesStaySeparate() {
        assertEquals("\u2068دروس\u2069 · \u206812/09\u2069 · \u20685 days\u2069", trashDetail("دروس", "12/09", "5 days"))
    }

    @Test
    fun presentationDoesNotReachTheLibraryOrSecrets() {
        val files = File("src/main/java/org/inkstead/app/lumen/extras").walkTopDown().filter { it.extension == "kt" }.toList()
        assertTrue(files.isNotEmpty())
        val forbidden = listOf(
            "InkRepository", "InkLibraryHandle", "InkCore", "CoreBridge", "GraphBridge", "KnowledgeBridge", "GraphApi",
            "org.inkstead.core", "SharedPreferences", "java.io", "java.net", "okhttp", "KeyStore", "SecretStore", "javax.crypto",
            "deleteTrash(", "emptyTrash(", "restoreTrash(", "BackupModel", "EncryptionModel", "CrashCenter",
        )
        for (file in files) {
            val code = file.readText()
            for (word in forbidden) assertFalse("${file.name} uses $word", word in code)
        }
    }
}
