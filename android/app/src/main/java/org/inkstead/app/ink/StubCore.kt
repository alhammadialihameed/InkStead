// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.library.CloudAuthRequest
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.IndexStatus
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.LibrarySync
import org.inkstead.app.library.LibraryTransports
import org.inkstead.app.library.LinkRef
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.NoteHandle
import org.inkstead.app.library.NoteProperty
import org.inkstead.app.library.RemoteTextEdit
import org.inkstead.app.library.SavedSearch
import org.inkstead.app.library.SearchHit
import org.inkstead.app.library.SortOrder
import org.inkstead.app.library.StubMarkdown
import org.inkstead.app.library.StubSearch
import org.inkstead.app.library.StubTree
import org.inkstead.app.library.TagCount
import org.inkstead.app.library.TagOperationReport
import org.inkstead.app.library.TrashEntry
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.hypot

/**
 * An in-memory stand-in for the Rust core, used when the native library is not packaged (and in
 * tests). It follows the same contract, with simpler geometry, and keeps nothing on disk: the
 * library starts empty on every launch.
 */
class StubCore(
    /** How long the made-up other device takes to add this one when joining. */
    private val joinDelayMs: Long = JOIN_DELAY_MS,
) : InkCore {
    override val isNative: Boolean = false
    override val version: String = STUB_VERSION

    private val libraries = HashMap<String, StubLibrary>()

    @Synchronized
    override fun openLibrary(path: String, deviceId: String?): InkLibraryHandle =
        libraries.getOrPut(path) { StubLibrary() }

    override fun newDeviceId(): String = "d-stub-${ids.incrementAndGet()}"

    /**
     * There is no other device to pair with, so the stub shows a made-up code and, [joinDelayMs]
     * later, hands back a new empty library that syncs, as if the other device had added this one
     * and had nothing in it yet. An empty offer or device name is refused.
     */
    override fun startJoin(offer: String, serverUrl: String?, targetDir: String, appDataDir: String, deviceName: String, platform: String): PendingJoin {
        require(offer.isNotBlank()) { "This code is no longer valid. Show a new code on your other device." }
        require(deviceName.isNotBlank()) { "Give this device a name." }
        val typed = org.inkstead.app.library.SyncText.splitWords(offer)
        val shown = StubSync.lastOfferWords
        require(org.inkstead.app.library.SyncText.isQrPayload(offer) || typed.size != 6 || shown.isEmpty() || typed == shown) {
            StubSync.WRONG_WORDS
        }
        val server = serverUrl ?: org.inkstead.app.library.SyncText.serverOf(offer) ?: "https://stub.invalid"
        return StubPendingJoin(StubSync.randomDigits(6), joinDelayMs) { newSyncingLibrary(targetDir, server, deviceName.trim(), platform) }
    }

    override fun recoverLibrary(recoveryCode: String, serverUrl: String, targetDir: String, appDataDir: String, deviceName: String, platform: String): InkLibraryHandle {
        require(recoveryCode.isNotBlank()) { "This recovery code is not valid." }
        return newSyncingLibrary(targetDir, serverUrl, deviceName, platform)
    }

    override fun cloudAuthStartForJoin(provider: CloudProvider, clientId: String, redirectUri: String): CloudAuthRequest =
        StubSync.authRequest(provider, clientId, redirectUri)

    /** Like [startJoin]: a made-up code, then a new empty library that syncs through [provider]. */
    override fun startJoinFromCloud(
        provider: CloudProvider,
        clientId: String,
        redirectUrl: String,
        targetDir: String,
        appDataDir: String,
        deviceName: String,
        platform: String,
    ): PendingJoin {
        require(org.inkstead.app.library.TransportText.isOAuthRedirect(redirectUrl)) { "This is not a sign-in redirect." }
        check(!org.inkstead.app.library.TransportText.isOAuthError(redirectUrl)) { "Sign-in was cancelled." }
        require(deviceName.isNotBlank()) { "Give this device a name." }
        return StubPendingJoin(StubSync.randomDigits(6), joinDelayMs) {
            val sync = StubSync()
            sync.enableCloud(provider, deviceName.trim(), platform)
            val library = StubLibrary(sync)
            synchronized(this) { libraries[targetDir] = library }
            library
        }
    }

    /** Like [startJoinFromCloud], through a pretend WebDAV server that refuses "wrong". */
    override fun startJoinFromWebDav(
        url: String,
        user: String,
        password: String,
        targetDir: String,
        appDataDir: String,
        deviceName: String,
        platform: String,
    ): PendingJoin {
        require(deviceName.isNotBlank()) { "Give this device a name." }
        if (password.isEmpty() || password == "wrong") throw IllegalStateException("sync: The server refused the user name or app password.")
        return StubPendingJoin(StubSync.randomDigits(6), joinDelayMs) {
            val sync = StubSync()
            sync.enableWebDavSync(url, user, password, deviceName.trim(), platform)
            val library = StubLibrary(sync)
            synchronized(this) { libraries[targetDir] = library }
            library
        }
    }

    @Synchronized
    private fun newSyncingLibrary(path: String, server: String, deviceName: String, platform: String): InkLibraryHandle {
        val library = StubLibrary()
        library.enableSync(server, deviceName, platform)
        libraries[path] = library
        return library
    }

    override fun strokeOutline(style: StrokeStyle, points: List<InkPoint>): FloatArray =
        Geometry.simpleOutline(style, points)

    override fun builtinTemplates(): List<String> = listOf("blank", "lined", "dotted", "grid")

    override fun markdownSpans(text: String): List<MdSpan> = StubMarkdown.spans(text)

    override fun markdownHtml(text: String, notePath: String): String {
        val library = synchronized(this) { libraries.values.firstOrNull() }
        return StubMarkdown.html(text) { target -> library?.resolveLink(target, notePath) }
    }

    override fun noteProperties(text: String): List<NoteProperty> = StubMarkdown.properties(text)

    companion object {
        const val STUB_VERSION = "0.0.0"
        const val JOIN_DELAY_MS = 3000L
        internal val ids = AtomicLong()
        internal fun newId(prefix: String) = "$prefix-${ids.incrementAndGet()}"
    }
}

/** A join in the stub: [finish] waits [delayMs], or less when [cancel] comes first. */
private class StubPendingJoin(
    override val confirmCode: String,
    private val delayMs: Long,
    private val open: () -> InkLibraryHandle,
) : PendingJoin {
    private val started = AtomicBoolean(false)
    private val cancelled = CountDownLatch(1)

    override fun finish(): InkLibraryHandle {
        check(cancelled.count > 0 && started.compareAndSet(false, true)) { "This join was finished or cancelled." }
        check(!cancelled.await(delayMs, TimeUnit.MILLISECONDS)) { "This join was cancelled." }
        return open()
    }

    override fun cancel() = cancelled.countDown()
}

internal class StubLibrary(private val sync: StubSync = StubSync()) : InkLibraryHandle, LibrarySync by sync, LibraryTransports by sync {
    internal val notebooks = LinkedHashMap<String, StubNotebook>()
    private var presets: List<PenPreset> = PenDefaults.presets
    internal val tree = StubTree()
    private val search = StubSearch(tree) { id -> notebooks[id]?.title }
    private val savedSearchMap = LinkedHashMap<String, SavedSearch>()

    private fun itemOf(n: StubTree.Node): LibraryItem = tree.toItem(n) { id -> notebooks[id]?.title }

    @Synchronized
    override fun listNotebooks(): List<NotebookInfo> =
        notebooks.values.map { it.info() }.sortedByDescending { it.modifiedMs }

    @Synchronized
    override fun createNotebook(title: String): NotebookInfo {
        val item = createNotebookIn("", title)
        return notebooks.getValue(item.notebookId!!).info()
    }

    @Synchronized
    override fun openNotebook(id: String): InkNotebookHandle =
        notebooks[id] ?: throw NoSuchElementException("No notebook $id")

    override fun movePages(from: String, pageIds: List<String>, to: String): List<String> {
        require(from != to) { "The pages are in this notebook already" }
        val source = openNotebook(from) as StubNotebook
        val target = openNotebook(to) as StubNotebook
        return pageIds.map { id ->
            val page = source.find(id)
            val copy = StubPage(StubCore.newId("p"), page.template)
            copy.bookmarked = page.bookmarked
            copy.width = page.width
            copy.height = page.height
            copy.copyStrokesFrom(page)
            synchronized(target) { target.pages += copy }
            source.deletePage(id)
            copy.id
        }
    }

    override fun undoMovePages(from: String, pageIds: List<String>, to: String, copies: List<String>) {
        val source = openNotebook(from) as StubNotebook
        val target = openNotebook(to) as StubNotebook
        pageIds.forEach { source.restorePage(it) }
        synchronized(target) { target.pages.removeAll { it.id in copies } }
    }

    @Synchronized
    override fun penPresets(): List<PenPreset> = presets

    @Synchronized
    override fun setPenPresets(presets: List<PenPreset>) {
        this.presets = presets.take(PenDefaults.MAX_PRESETS)
    }

    /** M8: for StubEncryption. */
    @Synchronized
    internal fun setEncrypted(path: String, encrypted: Boolean): LibraryItem = itemOf(tree.setEncrypted(path, encrypted))

    @Synchronized
    internal fun encryptedPaths(kind: ItemKind): List<String> = tree.encryptedPaths(kind)

    /** M9: for StubLooks. Changes one node's looks and returns the item. */
    @Synchronized
    internal fun editLooks(path: String, edit: (StubTree.Node) -> Unit): LibraryItem {
        val node = tree.get(path)
        edit(node)
        return itemOf(node)
    }

    /** M9: for StubLooks. */
    @Synchronized
    internal fun setPinned(path: String, pinned: Boolean): LibraryItem = itemOf(tree.setPinned(path, pinned))

    /** M9: for StubLooks. */
    @Synchronized
    internal fun pinnedItems(): List<LibraryItem> = tree.pinned().map(::itemOf)

    @Synchronized
    override fun listFolder(path: String, sort: SortOrder): List<LibraryItem> =
        tree.list(path, sort).map(::itemOf)

    @Synchronized
    override fun item(path: String): LibraryItem = itemOf(tree.get(path))

    @Synchronized
    override fun notebookItem(id: String): LibraryItem {
        val node = tree.all().firstOrNull { it.notebookId == id } ?: throw NoSuchElementException("No notebook $id")
        val item = itemOf(node)
        if (item.encrypted && org.inkstead.app.encryption.EncryptionBridge.support?.service(this)?.status()?.unlocked != true) {
            throw org.inkstead.app.encryption.EncryptionException(org.inkstead.app.encryption.EncryptionFailure.Locked)
        }
        return item
    }

    @Synchronized
    override fun createFolder(parent: String, name: String): LibraryItem =
        itemOf(tree.create(parent, ItemKind.Folder, name))

    @Synchronized
    override fun createNote(parent: String, title: String): LibraryItem {
        val clean = LibraryPaths.cleanName(title) ?: throw IllegalArgumentException("Empty title")
        return itemOf(tree.create(parent, ItemKind.Note, clean, text = "# $clean\n"))
    }

    @Synchronized
    override fun createNotebookIn(parent: String, title: String): LibraryItem {
        val nb = StubNotebook(StubCore.newId("b"), title)
        val node = tree.create(parent, ItemKind.Notebook, title, notebookId = nb.id)
        nb.title = LibraryPaths.stem(node.path)
        notebooks[nb.id] = nb
        return itemOf(node)
    }

    @Synchronized
    override fun renameItem(path: String, newName: String): LibraryItem {
        val node = tree.rename(path, newName)
        node.notebookId?.let { notebooks[it]?.title = LibraryPaths.stem(node.path) }
        return itemOf(node)
    }

    @Synchronized
    override fun moveItem(path: String, newParent: String): LibraryItem = itemOf(tree.move(path, newParent))

    @Synchronized
    override fun importFile(sourcePath: String, parent: String): LibraryItem {
        val file = File(sourcePath)
        val name = file.name
        val ext = name.substringAfterLast('.', "").lowercase()
        val node = if (ext in TEXT_EXTENSIONS) {
            tree.create(parent, ItemKind.Note, name.substringBeforeLast('.'), text = file.readText())
        } else {
            tree.create(parent, ItemKind.File, name, size = file.length())
        }
        return itemOf(node)
    }

    @Synchronized
    override fun trashItem(path: String): TrashEntry = tree.trash(path)

    @Synchronized
    override fun listTrash(): List<TrashEntry> = tree.listTrash()

    @Synchronized
    override fun restoreTrash(id: String): LibraryItem = itemOf(tree.restore(id))

    @Synchronized
    override fun deleteTrash(id: String) {
        tree.deleteTrash(id)
        dropRemovedNotebooks()
    }

    @Synchronized
    override fun emptyTrash() {
        tree.emptyTrash()
        dropRemovedNotebooks()
    }

    @Synchronized
    override fun purgeTrash(retentionDays: Int): Int = tree.purge(retentionDays).also { dropRemovedNotebooks() }

    private fun dropRemovedNotebooks() {
        tree.removedNotebooks.forEach { notebooks.remove(it) }
        tree.removedNotebooks.clear()
    }

    @Synchronized
    override fun openNote(path: String): NoteHandle {
        val node = tree.get(path)
        require(node.kind == ItemKind.Note) { "$path is not a note" }
        return StubNote(this, node)
    }

    /** Called by notes; the node keeps its identity across renames and moves. */
    @Synchronized
    fun write(node: StubTree.Node, text: String) {
        node.text = text
        node.modifiedMs = System.currentTimeMillis()
    }

    @Synchronized
    override fun attachIndex(cacheDir: String): IndexStatus = status()

    @Synchronized
    override fun reindex(): IndexStatus = status()

    private fun status(): IndexStatus {
        val total = tree.all().count { it.kind != ItemKind.Folder }
        return IndexStatus(total, total, ready = true)
    }

    @Synchronized
    override fun search(query: String, limit: Int): List<SearchHit> = search.search(query, limit)

    @Synchronized
    override fun quickSwitch(query: String, limit: Int): List<LibraryItem> =
        search.quickSwitch(query, limit).map(::itemOf)

    @Synchronized
    override fun markOpened(path: String) = tree.markOpened(path)

    @Synchronized
    override fun recent(limit: Int): List<LibraryItem> = tree.recent(limit).map(::itemOf)

    @Synchronized
    override fun clearRecent(cacheDir: String?) = tree.clearRecent()

    @Synchronized
    override fun backlinks(path: String): List<LinkRef> = search.backlinks(path)

    @Synchronized
    override fun unlinkedMentions(path: String): List<LinkRef> = search.unlinkedMentions(path)

    @Synchronized
    override fun resolveLink(target: String, fromPath: String): String? = tree.resolve(target, fromPath)

    @Synchronized
    override fun tags(): List<TagCount> = search.tags()

    @Synchronized
    override fun itemsWithTag(tag: String): List<LibraryItem> = search.itemsWithTag(tag).map(::itemOf)

    @Synchronized
    override fun renameTag(oldTag: String, newTag: String): TagOperationReport = search.renameTag(oldTag, newTag)

    @Synchronized
    override fun mergeTags(sourceTag: String, targetTag: String): TagOperationReport = search.mergeTags(sourceTag, targetTag)

    @Synchronized
    override fun removeTagFromNote(path: String, tag: String): Boolean = search.removeTagFromNote(path, tag)

    @Synchronized
    override fun savedSearches(): List<SavedSearch> = savedSearchMap.values.toList()

    @Synchronized
    override fun saveSearch(search: SavedSearch): SavedSearch {
        val name = search.name.trim()
        require(name.isNotEmpty()) { "Saved search name cannot be empty." }
        val id = search.id.trim().ifEmpty { StubCore.newId("ss") }
        val saved = search.copy(
            id = id,
            name = name,
            query = search.query.trim(),
            folder = search.folder?.trim()?.takeIf { it.isNotEmpty() },
            tag = search.tag?.trim()?.removePrefix("#")?.takeIf { it.isNotEmpty() },
            kind = search.kind?.trim()?.takeIf { it.isNotEmpty() },
        )
        savedSearchMap[id] = saved
        return saved
    }

    @Synchronized
    override fun deleteSavedSearch(id: String) {
        savedSearchMap.remove(id)
    }

    private companion object {
        val TEXT_EXTENSIONS = setOf("md", "markdown", "txt")
    }
}

/** A note in the stub: whole-text snapshots as undo steps, written back on [save]. */
private class StubNote(private val library: StubLibrary, private val node: StubTree.Node) : NoteHandle {
    private var text = node.text
    private val undoStack = ArrayDeque<String>()
    private val redoStack = ArrayDeque<String>()

    override fun path(): String = node.path

    override fun title(): String = LibraryPaths.stem(node.path)

    @Synchronized
    override fun text(): String = text

    @Synchronized
    override fun replace(start: Int, len: Int, text: String) {
        require(start in 0..this.text.length && start + len <= this.text.length) { "Range out of bounds" }
        change(this.text.substring(0, start) + text + this.text.substring(start + len))
    }

    @Synchronized
    override fun setText(text: String) = change(text)

    private fun change(new: String) {
        if (new == text) return
        undoStack.addLast(text)
        redoStack.clear()
        text = new
    }

    @Synchronized
    override fun undo(): Boolean {
        val previous = undoStack.removeLastOrNull() ?: return false
        redoStack.addLast(text)
        text = previous
        return true
    }

    @Synchronized
    override fun redo(): Boolean {
        val next = redoStack.removeLastOrNull() ?: return false
        undoStack.addLast(text)
        text = next
        return true
    }

    @Synchronized
    override fun canUndo(): Boolean = undoStack.isNotEmpty()

    @Synchronized
    override fun canRedo(): Boolean = redoStack.isNotEmpty()

    /** The stub has no other devices, so nothing ever arrives. */
    override fun takeRemoteEdits(): List<RemoteTextEdit> = emptyList()

    override fun save() {
        val snapshot = synchronized(this) { text }
        library.write(node, snapshot)
    }
}

internal class StubNotebook(override val id: String, title: String) : InkNotebookHandle, org.inkstead.app.editor.FlowSetting {
    @Volatile
    override var title: String = title

    internal val pages = ArrayList<StubPage>()
    private var modified = System.currentTimeMillis()

    /** Paper options (Paper.kt): the paper for new pages, the direction, headings for tests. */
    internal var paperDefaults: PagePaper? = null
    internal var direction = "ltr"

    /** The page flow (PAG-09, #199), a notebook setting. */
    @Volatile
    override var pageFlow = org.inkstead.app.editor.FlowDirection.Vertical
    internal var headings: List<HandwritingHeading> = emptyList()

    init {
        pages += StubPage(StubCore.newId("p"), "lined")
    }

    fun info() = NotebookInfo(id, title, modified)

    internal fun touch() {
        modified = System.currentTimeMillis()
    }

    internal fun find(pageId: String) = pages.firstOrNull { it.id == pageId }
        ?: throw NoSuchElementException("No page $pageId")

    @Synchronized
    override fun pages(): List<PageSummary> = pages.mapIndexed { i, p -> p.summary(i) }

    @Synchronized
    override fun addPage(at: Int, template: String): PageSummary {
        val page = StubPage(StubCore.newId("p"), template)
        val index = at.coerceIn(0, pages.size)
        pages.add(index, page)
        touch()
        return page.summary(index)
    }

    @Synchronized
    override fun movePage(from: Int, to: Int) {
        require(from in pages.indices) { "No page at $from" }
        val page = pages.removeAt(from)
        pages.add(to.coerceIn(0, pages.size), page)
        touch()
    }

    @Synchronized
    override fun duplicatePage(pageId: String): PageSummary {
        val source = find(pageId)
        val copy = StubPage(StubCore.newId("p"), source.template)
        copy.bookmarked = source.bookmarked
        copy.sizeName = source.sizeName
        copy.orientation = source.orientation
        copy.paperColor = source.paperColor
        copy.width = source.width
        copy.height = source.height
        copy.copyStrokesFrom(source)
        val index = pages.indexOf(source) + 1
        pages.add(index, copy)
        touch()
        return copy.summary(index)
    }

    /** Deleted pages, newest first, with their old place (PAG-08). */
    private val deleted = ArrayList<Triple<StubPage, Int, Long>>()

    /** The empty page that replaced the deleted last page: (deleted, empty). */
    private var replacedLast: Pair<String, String>? = null

    @Synchronized
    override fun deletePage(pageId: String) {
        val page = find(pageId)
        val index = pages.indexOf(page)
        pages.remove(page)
        deleted.add(0, Triple(page, index, System.currentTimeMillis()))
        // A notebook always has at least one page (PAG-08).
        if (pages.isEmpty()) {
            val empty = StubPage(StubCore.newId("p"), "lined")
            pages += empty
            replacedLast = pageId to empty.id
        }
        touch()
    }

    @Synchronized
    override fun deletedPages(): List<DeletedPage> {
        val now = System.currentTimeMillis()
        val day = 86_400_000L
        return deleted.map { (page, index, at) ->
            val left = (at + 30 * day - now).coerceAtLeast(0)
            DeletedPage(page.summary(index.coerceAtMost(pages.size)), at, ((left + day - 1) / day).toInt())
        }
    }

    @Synchronized
    override fun restorePage(pageId: String): PageSummary {
        val entry = deleted.firstOrNull { it.first.id == pageId } ?: throw NoSuchElementException("No deleted page $pageId")
        deleted.remove(entry)
        val only = pages.singleOrNull()
        if (replacedLast?.first == pageId && only != null && only.id == replacedLast?.second &&
            only.strokes.isEmpty() && only.objects.isEmpty()
        ) {
            pages.clear()
        }
        replacedLast = null
        val index = entry.second.coerceAtMost(pages.size)
        pages.add(index, entry.first)
        touch()
        return entry.first.summary(index)
    }

    @Synchronized
    override fun setTemplate(pageId: String, template: String) {
        find(pageId).template = template
        touch()
    }

    @Synchronized
    override fun setBookmark(pageId: String, bookmarked: Boolean) {
        find(pageId).bookmarked = bookmarked
        touch()
    }

    @Synchronized
    override fun rotatePages(pageIds: List<String>, quarters: Int): List<PageSummary> =
        pageIds.map(::find).filter { it.kind != "whiteboard" }.map { page ->
            page.rotation = PageTurn.turned(page.rotation, quarters)
            touch()
            page.summary(pages.indexOf(page))
        }

    @Synchronized
    override fun openPage(pageId: String): InkPageHandle = find(pageId).also { it.notebook = this }

    @Synchronized
    override fun pageSvg(pageId: String): String =
        // Deleted pages have a thumbnail too (PAG-08).
        (deleted.firstOrNull { it.first.id == pageId }?.first ?: find(pageId)).svg()

    @Synchronized
    fun indexOf(page: StubPage): Int = pages.indexOf(page)
}

internal class StubStroke(val view: StrokeView, val points: List<InkPoint>)

internal class StubPage(val id: String, var template: String) : InkPageHandle {
    var bookmarked = false
    var notebook: StubNotebook? = null
    private var modified = System.currentTimeMillis()
    internal val strokes = LinkedHashMap<String, StubStroke>()

    /** M4: objects on the page, and the page size (whiteboards and ink blocks change it). */
    internal val objects = LinkedHashMap<String, CanvasObject>()
    internal var width = PenDefaults.A4_WIDTH
    internal var height = PenDefaults.A4_HEIGHT
    internal var kind = "paper"
    internal var locked = false
    internal var plannerDate: String? = null

    /** PAG-28: 0, 90, 180 or 270. */
    internal var rotation = 0

    /** Paper options (Paper.kt). */
    internal var sizeName = "A4"
    internal var orientation = PagePaper.PORTRAIT
    internal var paperColor = ""

    /** One undo step: what it removed and what it added. */
    internal class Step(
        val removed: List<StubStroke>,
        val added: List<StubStroke>,
        val removedObjects: List<CanvasObject> = emptyList(),
        val addedObjects: List<CanvasObject> = emptyList(),
    )

    private val undoStack = ArrayDeque<Step>()
    private val redoStack = ArrayDeque<Step>()

    fun summary(index: Int) = PageSummary(
        id, index, template, width, height, bookmarked, modified, kind, locked, plannerDate, rotation,
    )

    @Synchronized
    fun copyStrokesFrom(other: StubPage) {
        for (s in other.snapshot()) {
            val copy = makeStroke(s.view.style, s.points, like = s.view, outlineOverride = s.view.outline)
            strokes[copy.view.id] = copy
        }
        // Objects keep their content; only the id is new.
        for (o in other.objects.values) {
            val copy = StubCanvasObjects.withId(o, StubCore.newId("o"))
            objects[copy.id] = copy
        }
        width = other.width
        height = other.height
        kind = other.kind
        rotation = other.rotation
    }

    @Synchronized
    fun snapshot(): List<StubStroke> = strokes.values.toList()

    // Not synchronized on the page: it takes the notebook's lock, and the notebook may already
    // hold its own while it calls into a page.
    override fun summary(): PageSummary = summary(notebook?.indexOf(this) ?: 0)

    @Synchronized
    override fun strokes(): List<StrokeView> = strokes.values.map { it.view }

    @Synchronized
    override fun addStroke(style: StrokeStyle, points: List<InkPoint>): StrokeView {
        require(points.isNotEmpty()) { "A stroke needs at least one point" }
        val stroke = makeStroke(style, points)
        apply(Step(removed = emptyList(), added = listOf(stroke)))
        return stroke.view
    }

    @Synchronized
    override fun eraseStrokesAt(path: List<InkPoint>, radius: Float): PageChange {
        val hit = strokes.values.filter { Geometry.pathTouchesOutline(path, radius, it.view.outline, it.view.bbox) }
        return apply(Step(removed = hit, added = emptyList()))
    }

    @Synchronized
    override fun erasePartial(path: List<InkPoint>, radius: Float): PageChange {
        val removed = ArrayList<StubStroke>()
        val added = ArrayList<StubStroke>()
        for (s in strokes.values) {
            if (!Geometry.pathTouchesOutline(path, radius, s.view.outline, s.view.bbox)) continue
            val reach = radius + s.view.style.width / 2
            val keep = s.points.map { p -> distanceToPath(p.x, p.y, path) > reach }
            removed += s
            var run = ArrayList<InkPoint>()
            for (i in s.points.indices) {
                if (keep[i]) {
                    run += s.points[i]
                } else {
                    if (run.size >= 2) added += makeStroke(s.view.style, run, like = s.view)
                    run = ArrayList()
                }
            }
            if (run.size >= 2) added += makeStroke(s.view.style, run, like = s.view)
        }
        return apply(Step(removed, added))
    }

    private fun distanceToPath(x: Float, y: Float, path: List<InkPoint>): Float {
        if (path.size == 1) return hypot(path[0].x - x, path[0].y - y)
        var best = Float.MAX_VALUE
        for (i in 1 until path.size) {
            best = minOf(best, Geometry.distanceToSegment(x, y, path[i - 1].x, path[i - 1].y, path[i].x, path[i].y))
        }
        return best
    }

    @Synchronized
    override fun selectLasso(polygon: FloatArray): List<String> = strokes.values.filter { s ->
        val inside = s.points.count { Geometry.pointInPolygon(it.x, it.y, polygon) }
        inside >= 0.6f * s.points.size
    }.map { it.view.id }

    @Synchronized
    override fun transform(ids: List<String>, m: Affine): PageChange {
        val targets = ids.mapNotNull { strokes[it] }
        val moved = targets.map { s ->
            val pts = s.points.map { it.copy(x = m.mapX(it.x, it.y), y = m.mapY(it.x, it.y)) }
            val scale = kotlin.math.sqrt(kotlin.math.abs(m.a * m.d - m.b * m.c))
            val style = s.view.style.copy(width = s.view.style.width * scale)
            makeStroke(style, pts, id = s.view.id, like = s.view)
        }
        return apply(Step(targets, moved))
    }

    @Synchronized
    override fun delete(ids: List<String>): PageChange = apply(Step(ids.mapNotNull { strokes[it] }, emptyList()))

    @Synchronized
    override fun undo(): PageChange {
        val step = undoStack.removeLastOrNull() ?: return PageChange.None
        redoStack.addLast(step)
        return replace(remove = step.added, add = step.removed, removeObjects = step.addedObjects, addObjects = step.removedObjects)
    }

    @Synchronized
    override fun redo(): PageChange {
        val step = redoStack.removeLastOrNull() ?: return PageChange.None
        undoStack.addLast(step)
        return replace(remove = step.removed, add = step.added, removeObjects = step.removedObjects, addObjects = step.addedObjects)
    }

    @Synchronized
    override fun canUndo(): Boolean = undoStack.isNotEmpty()

    @Synchronized
    override fun canRedo(): Boolean = redoStack.isNotEmpty()

    /** The stub has no other devices, so nothing ever arrives. */
    override fun takeRemoteChange(): PageChange = PageChange.None

    override fun save() = Unit

    internal fun apply(step: Step): PageChange {
        if (step.removed.isEmpty() && step.added.isEmpty() && step.removedObjects.isEmpty() && step.addedObjects.isEmpty()) return PageChange.None
        undoStack.addLast(step)
        redoStack.clear()
        return replace(remove = step.removed, add = step.added, removeObjects = step.removedObjects, addObjects = step.addedObjects)
    }

    private fun replace(
        remove: List<StubStroke>,
        add: List<StubStroke>,
        removeObjects: List<CanvasObject> = emptyList(),
        addObjects: List<CanvasObject> = emptyList(),
    ): PageChange {
        remove.forEach { strokes.remove(it.view.id) }
        add.forEach { strokes[it.view.id] = it }
        removeObjects.forEach { objects.remove(it.id) }
        addObjects.forEach { objects[it.id] = it }
        modified = System.currentTimeMillis()
        // An object that is replaced (an update) comes back in addedObjects only.
        val readded = addObjects.mapTo(HashSet()) { it.id }
        return PageChange(
            added = add.map { it.view },
            removed = remove.map { it.view.id },
            addedObjects = addObjects,
            removedObjects = removeObjects.map { it.id }.filterNot { it in readded },
        )
    }

    /** Next fractional index for a new stroke or object: on top of everything (PAG-19). */
    internal fun nextZ(): String {
        zCounter++
        return "z" + zCounter.toString(36).padStart(6, '0')
    }

    private var zCounter = 0L

    /**
     * A stroke from [points]. [like] carries over the M4 fields (layer, shape, fill, group) of the
     * stroke it replaces; [meta] sets them for a new one.
     */
    internal fun makeStroke(
        style: StrokeStyle,
        points: List<InkPoint>,
        id: String = StubCore.newId("s"),
        like: StrokeView? = null,
        outlineOverride: FloatArray? = null,
    ): StubStroke {
        val outline = outlineOverride ?: Geometry.simpleOutline(style, points)
        val bbox = Geometry.boundsOf(outline) ?: InkRect(points[0].x, points[0].y, 0f, 0f)
        val view = StrokeView(
            id, style, bbox, outline, PenDefaults.opacity(style.tool),
            layer = like?.layer ?: "",
            z = like?.z?.takeIf { it.isNotEmpty() } ?: nextZ(),
            shape = like?.shape,
            fillOutline = like?.fillOutline?.takeIf { it.isNotEmpty() }?.let { old -> moveFill(old, like.bbox, bbox) } ?: FloatArray(0),
            fillColor = like?.fillColor,
            pattern = like?.pattern,
            mirrorOf = like?.mirrorOf,
            group = like?.group,
        )
        return StubStroke(view, points)
    }

    /** Keeps a fill in step with its stroke after a move or scale (by bounding boxes). */
    private fun moveFill(fill: FloatArray, from: InkRect, to: InkRect): FloatArray {
        val sx = if (from.width > 0f) to.width / from.width else 1f
        val sy = if (from.height > 0f) to.height / from.height else 1f
        return FloatArray(fill.size) { i -> if (i % 2 == 0) to.x + (fill[i] - from.x) * sx else to.y + (fill[i] - from.y) * sy }
    }

    @Synchronized
    fun svg(): String {
        val w = PenDefaults.A4_WIDTH
        val h = PenDefaults.A4_HEIGHT
        val body = StringBuilder()
        val ordered = strokes.values.sortedBy { if (it.view.style.tool == PenTool.Highlighter) 0 else 1 }
        for (s in ordered) {
            val o = s.view.outline
            if (o.size < 6) continue
            body.append("<path d=\"M").append(o[0]).append(' ').append(o[1])
            var i = 2
            while (i + 1 < o.size) {
                body.append(" L").append(o[i]).append(' ').append(o[i + 1])
                i += 2
            }
            val rgb = s.view.style.color.take(7)
            body.append(" Z\" fill=\"").append(rgb).append("\" fill-opacity=\"").append(s.view.opacity).append("\"/>")
        }
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 $w $h\">$body</svg>"
    }
}
