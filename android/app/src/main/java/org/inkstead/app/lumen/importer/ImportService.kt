// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.importer

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.Looper
import org.inkstead.app.MainActivity
import org.inkstead.app.R
import org.inkstead.app.notify.PostNotification
import org.inkstead.app.ui.RunningImport

/** The library session owns the work. Never replay a partially written batch on process restart. */
class ImportService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var lastLine: String? = null

    override fun onBind(intent: Intent?) = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        handler.removeCallbacksAndMessages(null)
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, getString(R.string.imp_progress_label), NotificationManager.IMPORTANCE_LOW),
        )
        // Even a very short batch must promote the service. Permission controls drawer visibility only.
        try {
            startForeground(ID, notification(line()), ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } catch (_: IllegalStateException) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        update()
        return START_NOT_STICKY
    }

    private fun line(): String = when {
        RunningImport.stopping -> getString(R.string.lumen_import_stopping)
        RunningImport.needsDecision -> getString(R.string.imp_banner_needs_decision)
        else -> RunningImport.progress?.runningPercent?.let { getString(R.string.imp_banner_importing_percent, it) }
            ?: getString(R.string.imp_progress_reading)
    }

    private fun notification(line: String): Notification {
        val builder = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_import)
            .setContentTitle(getString(R.string.imp_progress_label))
            .setContentText(line)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(100, RunningImport.progress?.runningPercent ?: 0, RunningImport.progress?.runningPercent == null)
        if (Build.VERSION.SDK_INT >= 31) builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        val open = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
        builder.setContentIntent(PendingIntent.getActivity(this, ID, open, PendingIntent.FLAG_IMMUTABLE))
        return builder.build()
    }

    private fun update() {
        if (RunningImport.progress == null) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return
        }
        val line = line()
        if (lastLine != line && PostNotification.allowed(this)) {
            if (PostNotification.post(this, ID, notification(line))) lastLine = line
        }
        handler.postDelayed(::update, 500)
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        RunningImport.onStopImport?.invoke()
        stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "import-progress"
        private const val ID = 7312

        fun start(context: Context) {
            try {
                context.startForegroundService(Intent(context, ImportService::class.java))
            } catch (_: IllegalStateException) {
                // Android may reject a late launch. The in-app banner remains available.
            }
        }
    }
}
