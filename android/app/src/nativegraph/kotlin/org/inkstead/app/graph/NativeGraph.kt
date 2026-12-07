// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.graph

import org.inkstead.app.core.NativeLibrary
import org.inkstead.app.core.hidesTitle
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.core.InkLibrary
import org.inkstead.core.GraphNodeKind as FfiGraphNodeKind
import org.inkstead.core.GraphOptions as FfiGraphOptions

/**
 * [GraphApi] on top of the M9 UniFFI bindings. Only translates types. GraphBridge finds this
 * object by name; it is compiled only when the bindings carry the local graph (see
 * app/build.gradle.kts).
 */
object NativeGraph : GraphFactory {
    override fun forLibrary(library: InkLibraryHandle): GraphApi? = (library as? NativeLibrary)?.let { Native(it.lib) }

    private class Native(private val lib: InkLibrary) : GraphApi {
        override fun localGraph(path: String, options: GraphOptions): NoteGraph {
            val g = lib.localGraph(
                path,
                FfiGraphOptions(
                    depth = options.depth.toUInt(),
                    showMissing = options.showMissing,
                    tags = options.tags,
                    folders = options.folders,
                    maxNodes = 0u,
                    showDailyNotes = options.showDailyNotes,
                    showHandwritingPages = options.showHandwritingPages,
                    showPdfsAndFiles = options.showPdfsAndFiles,
                ),
            )
            return NoteGraph(
                nodes = g.nodes.map {
                    GraphNode(
                        path = it.path,
                        title = it.title,
                        kind = when (it.kind) {
                            FfiGraphNodeKind.NOTE -> GraphNodeKind.Note
                            FfiGraphNodeKind.NOTEBOOK -> GraphNodeKind.Notebook
                            FfiGraphNodeKind.FILE -> GraphNodeKind.File
                            FfiGraphNodeKind.MISSING -> GraphNodeKind.Missing
                        },
                        depth = it.depth.toInt(),
                        encrypted = it.encrypted,
                        locked = it.locked,
                        titleHidden = it.hidesTitle(),
                        links = it.links.toInt(),
                        x = it.x,
                        y = it.y,
                    )
                },
                edges = g.edges.map { GraphEdge(it.from.toInt(), it.to.toInt(), it.both) },
                tags = g.tags,
                folders = g.folders,
                truncated = g.truncated,
                hidden = g.hidden.toInt(),
            )
        }
    }
}
