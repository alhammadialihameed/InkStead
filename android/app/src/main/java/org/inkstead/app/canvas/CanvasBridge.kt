// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.CanvasGeometry
import org.inkstead.app.ink.CanvasLibrary
import org.inkstead.app.ink.CanvasNotebook
import org.inkstead.app.ink.CanvasPage
import org.inkstead.app.ink.CanvasSupport
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.StubCanvas

/**
 * Picks the canvas side of the core, like CoreBridge does for the core: the adapter in
 * src/nativecanvas when it was compiled (the bindings have the M4 API) and the library loads,
 * otherwise the stub. Each handle goes to the one that knows it, so a stub notebook keeps working
 * next to a native build, and an M1-only native core simply has no canvas (null).
 */
object CanvasBridge {
    internal const val NATIVE_CANVAS_CLASS = "org.inkstead.app.core.NativeCanvas"

    val native: CanvasSupport? by lazy { load(NATIVE_CANVAS_CLASS) }

    val support: CanvasSupport by lazy { combined(native) }

    internal fun load(className: String): CanvasSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as CanvasSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }

    internal fun combined(native: CanvasSupport?): CanvasSupport = object : CanvasSupport {
        override val isNative: Boolean = native != null
        override val geometry: CanvasGeometry = native?.geometry ?: StubCanvas.geometry

        override fun page(handle: InkPageHandle): CanvasPage? = native?.page(handle) ?: StubCanvas.page(handle)
        override fun notebook(handle: InkNotebookHandle): CanvasNotebook? = native?.notebook(handle) ?: StubCanvas.notebook(handle)
        override fun library(handle: InkLibraryHandle): CanvasLibrary? = native?.library(handle) ?: StubCanvas.library(handle)
    }
}
