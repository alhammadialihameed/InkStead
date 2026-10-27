// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

/**
 * The order PDF render jobs run in (DOC-14): by [Priority] first (what is on screen before what
 * may come next), and newest first within a priority, because the jobs asked for last belong to
 * the page on screen now. Not thread-safe by itself; the tile loader guards it.
 */
class RenderQueue<K> {
    enum class Priority { Preview, Tile, Prefetch }

    private data class Entry<K>(val key: K, val priority: Priority, val seq: Long)

    private val entries = ArrayList<Entry<K>>()
    private var seq = 0L

    val size: Int get() = entries.size

    fun isEmpty(): Boolean = entries.isEmpty()

    operator fun contains(key: K): Boolean = entries.any { it.key == key }

    /** Adds [key], or moves it up when it is already waiting with a lower priority. */
    fun push(key: K, priority: Priority) {
        val i = entries.indexOfFirst { it.key == key }
        if (i >= 0) {
            if (entries[i].priority <= priority) {
                entries[i] = entries[i].copy(seq = ++seq)
                return
            }
            entries.removeAt(i)
        }
        entries += Entry(key, priority, ++seq)
    }

    /** The next job to run, or null. */
    fun pop(): K? {
        if (entries.isEmpty()) return null
        var best = 0
        for (i in 1 until entries.size) {
            val e = entries[i]
            val b = entries[best]
            if (e.priority < b.priority || (e.priority == b.priority && e.seq > b.seq)) best = i
        }
        return entries.removeAt(best).key
    }

    /** Drops every job [keep] says no to; returns how many went. */
    fun retain(keep: (K) -> Boolean): Int {
        val before = entries.size
        entries.retainAll { keep(it.key) }
        return before - entries.size
    }

    fun clear() = entries.clear()
}
