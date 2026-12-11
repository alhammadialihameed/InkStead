// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.lumen.notebook.LumenTrayCore
import org.inkstead.app.lumen.notebook.LumenTrayDeviceClass
import org.inkstead.app.lumen.notebook.LumenTrayDock
import org.inkstead.app.lumen.notebook.LumenTrayStore
import org.inkstead.core.DeviceClass
import org.inkstead.core.InkLibrary
import org.inkstead.core.ToolbarPosition
import org.inkstead.core.toolbarSnap as ffiToolbarSnap
import org.inkstead.core.toolbarSnapDistance as ffiToolbarSnapDistance

/**
 * The Lumen pen tray's dock in the bindings (#1099) adapted to [LumenTrayCore]: the snap of a dropped tray and the
 * synced position per device class. Compiled only when the bindings have it; LumenTrayBridge loads it by name.
 */
object NativeTray : LumenTrayCore {
    override val snapDistance: Double by lazy { ffiToolbarSnapDistance() }

    override fun snap(
        dropX: Double,
        dropY: Double,
        areaWidth: Double,
        areaHeight: Double,
        trayWidth: Double,
        trayHeight: Double,
        snapDistance: Double,
    ): LumenTrayDock = ffiToolbarSnap(dropX, dropY, areaWidth, areaHeight, trayWidth, trayHeight, snapDistance).app()

    override fun store(library: InkLibraryHandle): LumenTrayStore? = (library as? NativeLibrary)?.lib?.let(::Store)

    private class Store(private val lib: InkLibrary) : LumenTrayStore {
        override fun position(deviceClass: LumenTrayDeviceClass): LumenTrayDock? =
            runCatching { lib.toolbarPosition(deviceClass.ffi()) }.getOrNull()?.app()

        override fun setPosition(deviceClass: LumenTrayDeviceClass, dock: LumenTrayDock) {
            lib.setToolbarPosition(deviceClass.ffi(), dock.ffi())
        }
    }

    private fun LumenTrayDeviceClass.ffi(): DeviceClass = when (this) {
        LumenTrayDeviceClass.Tablet -> DeviceClass.TABLET
        LumenTrayDeviceClass.Phone -> DeviceClass.PHONE
    }

    internal fun ToolbarPosition.app(): LumenTrayDock = when (this) {
        ToolbarPosition.Top -> LumenTrayDock.Top
        ToolbarPosition.Bottom -> LumenTrayDock.Bottom
        ToolbarPosition.Left -> LumenTrayDock.Left
        ToolbarPosition.Right -> LumenTrayDock.Right
        is ToolbarPosition.Floating -> LumenTrayDock.Floating(x, y)
    }

    internal fun LumenTrayDock.ffi(): ToolbarPosition = when (this) {
        LumenTrayDock.Top -> ToolbarPosition.Top
        LumenTrayDock.Bottom -> ToolbarPosition.Bottom
        LumenTrayDock.Left -> ToolbarPosition.Left
        LumenTrayDock.Right -> ToolbarPosition.Right
        is LumenTrayDock.Floating -> ToolbarPosition.Floating(x, y)
    }
}
