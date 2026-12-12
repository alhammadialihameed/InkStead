// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.core.CoreBridge
import org.inkstead.app.exchange.ImportReport
import org.inkstead.app.exchange.ImportSource
import org.inkstead.app.ink.InkLibraryHandle

/*
 * Finishing ORG-19 on Android: the import sheet's options (flow 1, "3. Options"), PDF exports with
 * their ink recovered, whole backups, and OneNote through a Microsoft account. The core does the
 * work; NativeImportOptions in src/nativeimportoptions adapts it and is loaded by name. No Android
 * here, so it is tested on the JVM.
 */

/**
 * The choices of the import sheet. The first three go to the core; [recognizeNow] is the app's:
 * the new notebooks go to the front of the handwriting queue.
 */
data class ImportChoices(
    val keepFolders: Boolean = true,
    val keepInk: Boolean = true,
    val recordings: Boolean = true,
    val recognizeNow: Boolean = false,
)

/** The options in the order of the sheet. */
enum class ImportOption {
    Folders, Ink, Recordings, Recognize;

    fun isOn(c: ImportChoices): Boolean = when (this) {
        Folders -> c.keepFolders
        Ink -> c.keepInk
        Recordings -> c.recordings
        Recognize -> c.recognizeNow
    }

    fun toggled(c: ImportChoices): ImportChoices = when (this) {
        Folders -> c.copy(keepFolders = !c.keepFolders)
        Ink -> c.copy(keepInk = !c.keepInk)
        Recordings -> c.copy(recordings = !c.recordings)
        Recognize -> c.copy(recognizeNow = !c.recognizeNow)
    }
}

/** The options that do something for this app. */
val ImportApp.options: List<ImportOption>
    get() = when (this) {
        ImportApp.Goodnotes, ImportApp.Noteful, ImportApp.StarNote ->
            listOf(ImportOption.Folders, ImportOption.Ink, ImportOption.Recognize)
        ImportApp.Notability, ImportApp.OneNote ->
            listOf(ImportOption.Folders, ImportOption.Ink, ImportOption.Recordings, ImportOption.Recognize)
        else -> emptyList()
    }

/** OneNote can be read straight from a Microsoft account. */
val ImportApp.signsIn: Boolean get() = this == ImportApp.OneNote

/** The apps whose whole backup folder or archive the core reads. */
val ImportApp.takesBackup: Boolean
    get() = this == ImportApp.Goodnotes || this == ImportApp.Notability || this == ImportApp.Noteful || this == ImportApp.StarNote

/** Backup archives: a `.zip`, or Noteful's `.nbk`. */
object BackupFiles {
    fun isBackup(name: String): Boolean = name.substringAfterLast('.', "").lowercase() in setOf("zip", "nbk")

    fun isPdf(name: String): Boolean = name.substringAfterLast('.', "").lowercase() == "pdf"
}

/** The core's imports with the options. Calls block: never on the main thread. */
interface ImportOptionsSupport {
    fun pdfHasRecoverableInk(sourcePath: String): Boolean
    fun importPdfNotebook(library: InkLibraryHandle, sourcePath: String, parent: String): NotebookImportReport

    fun importNotebook(library: InkLibraryHandle, sourcePath: String, parent: String, choices: ImportChoices): NotebookImportReport

    /** A Noteful or StarNote PDF export: its handwriting comes back as ink. */
    fun importPdfExport(library: InkLibraryHandle, sourcePath: String, parent: String, choices: ImportChoices): NotebookImportReport

    fun importAppExport(library: InkLibraryHandle, path: String, parent: String, choices: ImportChoices): ImportReport

    /** A whole backup, a folder or an archive, as one new folder. */
    fun importBackup(library: InkLibraryHandle, path: String, parent: String, choices: ImportChoices): ImportReport

    /** OneNote through a Microsoft account. */
    val oneNote: OneNoteService
}

data class OneNoteSection(val id: String, val name: String, val groups: List<String>)

data class OneNoteNotebook(val id: String, val name: String, val sections: List<OneNoteSection>)

data class OneNoteProgress(
    val sectionsDone: Int = 0,
    val sections: Int = 0,
    val pagesDone: Int = 0,
    val pages: Int = 0,
    val title: String = "",
)

data class OneNoteSignIn(val url: String, val state: String)

interface OneNoteService {
    fun signInStart(clientId: String, redirectUri: String): OneNoteSignIn

    /** Waits for the network. */
    fun signInFinish(redirectUrl: String): OneNoteSession
}

/** A signed-in Microsoft account, for one import. Its calls wait for the network. */
interface OneNoteSession {
    fun notebooks(): List<OneNoteNotebook>

    fun import(library: InkLibraryHandle, ids: List<String>, parent: String, choices: ImportChoices): ImportReport

    fun progress(): OneNoteProgress

    fun cancel()

    fun signOut()
}

/**
 * The Microsoft Entra app of this build (app/build.gradle.kts, `inkstead.onenoteClientId`, else
 * the OneDrive id), and where the sign-in comes back: OAuthRedirectActivity takes the scheme and
 * hands this path to the import sheet.
 */
object OneNoteConfig {
    const val REDIRECT_URI = "org.inkstead.app://onenote"

    fun clientId(own: String, oneDrive: String): String = own.trim().ifEmpty { oneDrive.trim() }

    fun isConfigured(clientId: String): Boolean = TransportText.isConfigured(clientId)

    /** True for the redirect of a OneNote sign-in: `org.inkstead.app://onenote?code=...` (one slash too). */
    fun isRedirect(url: String?): Boolean {
        val s = url?.trim() ?: return false
        if (!s.substringBefore(':', "").equals("org.inkstead.app", ignoreCase = true)) return false
        val path = s.substringAfter(':').trimStart('/').substringBefore('?').substringBefore('#').trimEnd('/')
        return path == "onenote"
    }
}

/**
 * Picks the adapter in src/nativeimportoptions when it was compiled (the bindings carry
 * `importPdfExport`); null otherwise, and the sheet imports as before.
 */
object ImportOptionsBridge {
    internal const val NATIVE_CLASS = "org.inkstead.app.core.NativeImportOptions"

    /** Debug and test builds can swap in [StubOneNoteService]. */
    @Volatile
    var oneNoteOverride: OneNoteService? = null

    val support: ImportOptionsSupport? by lazy { load(NATIVE_CLASS) }

    val oneNote: OneNoteService? get() = oneNoteOverride ?: support?.oneNote

    internal fun load(className: String, coreIsNative: Boolean = CoreBridge.core.isNative): ImportOptionsSupport? {
        if (!coreIsNative) return null
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as ImportOptionsSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
    }
}

/** A made-up account with two notebooks, for tests and the emulator: one note per section. */
class StubOneNoteService(
    private val notes: (InkLibraryHandle, String, String) -> Unit = { lib, folder, title -> lib.createNote(folder, title) },
) : OneNoteService {
    var lastSession: StubOneNoteSession? = null
        private set

    override fun signInStart(clientId: String, redirectUri: String) = OneNoteSignIn("https://login.example/onenote?state=stub", "stub")

    override fun signInFinish(redirectUrl: String): OneNoteSession = StubOneNoteSession(notes).also { lastSession = it }
}

class StubOneNoteSession(private val makeNote: (InkLibraryHandle, String, String) -> Unit) : OneNoteSession {
    @Volatile
    private var state = OneNoteProgress()

    @Volatile
    private var stopped = false

    @Volatile
    var signedOut = false
        private set

    override fun notebooks(): List<OneNoteNotebook> {
        check(!signedOut) { "signed out" }
        return BOOKS
    }

    override fun import(library: InkLibraryHandle, ids: List<String>, parent: String, choices: ImportChoices): ImportReport {
        val books = BOOKS.filter { it.id in ids }
        val sections = books.flatMap { it.sections }
        state = OneNoteProgress(sections = sections.size, pages = sections.size)
        val name = books.singleOrNull()?.name ?: "OneNote"
        val top = library.createFolder(parent, name).path
        sections.forEachIndexed { i, s ->
            if (stopped) throw IllegalStateException("the import was stopped")
            val folder = if (choices.keepFolders) library.createFolder(top, s.name).path else top
            makeNote(library, folder, s.name)
            state = state.copy(sectionsDone = i + 1, pagesDone = i + 1, title = s.name)
        }
        return ImportReport(
            ImportSource.OneNote, top, notes = sections.size, notebooks = 0, files = 0,
            folders = if (choices.keepFolders) sections.size else 0, relinked = 0, issues = emptyList(),
            issueCount = 0, unresolvedLinks = 0, plugins = emptyList(),
        )
    }

    override fun progress(): OneNoteProgress = state

    override fun cancel() {
        stopped = true
    }

    override fun signOut() {
        signedOut = true
    }

    companion object {
        val BOOKS = listOf(
            OneNoteNotebook(
                "nb-school", "School",
                listOf(OneNoteSection("s-bio", "Biology", emptyList()), OneNoteSection("s-chem", "Chemistry", listOf("Year 2"))),
            ),
            OneNoteNotebook("nb-home", "Home", listOf(OneNoteSection("s-recipes", "Recipes", emptyList()))),
        )
    }
}
