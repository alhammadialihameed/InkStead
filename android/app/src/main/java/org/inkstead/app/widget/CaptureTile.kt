// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.widget

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import org.inkstead.app.capture.QuickCaptureActivity
import org.inkstead.app.knowledge.KnowledgeSettings

/**
 * The Quick Settings tile (ORG-14): one tap starts a capture of the default kind, also from the
 * lock screen, where the capture is write-only.
 */
class CaptureTileService : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        qsTile?.let {
            it.state = Tile.STATE_INACTIVE
            it.updateTile()
        }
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
