// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.widget

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.os.Build
import android.service.quicksettings.TileService
import org.inkstead.app.R
import org.inkstead.app.capture.QuickCaptureActivity
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.inkdesign.InkQuickNoteTile

/**
 * The Quick Settings tile (ORG-14): one tap starts a capture of the default kind, also from the
 * lock screen, where the capture is write-only.
 */
class CaptureTileService : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        qsTile?.let { InkQuickNoteTile.apply(this, it, getString(R.string.kb_capture_tile), getString(R.string.app_name)) }
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    override fun onClick() {
        super.onClick()
        val kind = KnowledgeSettings.forApp(this)[KnowledgeSettings.CAPTURE_TYPE].takeIf { it == "notebook" || it == "note" } ?: "note"
        val intent = QuickCaptureActivity.intent(this, kind, "tile")
        if (Build.VERSION.SDK_INT >= 34) {
            val pending = PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            startActivityAndCollapse(pending)
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}
