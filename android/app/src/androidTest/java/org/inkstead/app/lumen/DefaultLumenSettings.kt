// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import org.inkstead.app.ui.AppSettings

/** Require the fresh-install defaults before rendering, even on a debug launch with overrides. */
internal fun defaultLumenSettings(): AppSettings {
    val defaults = LumenFlags(read = { null }, write = { _, _ -> error("Read only") }, debugBuild = false)
    val settings = AppSettings.inMemory()
    for (area in LumenArea.entries) {
        check(defaults.isOn(area) && settings.lumen.isOn(area)) { "Lumen must be enabled by default for $area" }
    }
    return settings
}
