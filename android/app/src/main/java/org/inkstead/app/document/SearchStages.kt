// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

/**
 * Search in a long PDF in stages (DOC-04). The core's `search(query, limit)` reads the pages in
 * order and stops at `limit` hits, so asking for a few hits first gives the first results
 * quickly; each later stage asks for more and its hits start with the ones already shown. A
 * stage that finds fewer hits than it asked for has read the whole document, and the search
 * ends there.
 */
object SearchStages {
    /** Hits asked for by each stage, ending with [max]. */
    fun limits(max: Int): List<Int> = (listOf(1, 25, 100).filter { it < max } + max).distinct()

    /** True when a stage that asked for [limit] hits and got [found] has read the whole document. */
    fun isComplete(limit: Int, found: Int, max: Int): Boolean = found < limit || limit >= max
}
