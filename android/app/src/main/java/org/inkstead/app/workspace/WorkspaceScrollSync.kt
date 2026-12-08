// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.workspace

import androidx.compose.runtime.Stable
import androidx.compose.runtime.compositionLocalOf
import java.util.concurrent.CopyOnWriteArrayList

/**
 * Coordinates synchronized scrolling ("Scroll together") between the leading and trailing split
 * panes in the workspace. A re-entry guard prevents pane B's applied scroll from echoing back to
 * pane A. Pure Kotlin so it is directly tested on the JVM.
 */
@Stable
class WorkspaceScrollCoordinator {
    data class ScrollEvent(
        val sourcePane: String,
        val deltaY: Float = 0f,
        val pageDelta: Int = 0,
    )

    @Volatile
    var enabled: Boolean = false

    private val listeners = CopyOnWriteArrayList<(ScrollEvent) -> Unit>()

    @Volatile
    private var dispatching = false

    fun subscribe(listener: (ScrollEvent) -> Unit): () -> Unit {
        listeners.add(listener)
        return { listeners.remove(listener) }
    }

    /** Publishes a scroll change from [sourcePane] to peer panes when [enabled] is true. */
    fun publish(sourcePane: String, deltaY: Float = 0f, pageDelta: Int = 0) {
        if (!enabled || dispatching) return
        if (deltaY == 0f && pageDelta == 0) return
        dispatching = true
        try {
            val event = ScrollEvent(sourcePane = sourcePane, deltaY = deltaY, pageDelta = pageDelta)
            for (listener in listeners) {
                listener(event)
            }
        } finally {
            dispatching = false
        }
    }
}

/** Active scroll-sync coordinator for panes inside [WorkspaceScreen]; null outside a workspace. */
val LocalWorkspaceScrollSync = compositionLocalOf<WorkspaceScrollCoordinator?> { null }
