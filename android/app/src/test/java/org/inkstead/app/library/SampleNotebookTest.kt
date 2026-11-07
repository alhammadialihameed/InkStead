// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import java.io.File
import java.nio.file.Files
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SampleNotebookTest {
    private fun bundle(lang: String): String? = File("src/main/assets/sample/$lang.json").takeIf { it.exists() }?.readText()

    @Test
    fun aNewLibraryGetsTheSampleWithItsOwnIds() {
        val root = Files.createTempDirectory("sample").toFile()
        File(root, ".DS_Store").writeText("")
        val folder = SampleNotebook.install(root, "nl", ::bundle)
        assertEquals("Welkom bij Inkstead.ink", folder)
        val dir = File(root, folder!!)
        val names = dir.list()!!.sorted()
        assertEquals(9, names.size)
        assertTrue(names.none { it.contains(SampleNotebook.PLACEHOLDER) })
        val book = JSONObject(File(dir, "book.json").readText())
        assertEquals("Welkom bij Inkstead", book.getString("title"))
        assertFalse(book.getString("id").contains(SampleNotebook.PLACEHOLDER))
        val page = book.getJSONArray("pages").getJSONObject(0).getString("id")
        assertTrue(File(dir, "$page.inkj").readText().contains("\"id\": \"$page\""))
        // A second start finds a library and leaves it alone.
        assertNull(SampleNotebook.install(root, "nl", ::bundle))
        root.deleteRecursively()
    }

    @Test
    fun anExistingFolderAndUnknownLanguages() {
        val root = Files.createTempDirectory("sample").toFile()
        File(root, "Notes.md").writeText("# Notes\n")
        assertNull(SampleNotebook.install(root, "en", ::bundle))
        File(root, "Notes.md").delete()
        File(root, ".inkstead").mkdirs()
        assertFalse(SampleNotebook.isNewLibrary(root))
        File(root, ".inkstead").delete()
        // A language without a sample gets the English one; Arabic pages read right to left.
        assertEquals("Welcome to Inkstead.ink", SampleNotebook.install(root, "fr", ::bundle))
        val ar = Files.createTempDirectory("sample").toFile()
        val folder = SampleNotebook.install(ar, "ar", ::bundle)!!
        assertEquals("rtl", JSONObject(File(ar, "$folder/book.json").readText()).getString("direction"))
        root.deleteRecursively()
        ar.deleteRecursively()
    }

    @Test
    fun freshIdsAreCrockford() {
        val id = SampleNotebook.freshId()
        assertEquals(16, id.length)
        assertTrue(id.all { it in "0123456789ABCDEFGHJKMNPQRSTVWXYZ" })
    }

    @Test
    fun theWelcomeNotebookAgainPassesTheBundleOfTheAppLanguage() {
        // "Add the Welcome notebook again" hands the core the bundle as it is.
        assertEquals(bundle("nl"), SampleNotebook.json("nl", ::bundle))
        assertEquals(bundle("en"), SampleNotebook.json("fr", ::bundle))
        assertTrue(JSONObject(SampleNotebook.json("ar", ::bundle)!!).getString("folder").isNotEmpty())
        assertNull(SampleNotebook.json("en") { null })
        assertNull(SampleNotebook.json("en") { "{\"format\": \"other\"}" })
        assertNull(SampleNotebook.json("en") { "not json" })
    }
}
