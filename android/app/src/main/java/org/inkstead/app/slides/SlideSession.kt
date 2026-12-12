// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.slides

import org.inkstead.app.knowledge.SlideDeck

// Splitting inside a multiline comment can expose its tail. Preserve even repeated notes.
internal fun SlideDeck.safeSplit(candidate: SlideDeck): SlideDeck {
    val notes = candidate.slides.joinToString("\n") { it.notes }
    var start = 0
    for (slide in slides) {
        if (slide.notes.isEmpty()) continue
        val at = notes.indexOf(slide.notes, start)
        if (at < 0) return this
        start = at + slide.notes.length
    }
    return candidate
}

internal fun SlideDeck.audienceDeck() = copy(slides = slides.map { it.copy(notes = "") })

internal data class SlideRoute(val audience: Int? = null, val presenter: Boolean = false) {
    // A disconnected screen must never silently become a new audience with the same id.
    fun refreshed(ids: Set<Int>) = if (audience in ids) this else SlideRoute()
    fun privateView(local: Boolean, attached: Int?, locked: Boolean) =
        local && !locked && presenter && (audience == null || audience == attached)
}

internal data class TalkClock(val since: Long? = null, val saved: Long = 0) {
    fun elapsed(now: Long) = saved + (since?.let { now - it } ?: 0L)
    fun toggle(now: Long) = if (since == null) copy(since = now) else TalkClock(null, elapsed(now))
    fun reset(now: Long) = TalkClock(since?.let { now })
}
