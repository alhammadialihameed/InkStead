// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.workspace

import java.util.WeakHashMap
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.InkLibraryHandle

/** The core's workspace of an open library. */
interface WorkspaceSupport {
    /** The store of [library], or null when it is not one of this core's libraries. */
    fun store(library: InkLibraryHandle): WorkspaceStore?
}

/**
 * Loads NativeWorkspace by name (it only compiles against bindings with `workspace` and
 * `setWorkspace`). The stub core keeps the workspace in memory, one per library; a native core
 * without the API gets null, and the app keeps its tabs in memory for this run only.
 */
object WorkspaceBridge {
    internal const val NATIVE_CLASS = "org.inkstead.app.core.NativeWorkspace"

    val support: WorkspaceSupport? by lazy {
        load(NATIVE_CLASS) ?: if (CoreBridge.core.isNative) null else StubWorkspace
    }

    /** Where the tabs of [library] are kept; in memory when the core cannot keep them. */
    fun store(library: InkLibraryHandle): WorkspaceStore = support?.store(library) ?: MemoryWorkspaceStore()

    internal fun load(className: String): WorkspaceSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as WorkspaceSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}

/** The stub core's workspaces, in memory and per library, so a new activity finds its tabs. */
object StubWorkspace : WorkspaceSupport {
    private val stores = WeakHashMap<InkLibraryHandle, MemoryWorkspaceStore>()

    override fun store(library: InkLibraryHandle): WorkspaceStore = synchronized(stores) { stores.getOrPut(library) { MemoryWorkspaceStore() } }
}
