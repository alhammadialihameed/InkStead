// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/** The contextual tips (flow 11). [stored] is the id in this device's settings. */
enum class TipId(val stored: String) {
    /** After the first eraser stroke in a notebook: a two-finger tap undoes. */
    TwoFingerUndo("twoFingerUndo"),

    /** When the lasso is first picked: circle ink, then drag it. */
    LassoDrag("lassoDrag"),

    /** Flow 2: on opening a notebook, "Write on the page. Tap the active pen again for its settings." */
    WriteHint("writeHint"),

    /** Flow 3: on a base's table, "Tap a cell to change the property in the note itself". */
    BaseCellEdit("baseCellEdit"),

    /** Live math (owner, 2026-11-27): the first sum ending in "=" written while live math is off. A toast, not a bubble. */
    LiveMathOff("liveMathOff"),
}

/** One app open: at most one tip shows in it. The app frame starts a new one each time the app comes to the front. */
class TipSession {
    var used: Boolean = false
        private set

    fun use() {
        used = true
    }

    fun newOpen() {
        used = false
    }

    companion object {
        /** The app's session; [org.inkstead.app.sync.AppSync] starts a new one in front. */
        val app = TipSession()
    }
}

/**
 * The contextual tips (flow 11): one at a time, the first time you meet a feature, at most one
 * each time you open the app, and never again once seen. Settings › General turns them off
 * ("Show tips", on by default) and brings the seen ones back ("Reset tips"). Both stay on this
 * device; [read] and [write] are its settings.
 */
class Tips(
    private val read: (String) -> String?,
    private val write: (String, String) -> Unit,
    private val session: TipSession = TipSession.app,
    private val clock: () -> Long = System::currentTimeMillis,
) {
    var on: Boolean by mutableStateOf(read(KEY_ON) != "false")
        private set

    var seen: Set<TipId> by mutableStateOf(parse(read(KEY_SEEN)))
        private set

    /** When each tip was seen, for Settings' "Tips you have seen"; tips seen before this was kept have none. */
    var seenAt: Map<TipId, Long> by mutableStateOf(parseTimes(read(KEY_SEEN_AT)))
        private set

    /**
     * "Tips you have seen" (flow 11, Tips A4): the seen tips, the latest first; those without a
     * time come last, in the order of [TipId].
     */
    val seenList: List<SeenTip>
        get() = TipId.entries.filter { it in seen }
            .map { SeenTip(it, seenAt[it]) }
            .sortedWith(compareByDescending<SeenTip> { it.atMs ?: Long.MIN_VALUE })

    /** The tip on screen, if any. */
    var showing: TipId? by mutableStateOf(null)
        private set

    fun updateOn(value: Boolean) {
        on = value
        write(KEY_ON, value.toString())
        if (!value) showing = null
    }

    fun canShow(id: TipId): Boolean = on && id !in seen && !session.used && showing == null

    /** Shows [id] when the rules let it; from then on it counts as seen. True when it shows. */
    fun offer(id: TipId): Boolean {
        if (!canShow(id)) return false
        session.use()
        markSeen(id)
        showing = id
        return true
    }

    /**
     * A tip that shows as a toast, not a bubble (live math's "Turn on live math?"): true the one time it may show on this
     * device, which then counts it as seen. Not with tips off.
     */
    fun once(id: TipId): Boolean {
        if (!on || id in seen) return false
        markSeen(id)
        return true
    }

    /** "Got it", the close button, or the tip's action done. */
    fun dismiss() {
        showing = null
    }

    /** "Turn off tips" in the bubble. */
    fun turnOff() = updateOn(false)

    /** Settings › General › Reset tips: the seen tips come back, one at a time. */
    fun reset() {
        seen = emptySet()
        seenAt = emptyMap()
        write(KEY_SEEN, "")
        write(KEY_SEEN_AT, "")
        session.newOpen()
    }

    private fun markSeen(id: TipId) {
        seen = seen + id
        seenAt = seenAt + (id to clock())
        write(KEY_SEEN, seen.joinToString(",") { it.stored })
        write(KEY_SEEN_AT, seenAt.entries.joinToString(",") { "${it.key.stored}:${it.value}" })
    }

    companion object {
        const val KEY_ON = "ui.tips"
        const val KEY_SEEN = "ui.tips.seen"
        const val KEY_SEEN_AT = "ui.tips.seenAt"

        fun parse(value: String?): Set<TipId> =
            value.orEmpty().split(',').mapNotNull { s -> TipId.entries.firstOrNull { it.stored == s.trim() } }.toSet()

        /** "twoFingerUndo:1730000000000,lassoDrag:…"; anything else is left out. */
        fun parseTimes(value: String?): Map<TipId, Long> =
            value.orEmpty().split(',').mapNotNull { part ->
                val id = TipId.entries.firstOrNull { it.stored == part.substringBefore(':').trim() } ?: return@mapNotNull null
                val at = part.substringAfter(':', "").trim().toLongOrNull() ?: return@mapNotNull null
                id to at
            }.toMap()
    }
}

/** A tip in "Tips you have seen" and when it was seen (null when not known). */
data class SeenTip(val id: TipId, val atMs: Long?)

/** When a tip was seen, as the list says it: today, yesterday, or the date. */
enum class SeenDay { Today, Yesterday, Earlier }

object SeenWhen {
    fun day(atMs: Long, nowMs: Long, zone: java.time.ZoneId): SeenDay {
        val at = java.time.Instant.ofEpochMilli(atMs).atZone(zone).toLocalDate()
        val today = java.time.Instant.ofEpochMilli(nowMs).atZone(zone).toLocalDate()
        return when (at) {
            today -> SeenDay.Today
            today.minusDays(1) -> SeenDay.Yesterday
            else -> SeenDay.Earlier
        }
    }
}
