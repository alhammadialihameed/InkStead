// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.notify

import android.Manifest
import android.app.Notification
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * Posts the app's notifications (reminders, the study timer) only where the person allowed them: on Android 13 and
 * later that is the notification permission, which they can take back at any time. A refusal is quiet; the reminder
 * stays in the app.
 */
object PostNotification {
    /** Whether the app may post notifications now. */
    fun allowed(context: Context): Boolean =
        Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    /** Posts [notification] as [id]; false when notifications aren't allowed or the system refused. */
    fun post(context: Context, id: Int, notification: Notification): Boolean {
        if (!allowed(context)) return false
        return try {
            NotificationManagerCompat.from(context).notify(id, notification)
            true
        } catch (e: SecurityException) {
            false
        }
    }
}
