// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import kotlinx.coroutines.runBlocking
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkCore
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.IndexStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

/**
 * Verifies Android reading-mode link parsing, index-readiness refresh, and stub-core
 * fallback against the issue #1241 synthetic two-note Obsidian vault fixture.
 */
class ReadingLinkTest {
    @get:Rule val folder = TemporaryFolder()

    @Test
    fun parsesCoreReadingLinksForImportedObsidianNotes() {
        assertEquals(
            ReadingLink.Open("SyntheticVault/Target.md", null),
            parseInksteadLink("inkstead://open?path=SyntheticVault%2FTarget.md"),
        )
        assertEquals(
            ReadingLink.Open("Imports/My Vault/Target Note.md", null),
            parseInksteadLink("inkstead://open?path=Imports%2FMy%20Vault%2FTarget%20Note.md"),
        )
        assertEquals(
            ReadingLink.Open("SyntheticVault/Target.md", "Heading 1"),
            parseInksteadLink("inkstead://open?path=SyntheticVault%2FTarget.md&anchor=Heading%201"),
        )
        assertEquals(
            ReadingLink.Open("SyntheticVault/C++.md", null),
            parseInksteadLink("inkstead://open?path=SyntheticVault%2FC%2B%2B.md"),
        )
        assertEquals(
            ReadingLink.Open("SyntheticVault/ملاحظة.md", null),
            parseInksteadLink("inkstead://open?path=SyntheticVault%2F%D9%85%D9%84%D8%A7%D8%AD%D8%B8%D8%A9.md"),
        )
        assertEquals(
            ReadingLink.Create("Missing"),
            parseInksteadLink("inkstead://open?create=Missing"),
        )
        assertEquals(
            ReadingLink.Tag("course/bio"),
            parseInksteadLink("inkstead://tag/course/bio"),
        )
        assertEquals(null, parseInksteadLink("inkstead://open?path="))
        assertEquals(null, parseInksteadLink("https://example.com"))
    }

    @Test
    fun stubCoreRendersAndIndexesAllSupportedNoteLinks() {
        val core = StubCore()
        val lib = core.openLibrary("vault-fixture", null)
        lib.createFolder("", "SyntheticVault")
        val target = lib.createNote("SyntheticVault", "Target")
        val source = lib.createNote("SyntheticVault", "Source")
        val note = lib.openNote(source.path)
        note.setText("# Source\n\n[[Target]]\n\n[[Target|alias]]\n\n[Target](Target.md)\n")
        note.save()

        val html = core.markdownHtml(note.text(), source.path)
        val expected = "href=\"inkstead://open?path=SyntheticVault%2FTarget.md\""
        val hrefCount = Regex(Regex.escape(expected)).findAll(html).count()
        assertEquals("expected all 3 links to resolve in reading HTML, got:\n$html", 3, hrefCount)
        val parsed = Regex("href=\"([^\"]+)\"").findAll(html)
            .map { parseInksteadLink(it.groupValues[1]) }
            .toList()
        assertEquals(
            listOf(
                ReadingLink.Open(target.path, null),
                ReadingLink.Open(target.path, null),
                ReadingLink.Open(target.path, null),
            ),
            parsed,
        )

        // Markdown-only link must also appear in backlinks.
        val mdOnly = lib.createNote("SyntheticVault", "MdOnly")
        val mdNote = lib.openNote(mdOnly.path)
        mdNote.setText("# MdOnly\n\nSee [Target](Target.md).\n")
        mdNote.save()
        val backlinks = lib.backlinks(target.path)
        assertTrue(
            "expected Source.md in backlinks, got $backlinks",
            backlinks.any { it.sourcePath == source.path },
        )
        assertTrue(
            "expected MdOnly.md in backlinks, got $backlinks",
            backlinks.any { it.sourcePath == mdOnly.path },
        )
    }

    private class FillingLibrary(inner: InkLibraryHandle) : InkLibraryHandle by inner {
        @Volatile var ready = false

        override fun indexStatus(): IndexStatus = IndexStatus(0, 2, ready)

        override fun reindex(): IndexStatus {
            ready = true
            return IndexStatus(2, 2, ready = true)
        }
    }

    @Test
    fun readingBodyReloadsOnceFillingIndexFinishes() = runBlocking {
        val stub = StubCore()
        var fillingLib: FillingLibrary? = null
        val core = object : InkCore by stub {
            override fun openLibrary(path: String, deviceId: String?): InkLibraryHandle =
                FillingLibrary(stub.openLibrary(path, deviceId)).also { fillingLib = it }

            override fun markdownHtml(text: String, notePath: String): String =
                if (fillingLib?.ready == true) {
                    "<p><a class=\"internal-link\" href=\"inkstead://open?path=SyntheticVault%2FTarget.md\">Target</a></p>"
                } else {
                    "<p><a class=\"internal-link unresolved\" href=\"inkstead://open?create=Target\">Target</a></p>"
                }
        }
        val repository = InkRepository(core, folder.newFolder().path, null, { null }, { it.run() })
        val first = loadReadingBody(repository, "[[Target]]", "SyntheticVault/Source.md", dark = false)
        assertTrue(first.indexFilling)
        assertTrue(first.html.contains("create=Target"))

        val revBefore = repository.indexRevision
        repository.awaitIndex()
        assertEquals(revBefore + 1, repository.indexRevision)

        val second = loadReadingBody(repository, "[[Target]]", "SyntheticVault/Source.md", dark = false)
        assertFalse(second.indexFilling)
        assertTrue(second.html.contains("inkstead://open?path=SyntheticVault%2FTarget.md"))
    }

    @Test
    fun stubCoreIgnoresLinksInsideInlineAndFencedCode() {
        val core = StubCore()
        val lib = core.openLibrary("vault-code", null)
        lib.createFolder("", "SyntheticVault")
        val target = lib.createNote("SyntheticVault", "Target")
        val source = lib.createNote("SyntheticVault", "CodeOnly")
        val note = lib.openNote(source.path)
        note.setText(
            """
            # CodeOnly

            Inline `[[Target]]` and `[Target](Target.md)`.

            ````markdown
            ~~~
            ```
            [[Target]]
            [Target](Target.md)
            ````
            """.trimIndent() + "\n",
        )
        note.save()

        val html = core.markdownHtml(note.text(), source.path)
        assertFalse("inline/fenced code must not render links:\n$html", html.contains("<a "))
        assertTrue("inline code must stay literal:\n$html", html.contains("<code>[[Target]]</code>"))
        assertTrue("inline md link must stay literal:\n$html", html.contains("<code>[Target](Target.md)</code>"))
        assertEquals(emptyList<String>(), org.inkstead.app.library.StubMarkdown.linkTargets(note.text()))
        assertEquals(emptyList<org.inkstead.app.library.LinkRef>(), lib.backlinks(target.path))
    }

    @Test
    fun stubCoreResolvesAndIndexesFilenamesContainingAmpersand() {
        val core = StubCore()
        val lib = core.openLibrary("vault-amp", null)
        lib.createFolder("", "SyntheticVault")
        val target = lib.createNote("SyntheticVault", "A&B")
        val source = lib.createNote("SyntheticVault", "Source")
        val note = lib.openNote(source.path)
        note.setText("# Source\n\n[[A&B]]\n\n[[A&B|A & B]]\n\n[A&B](A&B.md)\n")
        note.save()

        val html = core.markdownHtml(note.text(), source.path)
        val expectedHref = "href=\"inkstead://open?path=SyntheticVault%2FA%26B.md\""
        val hrefCount = Regex(Regex.escape(expectedHref)).findAll(html).count()
        assertEquals("expected all 3 ampersand links to resolve, got:\n$html", 3, hrefCount)
        assertFalse("ampersand links must not be unresolved:\n$html", html.contains("unresolved"))
        assertTrue("ampersand label must be HTML-escaped:\n$html", html.contains(">A&amp;B</a>"))
        assertTrue("ampersand alias must be HTML-escaped:\n$html", html.contains(">A &amp; B</a>"))

        val backlinks = lib.backlinks(target.path)
        assertEquals("expected all 3 link lines in backlinks, got $backlinks", 3, backlinks.size)
        assertTrue(backlinks.all { it.sourcePath == source.path })
    }
}
