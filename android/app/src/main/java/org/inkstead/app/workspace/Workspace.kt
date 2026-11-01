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

/**
 * The tabs and what is on screen. [active] is the tab in the leading pane, [split] the one in
 * the trailing pane, [pip] the one in the floating window; one tab is never in two places.
 * [splitRatio] is the leading pane's share of the width, from [MIN_RATIO] to [MAX_RATIO].
 */
data class Workspace(
    val tabs: List<WorkspaceTab> = emptyList(),
    val active: Int = 0,
    val split: Int? = null,
    val splitRatio: Float = 0.5f,
    val pip: Int? = null,
) {
    val isEmpty: Boolean get() = tabs.isEmpty()
    val activeTab: WorkspaceTab? get() = tabs.getOrNull(active)
    val splitTab: WorkspaceTab? get() = split?.let { tabs.getOrNull(it) }
    val pipTab: WorkspaceTab? get() = pip?.let { tabs.getOrNull(it) }

    fun indexOf(path: String): Int = tabs.indexOfFirst { it.path == path }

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
        return copy(
            tabs = tabs.filterIndexed { j, _ -> j != i },
            active = shift(active),
            split = split?.let(::shift),
            pip = pip?.let(::shift),
        )
    }

    /** Keeps only tab [i], in front. */
    fun closeOthers(i: Int): Workspace =
        if (i !in tabs.indices) this else Workspace(tabs = listOf(tabs[i]), splitRatio = splitRatio)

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

    fun closeSplit(): Workspace = copy(split = null)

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
        return Workspace(kept, active, split, splitRatio.coerceIn(MIN_RATIO, MAX_RATIO), pip).trimmed()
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
