// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.display

import android.app.UiModeManager
import android.content.Context
import android.os.Build
import android.provider.Settings

/**
 * Whether the system asks for more contrast, for Increase contrast's "Follows the system" (owner-kept rows, flow 8; spec
 * 09 UI-22): Android 14's contrast level above standard, or the accessibility setting "High contrast text".
 */
object SystemContrast {
    fun high(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val level = runCatching { context.getSystemService(UiModeManager::class.java)?.contrast }.getOrNull() ?: 0f
            if (level > 0f) return true
        }
        // "High contrast text" (Settings › Accessibility): readable, not public as a constant.
        return runCatching { Settings.Secure.getInt(context.contentResolver, "high_text_contrast_enabled", 0) == 1 }.getOrDefault(false)
    }
}
