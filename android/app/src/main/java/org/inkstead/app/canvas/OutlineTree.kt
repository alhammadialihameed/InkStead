// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.OutlineItem
import org.inkstead.app.ink.StubCanvasOrder

/**
 * The outline as a tree (PAG-11): rows in reading order with their depth, plus the edits the
 * panel makes. Edits return the items to write back with updateOutline; the core merges them per
 * field, so two devices nesting the same item end with the last write.
 */
object OutlineTree {
    const val MAX_DEPTH = 6

    data class Row(val item: OutlineItem, val depth: Int, val hasChildren: Boolean, val expanded: Boolean)

    /**
     * Visible rows. [collapsed] holds the ids the user closed, [opened] the ones they opened past
     * the default; items deeper than [defaultLevels] start closed. Items whose parent is gone sit
     * at the top level.
     */
    fun rows(items: List<OutlineItem>, collapsed: Set<String> = emptySet(), opened: Set<String> = emptySet(), defaultLevels: Int = 2): List<Row> {
        val ids = items.map { it.id }.toSet()
        val children = items.groupBy { if (it.parent in ids) it.parent else "" }.mapValues { (_, v) -> v.sortedBy { it.order } }
        val out = ArrayList<Row>()
        fun walk(parent: String, depth: Int) {
            for (item in children[parent].orEmpty()) {
                val kids = children[item.id].orEmpty().isNotEmpty()
                val open = item.id !in collapsed && (depth + 1 < defaultLevels || item.id in opened)
                out += Row(item, depth, kids, kids && open)
                if (kids && open && depth + 1 < MAX_DEPTH) walk(item.id, depth + 1)
            }
        }
        walk("", 0)
        return out
    }

    private fun siblings(items: List<OutlineItem>, parent: String) = items.filter { it.parent == parent }.sortedBy { it.order }

    private fun depthOf(items: List<OutlineItem>, item: OutlineItem): Int {
        var d = 0
        var p = item.parent
        val byId = items.associateBy { it.id }
        while (p.isNotEmpty() && d < MAX_DEPTH + 1) {
            d++
            p = byId[p]?.parent ?: ""
        }
        return d
    }

    private fun subtreeDepth(items: List<OutlineItem>, id: String): Int {
        val kids = items.filter { it.parent == id }
        return if (kids.isEmpty()) 0 else 1 + kids.maxOf { subtreeDepth(items, it.id) }
    }

    /** Makes the item a child of its previous sibling, at the end; null when it cannot go deeper. */
    fun indent(items: List<OutlineItem>, id: String): OutlineItem? {
        val item = items.firstOrNull { it.id == id } ?: return null
        val sibs = siblings(items, item.parent)
        val i = sibs.indexOf(item)
        if (i <= 0) return null
        if (depthOf(items, item) + 1 + subtreeDepth(items, id) >= MAX_DEPTH) return null
        val newParent = sibs[i - 1]
        val last = siblings(items, newParent.id).lastOrNull()?.order ?: "a0"
        return item.copy(parent = newParent.id, order = StubCanvasOrder.after(last))
    }

    /** Moves the item up a level, right after its old parent; null at the top level. */
    fun outdent(items: List<OutlineItem>, id: String): OutlineItem? {
        val item = items.firstOrNull { it.id == id } ?: return null
        val parent = items.firstOrNull { it.id == item.parent } ?: return null
        val sibs = siblings(items, parent.parent)
        val next = sibs.getOrNull(sibs.indexOf(parent) + 1)?.order ?: ""
        return item.copy(parent = parent.parent, order = StubCanvasOrder.between(parent.order, next))
    }

    /** Swaps the item with its previous ([up]) or next sibling; returns both changed items. */
    fun move(items: List<OutlineItem>, id: String, up: Boolean): List<OutlineItem> {
        val item = items.firstOrNull { it.id == id } ?: return emptyList()
        val sibs = siblings(items, item.parent)
        val i = sibs.indexOf(item)
        val j = if (up) i - 1 else i + 1
        if (j !in sibs.indices) return emptyList()
        val other = sibs[j]
        return listOf(item.copy(order = other.order), other.copy(order = item.order))
    }
}
