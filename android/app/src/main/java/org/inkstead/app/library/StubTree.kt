// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/**
 * The library tree, trash, recents and a simple search for the stub core. Not thread safe;
 * the stub library synchronizes around it. Notebook pages live in the stub notebooks; a
 * notebook node only carries its id.
 */
class StubTree(private val clock: () -> Long = System::currentTimeMillis) {

    class Node(
        var path: String,
        val kind: ItemKind,
        val createdMs: Long,
        var modifiedMs: Long,
        var text: String = "",
        var size: Long = 0,
        val notebookId: String? = null,
        /** M8: set by the stub's encryption on notes, notebooks and folders. */
        var encrypted: Boolean = false,
        /** M9: folder color and symbol, notebook cover, and when it was pinned (null: not pinned). */
        var color: String? = null,
        var symbol: String? = null,
        var cover: String? = null,
        var pinnedAt: Long? = null,
    )

    private class Trashed(val entry: TrashEntry, val nodes: List<Node>)

    private val nodes = LinkedHashMap<String, Node>()
    private val trash = LinkedHashMap<String, Trashed>()
    private val recents = ArrayList<String>()
    private var nextTrashId = 0L

    /** Notebook ids whose nodes were deleted permanently, for the stub to drop. */
    val removedNotebooks = ArrayList<String>()

    private fun node(path: String): Node =
        nodes[LibraryPaths.nfc(path)] ?: throw NoSuchElementException("No item at $path")

    private fun requireFolder(path: String) {
        if (path.isNotEmpty() && node(path).kind != ItemKind.Folder) {
            throw IllegalArgumentException("$path is not a folder")
        }
    }

    private fun children(parent: String): List<Node> =
        nodes.values.filter { LibraryPaths.parentOf(it.path) == parent }

    fun displayName(n: Node, notebookTitle: (String) -> String?): String = when (n.kind) {
        ItemKind.Note -> LibraryPaths.stem(n.path)
        ItemKind.Notebook -> n.notebookId?.let(notebookTitle) ?: LibraryPaths.stem(n.path)
        else -> LibraryPaths.fileName(n.path)
    }

    fun toItem(n: Node, notebookTitle: (String) -> String?): LibraryItem = LibraryItem(
        path = n.path,
        name = displayName(n, notebookTitle),
        kind = n.kind,
        parent = LibraryPaths.parentOf(n.path),
        modifiedMs = n.modifiedMs,
        createdMs = n.createdMs,
        size = if (n.kind == ItemKind.Note) n.text.toByteArray().size.toLong() else n.size,
        childCount = if (n.kind == ItemKind.Folder) children(n.path).size else 0,
        notebookId = n.notebookId,
        encrypted = isEncrypted(n),
        color = n.color,
        symbol = n.symbol,
        cover = n.cover,
        pinned = n.pinnedAt != null,
        titleHidden = n.kind == ItemKind.Notebook && StubLockedTitles.hidden(n.path),
    )

    private var pinCounter = 0L

    /** M9: pins or unpins; the pinned items keep the order they were pinned in. */
    fun setPinned(path: String, pinned: Boolean): Node {
        val n = node(path)
        n.pinnedAt = if (pinned) n.pinnedAt ?: ++pinCounter else null
        return n
    }

    /** M9: the pinned items (not in the trash), in the order they were pinned. */
    fun pinned(): List<Node> = nodes.values.filter { it.pinnedAt != null }.sortedBy { it.pinnedAt }

    /**
     * A note or notebook is encrypted on its own or by a folder above it, as the core does for
     * new ones.
     */
    fun isEncrypted(n: Node): Boolean = when (n.kind) {
        ItemKind.Folder -> n.encrypted
        ItemKind.Note, ItemKind.Notebook ->
            n.encrypted || LibraryPaths.ancestry(LibraryPaths.parentOf(n.path)).any { find(it)?.encrypted == true }
        else -> false
    }

    /** The paths of the encrypted items of [kind]. */
    fun encryptedPaths(kind: ItemKind): List<String> = nodes.values.filter { it.kind == kind && isEncrypted(it) }.map { it.path }

    /**
     * Encrypts or decrypts a note, a notebook, or a folder with the notes and notebooks in it.
     * PDFs and other files stay as they are.
     */
    fun setEncrypted(path: String, encrypted: Boolean): Node {
        val n = node(path)
        require(n.kind == ItemKind.Note || n.kind == ItemKind.Notebook || n.kind == ItemKind.Folder) {
            "Only notes, notebooks and folders can be encrypted."
        }
        n.encrypted = encrypted
        if (n.kind == ItemKind.Folder) {
            nodes.values
                .filter { (it.kind == ItemKind.Note || it.kind == ItemKind.Notebook) && LibraryPaths.isInside(it.path, n.path) }
                .forEach { it.encrypted = encrypted }
        }
        return n
    }

    fun find(path: String): Node? = nodes[LibraryPaths.nfc(path)]

    fun get(path: String): Node = node(path)

    fun list(path: String, sort: SortOrder): List<Node> {
        requireFolder(LibraryPaths.nfc(path))
        val all = children(LibraryPaths.nfc(path)).filterNot { LibraryPaths.fileName(it.path).startsWith(".") }
        val byField: Comparator<Node> = when (sort.field) {
            SortField.Name -> Comparator { a, b -> NaturalOrder.compare(LibraryPaths.fileName(a.path), LibraryPaths.fileName(b.path)) }
            SortField.Modified -> compareBy { it.modifiedMs }
            SortField.Created -> compareBy { it.createdMs }
            SortField.Size -> compareBy { if (it.kind == ItemKind.Note) it.text.length.toLong() else it.size }
            SortField.Kind -> compareBy<Node> { it.kind.ordinal }
                .then { a, b -> NaturalOrder.compare(LibraryPaths.fileName(a.path), LibraryPaths.fileName(b.path)) }
        }
        val ordered = if (sort.ascending) byField else byField.reversed()
        val withFolders = if (sort.foldersFirst) compareBy<Node> { if (it.kind == ItemKind.Folder) 0 else 1 }.then(ordered) else ordered
        // M9: pinned items come first, each group in the chosen order, as in the core.
        return all.sortedWith(compareBy<Node> { if (it.pinnedAt != null) 0 else 1 }.then(withFolders))
    }

    private fun fileNameFor(kind: ItemKind, name: String): String = when (kind) {
        ItemKind.Note -> "$name.md"
        ItemKind.Notebook -> "$name.ink"
        else -> name
    }

    /** "Name", or "Name (2)" and up when the file name is taken in [parent]. */
    private fun unique(parent: String, kind: ItemKind, name: String, except: String? = null): String {
        val clean = LibraryPaths.cleanName(name) ?: throw IllegalArgumentException("Empty name")
        val base = if (kind == ItemKind.File) clean.substringBeforeLast('.', clean) else clean
        val ext = if (kind == ItemKind.File && clean.contains('.')) "." + clean.substringAfterLast('.') else ""
        var n = 1
        while (true) {
            val candidate = if (n == 1) "$base$ext" else "$base ($n)$ext"
            val path = LibraryPaths.join(parent, fileNameFor(kind, candidate))
            val clash = nodes.keys.any { it.equals(path, ignoreCase = true) && it != except }
            if (!clash) return candidate
            n++
        }
    }

    fun create(parent: String, kind: ItemKind, name: String, text: String = "", size: Long = 0, notebookId: String? = null): Node {
        val p = LibraryPaths.nfc(parent)
        requireFolder(p)
        val chosen = unique(p, kind, name)
        val now = clock()
        val n = Node(LibraryPaths.join(p, fileNameFor(kind, chosen)), kind, now, now, text, size, notebookId)
        nodes[n.path] = n
        return n
    }

    /** Renames and fixes wikilinks to a renamed note or file. Returns the node. */
    fun rename(path: String, newName: String): Node {
        val n = node(path)
        val parent = LibraryPaths.parentOf(n.path)
        val chosen = unique(parent, n.kind, newName, except = n.path)
        val oldTarget = LibraryPaths.stem(n.path)
        val oldFile = LibraryPaths.fileName(n.path)
        relocate(n, LibraryPaths.join(parent, fileNameFor(n.kind, chosen)))
        when (n.kind) {
            ItemKind.Note -> rewriteLinks(oldTarget, LibraryPaths.stem(n.path))
            ItemKind.File -> rewriteLinks(oldFile, LibraryPaths.fileName(n.path))
            else -> Unit
        }
        return n
    }

    fun move(path: String, newParent: String): Node {
        val n = node(path)
        val target = LibraryPaths.nfc(newParent)
        requireFolder(target)
        require(!(n.kind == ItemKind.Folder && LibraryPaths.isInside(target, n.path) && target.isNotEmpty())) {
            "A folder cannot move into itself"
        }
        if (LibraryPaths.parentOf(n.path) == target) return n
        val name = LibraryPaths.fileName(n.path)
        val stem = if (n.kind == ItemKind.Note || n.kind == ItemKind.Notebook) LibraryPaths.stem(n.path) else name
        val chosen = unique(target, n.kind, stem)
        relocate(n, LibraryPaths.join(target, fileNameFor(n.kind, chosen)))
        return n
    }

    private fun relocate(n: Node, newPath: String) {
        val old = n.path
        val moved = nodes.values.filter { LibraryPaths.isInside(it.path, old) }
        moved.forEach { nodes.remove(it.path) }
        for (m in moved) {
            m.path = newPath + m.path.removePrefix(old)
            nodes[m.path] = m
        }
        recents.replaceAll { if (LibraryPaths.isInside(it, old)) newPath + it.removePrefix(old) else it }
        n.modifiedMs = clock()
    }

    private fun rewriteLinks(old: String, new: String) {
        if (old == new) return
        val pattern = Regex("(!?\\[\\[)" + Regex.escape(old) + "(?=[\\]#|])", RegexOption.IGNORE_CASE)
        for (note in nodes.values.filter { it.kind == ItemKind.Note }) {
            val updated = note.text.replace(pattern) { it.groupValues[1] + new }
            if (updated != note.text) note.text = updated
        }
    }

    fun trash(path: String, retentionDays: Int = 30): TrashEntry {
        val n = node(path)
        val moved = nodes.values.filter { LibraryPaths.isInside(it.path, n.path) }
        moved.forEach { nodes.remove(it.path) }
        recents.removeAll { LibraryPaths.isInside(it, n.path) }
        val id = "t-${++nextTrashId}"
        val entry = TrashEntry(
            id = id,
            name = LibraryPaths.fileName(n.path),
            kind = n.kind,
            originalParent = LibraryPaths.parentOf(n.path),
            trashedMs = clock(),
            daysLeft = retentionDays,
        )
        trash[id] = Trashed(entry, moved)
        return entry
    }

    fun listTrash(retentionDays: Int = 30): List<TrashEntry> = trash.values.map { t ->
        val days = ((clock() - t.entry.trashedMs) / DAY_MS).toInt()
        t.entry.copy(daysLeft = (retentionDays - days).coerceAtLeast(0))
    }.sortedByDescending { it.trashedMs }

    fun restore(id: String): Node {
        val t = trash.remove(id) ?: throw NoSuchElementException("No trash entry $id")
        val top = t.nodes.minByOrNull { it.path.length } ?: throw IllegalStateException("Empty trash entry")
        val parent = t.entry.originalParent.takeIf { it.isEmpty() || nodes[it]?.kind == ItemKind.Folder } ?: ""
        val name = if (top.kind == ItemKind.Note || top.kind == ItemKind.Notebook) LibraryPaths.stem(top.path) else LibraryPaths.fileName(top.path)
        val chosen = unique(parent, top.kind, name)
        val newTop = LibraryPaths.join(parent, fileNameFor(top.kind, chosen))
        val old = top.path
        for (m in t.nodes) {
            m.path = newTop + m.path.removePrefix(old)
            nodes[m.path] = m
        }
        return top
    }

    fun deleteTrash(id: String) {
        val t = trash.remove(id) ?: throw NoSuchElementException("No trash entry $id")
        removedNotebooks += t.nodes.mapNotNull { it.notebookId }
    }

    fun emptyTrash() {
        trash.keys.toList().forEach(::deleteTrash)
    }

    fun purge(retentionDays: Int): Int {
        val limit = clock() - retentionDays * DAY_MS
        val old = trash.values.filter { it.entry.trashedMs < limit }.map { it.entry.id }
        old.forEach(::deleteTrash)
        return old.size
    }

    fun markOpened(path: String) {
        val p = LibraryPaths.nfc(path)
        node(p)
        recents.remove(p)
        recents.add(0, p)
        while (recents.size > MAX_RECENTS) recents.removeAt(recents.lastIndex)
    }

    fun recent(limit: Int): List<Node> = recents.mapNotNull { nodes[it] }.take(limit)

    fun clearRecent() = recents.clear()

    fun notes(): List<Node> = nodes.values.filter { it.kind == ItemKind.Note }

    fun all(): Collection<Node> = nodes.values

    /** Obsidian's rule, simplified: an exact path first, then the shortest path with that name. */
    fun resolve(target: String, fromPath: String): String? {
        val t = LibraryPaths.nfc(target.trim()).removePrefix("/")
        if (t.isEmpty()) return null
        val candidates = nodes.values.filter { it.kind != ItemKind.Folder }
        fun matches(n: Node, name: String): Boolean {
            val p = n.path
            return p.equals(name, true) || p.equals("$name.md", true) ||
                p.endsWith("/$name", true) || p.endsWith("/$name.md", true)
        }
        val relative = LibraryPaths.join(LibraryPaths.parentOf(fromPath), t)
        candidates.firstOrNull { it.path.equals(relative, true) || it.path.equals("$relative.md", true) }?.let { return it.path }
        return candidates.filter { matches(it, t) }.minByOrNull { it.path.length }?.path
    }

    companion object {
        const val DAY_MS = 24L * 60 * 60 * 1000
        const val MAX_RECENTS = 200
    }
}

/** The stub's stand-in for the core's hidden titles of locked notebooks (PAG-25), set by StubAppLock. */
object StubLockedTitles {
    @Volatile var hidden: (String) -> Boolean = { false }
}
