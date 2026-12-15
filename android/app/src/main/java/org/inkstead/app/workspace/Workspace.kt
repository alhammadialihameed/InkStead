// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.workspace

/*
 * The open tabs of this device (M9): which items are open as tabs, the one in front, the one
 * beside it in a split view and the one in the floating picture-in-picture window. The core keeps
 * it per device (`workspace()` / `setWorkspace()`); every change goes through [WorkspaceStore]
 * and the app goes on with what that returns. No Android imports, so it is tested on the JVM.
 */

/** A tab: an item path and, for a notebook or PDF, the page to show. */
data class WorkspaceTab(val path: String, val page: String? = null)

/** A named group of open tabs in the workspace (Flow 13: Group notes). */
data class WorkspaceTabGroup(
    val id: String,
    val name: String,
    val paths: List<String>,
)

/**
 * The tabs and what is on screen. [active] is the tab in the leading pane, [split] the one in
 * the trailing pane, [pip] the one in the floating window; one tab is never in two places.
 * [splitRatio] is the leading pane's share of the width, from [MIN_RATIO] to [MAX_RATIO].
 * [scrollTogether] links vertical scrolling between the two split panes.
 * [groups] organizes tabs into named groups.
 */
data class Workspace(
    val tabs: List<WorkspaceTab> = emptyList(),
    val active: Int = 0,
    val split: Int? = null,
    val splitRatio: Float = 0.5f,
    val pip: Int? = null,
    val scrollTogether: Boolean = false,
    val groups: List<WorkspaceTabGroup> = emptyList(),
) {
    val isEmpty: Boolean get() = tabs.isEmpty()
    val activeTab: WorkspaceTab? get() = tabs.getOrNull(active)
    val splitTab: WorkspaceTab? get() = split?.let { tabs.getOrNull(it) }
    val pipTab: WorkspaceTab? get() = pip?.let { tabs.getOrNull(it) }

    fun indexOf(path: String): Int = tabs.indexOfFirst { it.path == path }

    /** A core relocation changes the tab's identity in place, including its group membership. */
    fun relocated(from: String, to: String): Workspace {
        if (from == to || indexOf(from) < 0) return this
        val base = close(indexOf(to))
        return base.copy(
            tabs = base.tabs.map { if (it.path == from) it.copy(path = to) else it },
            groups = base.groups.map { group ->
                group.copy(paths = group.paths.map { if (it == from) to else it })
            },
        )
    }

    /**
     * Opens [path] as a new tab in front, or brings its tab to the front. A [page] replaces the
     * tab's page.
     */
    fun open(path: String, page: String? = null): Workspace {
        val i = indexOf(path)
        if (i >= 0) {
            val withPage = if (page != null) copy(tabs = tabs.toMutableList().also { it[i] = it[i].copy(page = page) }) else this
            return withPage.activate(i)
        }
        val next = copy(tabs = tabs + WorkspaceTab(path, page), active = tabs.size)
        return next.trimmed()
    }

    /**
     * A tap on a tab: it goes to the leading pane. The split tab swaps sides; the floating tab
     * leaves its window.
     */
    fun activate(i: Int): Workspace = when {
        i !in tabs.indices || i == active -> this
        i == split -> swap()
        i == pip -> copy(active = i, pip = null)
        else -> copy(active = i)
    }

    /**
     * Closes tab [i]. When it was in front, its neighbour (right, else left) comes to the front,
     * preferring one that is not already beside it or floating.
     */
    fun close(i: Int): Workspace {
        if (i !in tabs.indices) return this
        if (tabs.size == 1) return Workspace(splitRatio = splitRatio)
        var active = active
        var split = split
        var pip = pip
        if (i == active) {
            val n = neighbour(i, setOfNotNull(split, pip)) ?: neighbour(i, setOfNotNull(pip)) ?: neighbour(i, emptySet())!!
            if (n == split) split = null
            if (n == pip) pip = null
            active = n
        }
        if (i == split) split = null
        if (i == pip) pip = null
        fun shift(j: Int) = if (j > i) j - 1 else j
        val remaining = tabs.filterIndexed { j, _ -> j != i }
        val nextSplit = split?.let(::shift)
        return copy(
            tabs = remaining,
            active = shift(active),
            split = nextSplit,
            pip = pip?.let(::shift),
            scrollTogether = scrollTogether && nextSplit != null,
            groups = pruneGroups(groups, remaining),
        )
    }

    /** Keeps only tab [i], in front. */
    fun closeOthers(i: Int): Workspace =
        if (i !in tabs.indices) this else Workspace(tabs = listOf(tabs[i]), splitRatio = splitRatio)

    /** Closes every tab and leaves an empty workspace. */
    fun closeAll(): Workspace = Workspace(splitRatio = splitRatio)

    /** Toggles linked scrolling between the two split panes. */
    fun toggleScrollTogether(): Workspace =
        if (split != null) copy(scrollTogether = !scrollTogether) else copy(scrollTogether = false)

    /** Sets linked scrolling; only active while a split pane is open. */
    fun setScrollTogether(enabled: Boolean): Workspace =
        copy(scrollTogether = enabled && split != null)

    /** Finds the tab group containing [path], if any. */
    fun groupOf(path: String): WorkspaceTabGroup? = groups.firstOrNull { path in it.paths }

    /**
     * Groups [paths] under [name]. Paths not currently open are ignored; each path belongs to at
     * most one group, and empty groups are dropped.
     */
    fun groupTabs(name: String, paths: List<String>): Workspace {
        val openPaths = tabs.mapTo(HashSet()) { it.path }
        val target = paths.distinct().filter { it in openPaths }
        val trimmedName = name.trim()
        if (trimmedName.isEmpty() || target.isEmpty()) return this
        val targetSet = target.toSet()
        val updated = groups.mapNotNull { g ->
            val kept = g.paths.filter { it !in targetSet }
            if (kept.isEmpty()) null else g.copy(paths = kept)
        }
        val existingIdx = updated.indexOfFirst { it.name.equals(trimmedName, ignoreCase = true) }
        val nextGroups = if (existingIdx >= 0) {
            updated.toMutableList().also { list ->
                val prev = list[existingIdx]
                list[existingIdx] = prev.copy(paths = (prev.paths + target).distinct())
            }
        } else {
            val id = "grp-${trimmedName.lowercase().replace(Regex("[^a-z0-9]+"), "-")}-${updated.size + 1}"
            updated + WorkspaceTabGroup(id = id, name = trimmedName, paths = target)
        }
        return copy(groups = nextGroups)
    }

    /** Removes [path] from any tab group. */
    fun ungroupTab(path: String): Workspace = copy(
        groups = groups.mapNotNull { g ->
            val kept = g.paths.filter { it != path }
            if (kept.isEmpty()) null else g.copy(paths = kept)
        },
    )

    /** Dissolves a tab group while keeping its tabs open. */
    fun ungroup(groupId: String): Workspace = copy(groups = groups.filterNot { it.id == groupId })

    /** Closes all tabs belonging to [groupId]. */
    fun closeGroup(groupId: String): Workspace {
        val grp = groups.firstOrNull { it.id == groupId } ?: return this
        val toClose = grp.paths.toSet()
        var w = this
        for (i in tabs.indices.reversed()) {
            if (tabs[i].path in toClose) {
                val idx = w.indexOf(tabs[i].path)
                if (idx >= 0) w = w.close(idx)
            }
        }
        return w.ungroup(groupId)
    }

    /** Groups all open tabs by their parent folder (or [rootLabel] for top-level items). */
    fun autoGroupByFolder(rootLabel: String = "Library"): Workspace {
        if (tabs.isEmpty()) return this
        val byFolder = LinkedHashMap<String, MutableList<String>>()
        for (tab in tabs) {
            val folder = tab.path.substringBeforeLast('/', "").ifBlank { rootLabel }
            byFolder.getOrPut(folder) { ArrayList() }.add(tab.path)
        }
        val nextGroups = byFolder.entries.mapIndexed { idx, (folder, paths) ->
            val slug = folder.lowercase().replace(Regex("[^a-z0-9]+"), "-").trim('-').ifEmpty { "root" }
            WorkspaceTabGroup(id = "folder-$slug-$idx", name = folder, paths = paths)
        }
        return copy(groups = nextGroups)
    }

    /**
     * Shows tab [i] in the trailing pane. The tab in front stays, unless it is [i] itself: then
     * its neighbour comes to the front. With nothing to show beside it, nothing changes.
     */
    fun openBeside(i: Int): Workspace {
        if (i !in tabs.indices || i == split) return this
        if (i == active) {
            val n = neighbour(i, setOfNotNull(pip)) ?: return this
            return copy(active = n, split = i, pip = pip.takeIf { it != n })
        }
        return copy(split = i, pip = pip.takeIf { it != i })
    }

    /**
     * Floats tab [i] in the picture-in-picture window. When it was in front, the split tab or a
     * neighbour takes its place; the only tab on screen does not float.
     */
    fun float(i: Int): Workspace {
        if (i !in tabs.indices || i == pip) return this
        if (i == active) {
            split?.let { s -> return copy(active = s, split = null, pip = i) }
            val n = neighbour(i, emptySet()) ?: return this
            return copy(active = n, pip = i)
        }
        return copy(split = split.takeIf { it != i }, pip = i)
    }

    /** Swaps the two sides of the split view. */
    fun swap(): Workspace = split?.let { copy(active = it, split = active) } ?: this

    fun closeSplit(): Workspace = copy(split = null, scrollTogether = false)

    /** Closes the floating window; its tab stays. */
    fun unfloat(): Workspace = copy(pip = null)

    /** The floating tab comes to the front, out of its window. */
    fun pipToFront(): Workspace = pip?.let { copy(active = it, pip = null) } ?: this

    fun withRatio(ratio: Float): Workspace = copy(splitRatio = ratio.coerceIn(MIN_RATIO, MAX_RATIO))

    /** Remembers the page shown in the tab of [path]. */
    fun withPage(path: String, page: String?): Workspace {
        val i = indexOf(path)
        if (i < 0 || tabs[i].page == page) return this
        return copy(tabs = tabs.toMutableList().also { it[i] = it[i].copy(page = page) })
    }

    /**
     * Repaired the way the core does it: repeated paths merged (the first stays), indices out of
     * range reset, one tab in one place only, the ratio clamped, at most [MAX_TABS] tabs.
     */
    fun normalized(): Workspace {
        val firstOf = HashMap<String, Int>()
        val kept = ArrayList<WorkspaceTab>()
        val map = IntArray(tabs.size)
        tabs.forEachIndexed { j, t ->
            if (t.path.isEmpty()) {
                map[j] = -1
            } else {
                map[j] = firstOf.getOrPut(t.path) { kept += t; kept.size - 1 }
            }
        }
        fun remap(j: Int?): Int? = j?.takeIf { it in map.indices }?.let { map[it] }?.takeIf { it >= 0 }
        val active = remap(active) ?: 0
        val split = remap(split)?.takeIf { it != active }
        val pip = remap(pip)?.takeIf { it != active && it != split }
        return Workspace(
            tabs = kept,
            active = active,
            split = split,
            splitRatio = splitRatio.coerceIn(MIN_RATIO, MAX_RATIO),
            pip = pip,
            scrollTogether = scrollTogether && split != null,
            groups = pruneGroups(groups, kept),
        ).trimmed()
    }

    private fun pruneGroups(list: List<WorkspaceTabGroup>, open: List<WorkspaceTab>): List<WorkspaceTabGroup> {
        if (list.isEmpty()) return emptyList()
        val openPaths = open.mapTo(HashSet()) { it.path }
        return list.mapNotNull { g ->
            val kept = g.paths.distinct().filter { it in openPaths }
            if (kept.isEmpty()) null else g.copy(paths = kept)
        }
    }

    /** Drops the leftmost tabs that are not on screen while there are more than [MAX_TABS]. */
    private fun trimmed(): Workspace {
        var w = this
        while (w.tabs.size > MAX_TABS) {
            val shown = setOfNotNull(w.active, w.split, w.pip)
            val i = w.tabs.indices.firstOrNull { it !in shown } ?: break
            w = w.close(i)
        }
        return w
    }

    /** The nearest tab to [i] (right first, then left) that is not in [skip]. */
    private fun neighbour(i: Int, skip: Set<Int>): Int? {
        for (d in 1 until tabs.size) {
            val right = i + d
            if (right in tabs.indices && right !in skip) return right
            val left = i - d
            if (left in tabs.indices && left !in skip) return left
        }
        return null
    }

    companion object {
        const val MAX_TABS = 24
        const val MIN_RATIO = 0.2f
        const val MAX_RATIO = 0.8f
    }
}

/** This device's saved workspace; the core's `workspace()` and `setWorkspace()`. */
interface WorkspaceStore {
    fun load(): Workspace

    /** Saves [workspace] and returns it as saved (normalized). */
    fun save(workspace: Workspace): Workspace
}

/** The stub core's workspace: kept in memory, normalized like the core does. */
class MemoryWorkspaceStore : WorkspaceStore {
    private var saved = Workspace()

    @Synchronized
    override fun load(): Workspace = saved

    @Synchronized
    override fun save(workspace: Workspace): Workspace = workspace.normalized().also { saved = it }
}
