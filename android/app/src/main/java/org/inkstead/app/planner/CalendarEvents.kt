// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.planner

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract

/**
 * Reads appointments from the system calendars for a planner page (PAG-22, Q-PAG-13). Read only:
 * nothing is written back, and nothing read here is stored in the notebook unless the user puts
 * an event on the page. Which calendars to show is a per-device choice.
 */
object CalendarEvents {
    data class Calendar(val id: Long, val name: String, val color: Int)

    fun hasPermission(context: Context): Boolean =
        context.checkSelfPermission(Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED

    fun calendars(context: Context): List<Calendar> {
        if (!hasPermission(context)) return emptyList()
        val out = ArrayList<Calendar>()
        runCatching {
            context.contentResolver.query(
                CalendarContract.Calendars.CONTENT_URI,
                arrayOf(CalendarContract.Calendars._ID, CalendarContract.Calendars.CALENDAR_DISPLAY_NAME, CalendarContract.Calendars.CALENDAR_COLOR),
                "${CalendarContract.Calendars.VISIBLE} = 1", null, null,
            )?.use { c ->
                while (c.moveToNext()) out += Calendar(c.getLong(0), c.getString(1).orEmpty(), c.getInt(2))
            }
        }
        return out
    }

    /** Events overlapping [fromMs] to [toMs], from [calendarIds] (all visible calendars when empty). */
    fun events(context: Context, fromMs: Long, toMs: Long, calendarIds: Set<Long> = emptySet()): List<PlannerEvent> {
        if (!hasPermission(context)) return emptyList()
        val uri = CalendarContract.Instances.CONTENT_URI.buildUpon().also {
            ContentUris.appendId(it, fromMs)
            ContentUris.appendId(it, toMs)
        }.build()
        val out = ArrayList<PlannerEvent>()
        runCatching {
            context.contentResolver.query(
                uri,
                arrayOf(
                    CalendarContract.Instances.EVENT_ID,
                    CalendarContract.Instances.TITLE,
                    CalendarContract.Instances.BEGIN,
                    CalendarContract.Instances.END,
                    CalendarContract.Instances.ALL_DAY,
                    CalendarContract.Instances.DISPLAY_COLOR,
                    CalendarContract.Instances.CALENDAR_ID,
                ),
                null, null, "${CalendarContract.Instances.BEGIN} ASC",
            )?.use { c ->
                while (c.moveToNext()) {
                    if (calendarIds.isNotEmpty() && c.getLong(6) !in calendarIds) continue
                    val allDay = c.getInt(4) == 1
                    // All-day events are stored as UTC midnights; they belong to the local dates.
                    val start = if (allDay) localMidnight(c.getLong(2)) else c.getLong(2)
                    val end = if (allDay) localMidnight(c.getLong(3)) else c.getLong(3)
                    out += PlannerEvent(c.getLong(0), c.getString(1).orEmpty(), start, end, allDay, c.getInt(5))
                }
            }
        }
        return out
    }

    private fun localMidnight(utcMs: Long): Long {
        val date = java.time.Instant.ofEpochMilli(utcMs).atZone(java.time.ZoneOffset.UTC).toLocalDate()
        return date.atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
    }
}
