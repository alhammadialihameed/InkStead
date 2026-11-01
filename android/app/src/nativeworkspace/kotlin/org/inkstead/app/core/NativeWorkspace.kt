// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.workspace.Workspace
import org.inkstead.app.workspace.WorkspaceStore
import org.inkstead.app.workspace.WorkspaceSupport
import org.inkstead.app.workspace.WorkspaceTab
import org.inkstead.core.InkLibrary
import org.inkstead.core.Workspace as FfiWorkspace
import org.inkstead.core.WorkspaceTab as FfiWorkspaceTab

/**
 * The M9 workspace API of the bindings (`workspace`, `setWorkspace`) adapted to
 * [WorkspaceSupport]. Compiled only when the bindings have it; WorkspaceBridge loads it by name.
 */
object NativeWorkspace : WorkspaceSupport {
    override fun store(library: InkLibraryHandle): WorkspaceStore? =
        (library as? NativeLibrary)?.lib?.let { NativeWorkspaceStore(it) }
}

private class NativeWorkspaceStore(private val lib: InkLibrary) : WorkspaceStore {
    override fun load(): Workspace = lib.workspace().toApp()

    override fun save(workspace: Workspace): Workspace = lib.setWorkspace(workspace.toFfi()).toApp()
}

private fun FfiWorkspace.toApp() = Workspace(
    tabs = tabs.map { WorkspaceTab(it.path, it.page) },
    active = active.toInt(),
    split = split?.toInt(),
    splitRatio = splitRatio,
    pip = pip?.toInt(),
)

private fun Workspace.toFfi() = FfiWorkspace(
    tabs = tabs.map { FfiWorkspaceTab(it.path, it.page) },
    active = active.coerceAtLeast(0).toUInt(),
    split = split?.toUInt(),
    splitRatio = splitRatio,
    pip = pip?.toUInt(),
)
