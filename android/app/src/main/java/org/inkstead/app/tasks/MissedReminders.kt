// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.knowledge.Reminder

/**
 * Reminders that never rang (flow 9, Notify A2): due since the last time the app scheduled
 * them, while the tablet was off or the alarms were dropped, and not shown since. One of them
 * rings as usual; several become one "N missed reminders" summary with a row each.
 */
object MissedReminders {
    /** How long after its time a reminder still rings as usual instead of counting as missed. */
    const val GRACE_MS = 60_000L

    /**
     * The reminders due after [lastRunMs] and more than [GRACE_MS] before [nowMs] that are not in
     * [shown], oldest first. Nothing on the first run ([lastRunMs] 0): there was no schedule yet.
     */
    fun pick(reminders: List<Reminder>, lastRunMs: Long, nowMs: Long, shown: Set<String>): List<Reminder> {
        if (lastRunMs <= 0L) return emptyList()
        return reminders
            .filter { it.fireAtMs in lastRunMs until nowMs - GRACE_MS && it.id !in shown }
            .distinctBy { it.id }
            .sortedBy { it.fireAtMs }
    }

    /** How the missed ones are shown. */
    enum class Kind { None, One, Summary }

    fun kind(missed: List<Reminder>): Kind = when (missed.size) {
        0 -> Kind.None
        1 -> Kind.One
        else -> Kind.Summary
    }
}
