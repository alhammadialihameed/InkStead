// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.library.CloudAuthRequest
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.IndexStatus
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibrarySync
import org.inkstead.app.library.LibraryTransports
import org.inkstead.app.library.LinkRef
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.NoteHandle
import org.inkstead.app.library.NoteProperty
import org.inkstead.app.library.SavedSearch
import org.inkstead.app.library.SearchHit
import org.inkstead.app.library.SortOrder
import org.inkstead.app.library.TagCount
import org.inkstead.app.library.TagOperationReport
import org.inkstead.app.library.TrashEntry

/**
 * The core API as the app sees it. [org.inkstead.app.core.CoreBridge] picks the native
 * implementation (the Rust core through UniFFI) when it is packaged, and [StubCore] otherwise.
 *
 * Calls can throw when a file cannot be read or written. Handles are safe to use from any
 * thread, but the editor makes all edits from the main thread and only saves elsewhere.
 */
interface InkCore {
    /** True for the Rust core, false for the in-memory stub. */
    val isNative: Boolean

    val version: String

    /** Opens (and if needed creates) the library folder at [path], as the device [deviceId]. */
    fun openLibrary(path: String, deviceId: String?): InkLibraryHandle

    /**
     * Opens the library like [openLibrary] and keeps the sync keys in [appDataDir], a folder in
     * app-private storage that is not backed up (never inside the library).
     */
    fun openLibraryWith(path: String, appDataDir: String, deviceId: String?): InkLibraryHandle =
        openLibrary(path, deviceId)

    /**
     * Starts joining the library another device offers (SYN-06): [offer] is the scanned QR
     * payload or the typed code; [serverUrl] is needed for a typed code. [targetDir] is an empty
     * folder for the library and [appDataDir] holds the keys, as in [openLibraryWith]. Sends this
     * device's keys and returns the code both screens show; [PendingJoin.finish] then waits for
     * the other device. Blocks on the network: never on the main thread.
     */
    fun startJoin(offer: String, serverUrl: String?, targetDir: String, appDataDir: String, deviceName: String, platform: String): PendingJoin

    /** Whether [word] is one of the six pairing words (SYN-06 step 10), to check a field while it is typed. */
    fun isPairingWord(word: String): Boolean = org.inkstead.app.library.SyncText.looksLikePairingWord(word)

    /** Deterministic cryptographic fingerprint of a device's public key (SYN-07): 6 groups of 4 uppercase hex chars. */
    fun deviceFingerprint(deviceId: String): String =
        org.inkstead.app.library.DeviceFingerprintFormat.stubFingerprint(deviceId)

    /** Restores the library from the server with the recovery code (SYN-08). Blocks like [startJoin]. */
    fun recoverLibrary(recoveryCode: String, serverUrl: String, targetDir: String, appDataDir: String, deviceName: String, platform: String): InkLibraryHandle

    fun newDeviceId(): String

    /**
     * Starts signing in to [provider] on a device that wants to join a library through the
     * user's own cloud (SYN-29). Open the URL in the browser, then call [startJoinFromCloud].
     */
    fun cloudAuthStartForJoin(provider: CloudProvider, clientId: String, redirectUri: String): CloudAuthRequest =
        throw UnsupportedOperationException("Own cloud sync is not available in this build.")

    /**
     * Starts joining the library whose devices sync through [provider], with the URL the browser
     * came back with. Leaves a join request in the cloud folder; the existing device shows it with
     * the same code, and [PendingJoin.finish] waits for its answer. Blocks like [startJoin].
     */
    fun startJoinFromCloud(
        provider: CloudProvider,
        clientId: String,
        redirectUrl: String,
        targetDir: String,
        appDataDir: String,
        deviceName: String,
        platform: String,
    ): PendingJoin = throw UnsupportedOperationException("Own cloud sync is not available in this build.")

    /**
     * Starts joining the library whose devices sync through this WebDAV folder (SYN-19); then
     * the same steps as [startJoinFromCloud]. Blocks on the network.
     */
    fun startJoinFromWebDav(
        url: String,
        user: String,
        password: String,
        targetDir: String,
        appDataDir: String,
        deviceName: String,
        platform: String,
    ): PendingJoin = throw UnsupportedOperationException("Sync over WebDAV is not available in this build.")

    /** The outline polygon for a stroke in progress, `x0, y0, x1, y1, ...` in pt. */
    fun strokeOutline(style: StrokeStyle, points: List<InkPoint>): FloatArray

    /** Template names the core knows: at least "blank", "lined", "dotted" and "grid". */
    fun builtinTemplates(): List<String>

    /** Style ranges for the source and live preview views of the Markdown editor. */
    fun markdownSpans(text: String): List<MdSpan>

    /**
     * The image embedded at [offset] (UTF-16) of a note's text, for dragging the image out of the
     * note (M9). The core's rule with the bindings; this stand-in without them.
     */
    fun imageEmbedAt(text: String, offset: Int): ImageEmbed? = NoteImages.embedAt(text, offset)

    /**
     * The reading view body (no `<html>` wrapper). Wikilinks become `inkstead://open?path=...`
     * (or `?create=Name`, class "unresolved"), tags `inkstead://tag/a/b`, images `file://` URLs.
     */
    fun markdownHtml(text: String, notePath: String): String

    /** The YAML front matter as key and value pairs. */
    fun noteProperties(text: String): List<NoteProperty>

    /**
     * The name to use for a font a note names (UI-27): `mono` → `monospace`, `caveat` →
     * `handwriting`, every other name as it is. Read through [FontNames.of].
     */
    fun fontName(name: String): String = FontNames.stub(name)

    /**
     * Gives the core the device's keystore for the sync keys and cloud accounts (ADR 0002), or with
     * null goes back to files. Once, before any library opens; nothing with the stub.
     */
    fun setSecretStore(store: org.inkstead.app.sync.DeviceSecretStore?) = Unit
}

/** A join waiting for the user of the other device (SYN-06). */
interface PendingJoin {
    /** The 6 digits the other device shows too. */
    val confirmCode: String

    /**
     * Waits until the other device added this one (up to five minutes), then opens the library;
     * the content keeps arriving in the background. Throws when the other device turned this one
     * away. Blocks on the network and on the other user: never on the main thread.
     */
    fun finish(): InkLibraryHandle

    /** Gives up; the other device sees the new one leave. */
    fun cancel()
}

/**
 * An open library. Items are addressed by path (see [LibraryItem]); the core maps them to the
 * stable ids sync uses. Search, reindex and listing can take a while on a large library, so the
 * app calls them off the main thread. The sync calls never wait for the network.
 */
interface InkLibraryHandle : org.inkstead.app.library.LibraryOverview, LibrarySync, LibraryTransports {
    /** Handwritten notebooks, newest first. */
    fun listNotebooks(): List<NotebookInfo>

    /** The fonts the library keeps from the catalog (UI-27); none with the stub. */
    fun keptFonts(): List<KeptFont> = emptyList()

    /**
     * "More fonts" (UI-27): the catalog's families matching [query] in [group] (all when empty).
     * Empty until a font list is kept, and with the stub.
     */
    fun fontCatalog(query: String, group: String): List<CatalogFont> = emptyList()

    /** Fetches the signed font list from Inkstead's mirror (blocking, off the main thread); returns its version. */
    fun refreshFontManifest(): Long = throw UnsupportedOperationException("More fonts is not in this build.")

    /** Downloads a family once into the library (blocking, off the main thread). */
    fun downloadFont(id: String): KeptFont = throw UnsupportedOperationException("More fonts is not in this build.")

    /** Removes one kept family ("Remove"); the core refuses one a note uses. */
    fun removeFont(id: String) = Unit

    /** "Download over mobile data", synced per library; off by default. */
    fun fontsOverMobileData(): Boolean = false

    fun setFontsOverMobileData(on: Boolean) = Unit

    /** A notebook in the library root. */
    fun createNotebook(title: String): NotebookInfo

    /**
     * Debug builds and performance runs: the core's performance notebook of [pages] pages of
     * handwriting, made once (docs/perf/measuring.md). False without the core.
     */
    fun seedPerfNotebook(pages: Int): Boolean = false

    fun openNotebook(id: String): InkNotebookHandle

    /** Moves pages to the end of another notebook (PAG-08, Move to); returns the copies' ids. */
    fun movePages(from: String, pageIds: List<String>, to: String): List<String> =
        throw UnsupportedOperationException("Move to needs the core")

    /** Undoes [movePages]: the pages come back in their places and the copies go. */
    fun undoMovePages(from: String, pageIds: List<String>, to: String, copies: List<String>): Unit =
        throw UnsupportedOperationException("Move to needs the core")

    /** The pen box. The core stores it in the library and fills in defaults on first run. */
    fun penPresets(): List<PenPreset>

    fun setPenPresets(presets: List<PenPreset>)

    // Folders and items (ORG-01, 03, 04)

    /** The children of a folder, without `.inkstead`, dotfiles and ignored items. */
    fun listFolder(path: String, sort: SortOrder): List<LibraryItem>

    fun item(path: String): LibraryItem

    /** A notebook's current library item by id. Throws if it is missing or its vault is closed. */
    fun notebookItem(id: String): LibraryItem

    /** Makes "New folder (2)" when the name is taken. */
    fun createFolder(parent: String, name: String): LibraryItem

    fun createNote(parent: String, title: String): LibraryItem

    fun createNotebookIn(parent: String, title: String): LibraryItem

    /** Renames and updates `[[links]]` and relative links that point at the item. */
    fun renameItem(path: String, newName: String): LibraryItem

    /**
     * Renames a note that still has its new-note name ([untitled], or `untitled (2)` and so on)
     * after its first heading. Null when the name stays, or when the core cannot do it.
     */
    fun titleFromHeading(path: String, untitled: String): LibraryItem? = null

    /** Refuses to move a folder into itself. */
    fun moveItem(path: String, newParent: String): LibraryItem

    /** Copies a file from outside the library into [parent], with a unique name. */
    fun importFile(sourcePath: String, parent: String): LibraryItem

    /**
     * "Add the Welcome notebook again" (flow 8): the bundled `inkstead-sample` JSON becomes a
     * notebook in [parent], with fresh ids and a free name ("Welcome to Inkstead (2)"). Only the
     * core can; elsewhere it fails.
     */
    fun addSampleNotebook(parent: String, sampleJson: String): LibraryItem =
        throw UnsupportedOperationException("The Welcome notebook needs the core")

    // Trash (ORG-05)

    fun trashItem(path: String): TrashEntry

    fun listTrash(): List<TrashEntry>

    /** Back to the original folder, or the root when that folder is gone. */
    fun restoreTrash(id: String): LibraryItem

    fun deleteTrash(id: String)

    fun emptyTrash()

    /** Deletes what has been in the trash longer than [retentionDays]; returns how many. */
    fun purgeTrash(retentionDays: Int): Int

    // Markdown notes (MD-01, 05..10)

    fun openNote(path: String): NoteHandle

    // Index and search (ORG-08..13). The index lives in app-private storage.

    fun attachIndex(cacheDir: String): IndexStatus

    /** Incremental; call on open and when the app comes back. */
    fun reindex(): IndexStatus

    /** Progress of the running (or last) reindex, read while [reindex] runs; null when the core can't tell. */
    fun indexStatus(): IndexStatus? = null

    fun search(query: String, limit: Int): List<SearchHit>

    /** Fuzzy match on names; an empty query gives the recently opened items. */
    fun quickSwitch(query: String, limit: Int): List<LibraryItem>

    fun markOpened(path: String)

    fun recent(limit: Int): List<LibraryItem>

    /** Clears this device's open history for this library. */
    fun clearRecent(cacheDir: String? = null)

    fun backlinks(path: String): List<LinkRef>

    fun unlinkedMentions(path: String): List<LinkRef>

    /** The path a wikilink target resolves to from [fromPath], or null when it is missing. */
    fun resolveLink(target: String, fromPath: String): String?

    fun tags(): List<TagCount>

    /** Items with the tag or a tag nested below it. */
    fun itemsWithTag(tag: String): List<LibraryItem>

    /** Renames a tag and its descendants in accessible Markdown notes. */
    fun renameTag(oldTag: String, newTag: String): TagOperationReport =
        throw UnsupportedOperationException("Renaming tags is not available in this build.")

    /** Merges a tag and its descendants into [targetTag], deduplicating resulting tags. */
    fun mergeTags(sourceTag: String, targetTag: String): TagOperationReport =
        throw UnsupportedOperationException("Merging tags is not available in this build.")

    /** Removes the exact tag from the note at [path] and returns whether the note changed. */
    fun removeTagFromNote(path: String, tag: String): Boolean =
        throw UnsupportedOperationException("Removing tags is not available in this build.")

    /** Lists the searches saved in this library (smart folders). */
    fun savedSearches(): List<SavedSearch> = emptyList()

    /** Creates a saved search (empty id) or updates an existing one by id. */
    fun saveSearch(search: SavedSearch): SavedSearch =
        throw UnsupportedOperationException("Saved searches are not available in this build.")

    /** Deletes a saved search by id. */
    fun deleteSavedSearch(id: String): Unit =
        throw UnsupportedOperationException("Saved searches are not available in this build.")
}

interface InkNotebookHandle {
    fun exportWhiteboard(page: String, area: InkRect?, background: Boolean, format: String): ByteArray =
        throw UnsupportedOperationException()

    val id: String
    val title: String

    fun pages(): List<PageSummary>

    fun addPage(at: Int, template: String): PageSummary

    fun movePage(from: Int, to: Int)

    fun duplicatePage(pageId: String): PageSummary

    fun deletePage(pageId: String)

    /** The pages in Deleted pages, the most recently deleted first (PAG-08). */
    fun deletedPages(): List<DeletedPage> = emptyList()

    /** Puts a deleted page back in its old place (PAG-08). */
    fun restorePage(pageId: String): PageSummary = throw UnsupportedOperationException("No deleted pages here")

    fun setTemplate(pageId: String, template: String)

    fun setBookmark(pageId: String, bookmarked: Boolean)

    /**
     * Turns pages [quarters] quarter turns, clockwise when positive (PAG-28); returns them. Turning
     * back the other way undoes it. Whiteboards don't turn.
     */
    fun rotatePages(pageIds: List<String>, quarters: Int): List<PageSummary> = emptyList()

    fun openPage(pageId: String): InkPageHandle

    /** The saved SVG preview of a page, for thumbnails. Empty when there is none yet. */
    fun pageSvg(pageId: String): String

    /**
     * The pages whose recognized handwriting is missing or out of date (AUD-12), for the
     * background queue of search; empty when the core cannot say. Off the main thread.
     */
    fun pagesToRecognize(): List<String> = emptyList()
}

/** One open page. Each edit is one undo step; the history lives as long as this handle. */
interface InkPageHandle {
    fun summary(): PageSummary

    fun strokes(): List<StrokeView>

    fun addStroke(style: StrokeStyle, points: List<InkPoint>): StrokeView

    /** Whole-stroke eraser: removes every stroke within [radius] of [path]. */
    fun eraseStrokesAt(path: List<InkPoint>, radius: Float): PageChange

    /** Precise eraser: cuts away what lies within [radius] of [path], splitting strokes. */
    fun erasePartial(path: List<InkPoint>, radius: Float): PageChange

    /** Ids of the strokes (mostly) inside [polygon], given as `x0, y0, x1, y1, ...`. */
    fun selectLasso(polygon: FloatArray): List<String>

    fun transform(ids: List<String>, m: Affine): PageChange

    fun delete(ids: List<String>): PageChange

    fun undo(): PageChange

    fun redo(): PageChange

    fun canUndo(): Boolean

    fun canRedo(): Boolean

    /** Strokes other devices added or removed since the last call. Empty when there are none. */
    fun takeRemoteChange(): PageChange

    /** Writes the `.inkj` and the SVG preview. */
    fun save()

    /** The handwriting the core recognized on this page (AUD-12), while it is current; null otherwise. */
    fun recognizedText(): String? = null

    /**
     * The words of the page's last recognition with their strokes (AUD-12), current or not, for
     * "Correct" under "Read as" (flow 9). Empty when the page was never read or the core cannot.
     */
    fun recognizedWords(): List<RecognizedWordInfo> = emptyList()

    /**
     * Stores [text] for the word written with [strokes], so search, Tasks and every device read it
     * and a new recognition keeps it while that ink is unchanged; an empty [text] takes the
     * correction off. False when the page was never read or no word has those strokes.
     */
    fun correctRecognizedWord(strokes: List<String>, text: String): Boolean = false

    /** Reads the strokes [ids] on their own; nothing is stored. Null without a recognizer. Slow. */
    fun readStrokes(ids: List<String>): String? = null

    /**
     * True when [recognizePage] has a text recognizer to use (HandwritingReaders). There is none
     * until the core engine comes (AUD-12).
     */
    val canRecognize: Boolean get() = false

    /**
     * Recognizes the whole page and stores the result, as background recognition does: the text,
     * or null when there is no handwriting to read. Throws when the recognizer fails. Off the main
     * thread; it may download the language model first.
     */
    fun recognizePage(): String? = null
}

/** A word the core recognized on a page (AUD-12): [rect] in page points, the strokes it was written with. */
data class RecognizedWordInfo(val text: String, val rect: InkRect, val line: Int, val strokes: List<String>)
