// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.inkstead.app.backup.WebDavCredentials
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

/** Choosing a Goodnotes backup on a WebDAV server: the sign-in, the folders, and the copy the import reads. */
class ServerImportTest {
    @get:Rule
    val temp = TemporaryFolder()

    private val account = WebDavCredentials("https://nas.example.org/dav", "ali", "app")
    private val root get() = File(temp.root, "copy")

    /** `Backup/Loose.goodnotes`, `Backup/Year 2/Cells.goodnotes` and `Empty/`; a file in [broken] fails once. */
    private class FakeServer(private val broken: MutableSet<String> = mutableSetOf(), private val goesAway: Boolean = false) : ServerFiles {
        val fetched = mutableListOf<String>()
        var onFetch: () -> Unit = {}

        override fun check(account: WebDavCredentials): String {
            if (account.password != "app") error("sync: The server refused the user name or app password.")
            if (account.url.startsWith("http://")) throw InsecureTransportException("https")
            return account.url + "/"
        }

        override fun folder(account: WebDavCredentials, path: String): List<ServerItem> {
            if (goesAway && fetched.isNotEmpty()) error("sync: The server could not be reached.")
            return when (path) {
                "" -> listOf(ServerItem("Backup", true), ServerItem("Empty", true))
                "Backup" -> listOf(ServerItem("Year 2", true), ServerItem("Loose.goodnotes", false))
                else -> emptyList()
            }
        }

        override fun find(account: WebDavCredentials, path: String, extensions: List<String>) =
            if (path == "Backup" && extensions == listOf("goodnotes")) {
                listOf(ServerFile("Loose.goodnotes", 3), ServerFile("Year 2/Cells.goodnotes", 4))
            } else {
                emptyList()
            }

        override fun fetch(account: WebDavCredentials, path: String, file: String, target: File) {
            fetched += file
            onFetch()
            if (broken.remove(file)) error("sync: The server could not be reached.")
            File(target, file).apply { parentFile?.mkdirs() }.writeText("ink")
        }
    }

    private val ready = mutableListOf<ServerCopy>()

    // Unconfined: every step has run when the call returns.
    private fun model(server: ServerFiles = FakeServer()) =
        ServerImport(server, root, CoroutineScope(Dispatchers.Unconfined), listOf("goodnotes"), Dispatchers.Unconfined) { ready += it }

    private fun signedIn(server: ServerFiles = FakeServer()) = model(server).apply { signIn(account) }

    @Test
    fun aChosenFolderComesOverWithItsFolders() {
        val model = signedIn()
        assertTrue(model.signedIn)
        assertEquals("nas.example.org", model.host)
        model.open("Backup")
        assertEquals(listOf("Backup"), model.folder)
        assertEquals(listOf("Year 2", "Loose.goodnotes"), model.items.map { it.name })
        model.choose()
        val copy = ready.single()
        assertEquals("Backup", copy.dir.name)
        assertEquals(2, copy.files)
        assertEquals(7L, copy.bytes)
        assertTrue(File(copy.dir, "Loose.goodnotes").isFile)
        assertTrue(File(copy.dir, "Year 2/Cells.goodnotes").isFile)
        // Closing keeps what was handed over.
        model.close()
        assertTrue(copy.dir.isDirectory)
    }

    @Test
    fun aRefusedSignInStaysOnTheForm() {
        val model = model()
        model.signIn(account.copy(password = "wrong"))
        assertFalse(model.signedIn)
        assertEquals("The server refused the user name or app password.", model.problem)
        assertFalse(model.needsHttps)
        model.signIn(account.copy(url = "http://cloud.example.org"))
        assertTrue(model.needsHttps)
        assertEquals(null, model.work)
    }

    @Test
    fun aFolderWithoutNotebooksSaysSo() {
        val model = signedIn()
        model.open("Empty")
        model.choose()
        assertTrue(model.foundNothing)
        assertTrue(ready.isEmpty())
        model.up()
        assertFalse(model.foundNothing)
        assertEquals(emptyList<String>(), model.folder)
    }

    @Test
    fun aBrokenDownloadGoesOnWhereItStopped() {
        val server = FakeServer(mutableSetOf("Year 2/Cells.goodnotes"))
        val model = signedIn(server)
        model.open("Backup")
        model.choose()
        assertEquals("The server could not be reached.", model.problem)
        assertTrue(ready.isEmpty())
        model.choose()
        assertEquals(1, ready.size)
        assertEquals(listOf("Loose.goodnotes", "Year 2/Cells.goodnotes", "Year 2/Cells.goodnotes"), server.fetched)
    }

    @Test
    fun oneFileTheServerWillNotGiveDoesNotStopTheRest() {
        val server = FakeServer(mutableSetOf("Loose.goodnotes"))
        val model = signedIn(server)
        model.open("Backup")
        model.choose()
        assertEquals(listOf("Loose.goodnotes", "Year 2/Cells.goodnotes"), server.fetched)
        assertEquals(ImportProgress(1, 2), model.missing)
        assertTrue(ready.isEmpty())
        model.usePartial()
        val copy = ready.single()
        assertEquals(1, copy.files)
        assertEquals(4L, copy.bytes)
        model.close()
        assertTrue(File(copy.dir, "Year 2/Cells.goodnotes").isFile)
    }

    @Test
    fun aServerThatHasGoneEndsTheCopy() {
        val server = FakeServer(mutableSetOf("Loose.goodnotes"), goesAway = true)
        val model = signedIn(server)
        model.open("Backup")
        model.choose()
        assertEquals(listOf("Loose.goodnotes"), server.fetched)
        assertEquals(ImportProgress(2, 2), model.missing)
        assertEquals(null, model.partial)
        model.close()
        assertFalse(root.exists())
    }

    @Test
    fun theTopFolderHasTheNameOfTheServer() {
        assertEquals("nas.local", model().apply { signIn(account.copy(url = "https://ali@nas.local:5006/dav")) }.host)
        assertEquals("fd00::1", model().apply { signIn(account.copy(url = "https://[fd00::1]/dav")) }.host)
    }

    @Test
    fun closingDuringADownloadLeavesNothing() {
        val server = FakeServer()
        val model = signedIn(server)
        model.open("Backup")
        server.onFetch = model::close
        model.choose()
        assertTrue(ready.isEmpty())
        assertEquals(listOf("Loose.goodnotes"), server.fetched)
        assertFalse(root.exists())
    }
}
