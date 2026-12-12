// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.planner.PlannerBuilderDialog

/** What the library's New menu can make besides notebooks, notes and folders (PAG-21, PAG-22). */
enum class NewCanvasKind { Whiteboard, Planner }

/** Whether the planner builder is open. Lives in the library screen. */
class NewCanvasState(val lumenWhiteboard: Boolean = false) {
    var plannerOpen by mutableStateOf(false)
}

@Composable
fun rememberNewCanvas(): NewCanvasState {
    val lumen = LocalAppSettings.current?.lumen?.whiteboard == true
    return remember(lumen) { NewCanvasState(lumen) }
}

// Move this default into the core's make_whiteboard once Lumen is the default.
// Creation only, before opening the page. Setting notebook metadata adds no stroke undo step.
internal fun initializeWhiteboard(lumen: Boolean, pageId: String? = null, open: () -> InkNotebookHandle) {
    if (!lumen) return
    try {
        val notebook = open()
        val id = pageId ?: notebook.pages().firstOrNull()?.id ?: return
        notebook.setTemplate(id, "dotted")
    } catch (cancelled: kotlinx.coroutines.CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        // The board already exists. Let the caller open it with the core's blank paper.
    }
}

/** The two extra entries of the New menu. */
@Composable
fun NewCanvasMenuItems(onPick: (NewCanvasKind) -> Unit) {
    listOf(
        NewCanvasKind.Whiteboard to R.string.cv_whiteboard_default_title,
        NewCanvasKind.Planner to R.string.cv_kind_planner,
    ).forEach { (kind, label) ->
        DropdownMenuItem(
            text = { Text(stringResource(label)) },
            leadingIcon = { Icon(painterResource(R.drawable.ic_notebook), contentDescription = null) },
            onClick = { onPick(kind) },
            modifier = Modifier.testTag("new-${kind.name}"),
        )
    }
}

/**
 * Makes the picked kind in [folder]. A whiteboard is made at once with [whiteboardTitle]; the
 * planner first goes through the builder ([NewCanvasDialogs]). [create] runs the block on the
 * library and opens what it returns; it fails (and the library shows its error) when there is no
 * canvas support.
 */
fun NewCanvasState.pick(kind: NewCanvasKind, folder: String, whiteboardTitle: String, create: (InkLibraryHandle.() -> LibraryItem) -> Unit) {
    when (kind) {
        NewCanvasKind.Whiteboard -> create {
            val item = canvasLibrary().createWhiteboard(folder, whiteboardTitle)
            item.notebookId?.let { id -> initializeWhiteboard(lumenWhiteboard) { openNotebook(id) } }
            item
        }
        NewCanvasKind.Planner -> plannerOpen = true
    }
}

/** The planner builder, when it is open. */
@Composable
fun NewCanvasDialogs(state: NewCanvasState, folder: String, create: (InkLibraryHandle.() -> LibraryItem) -> Unit) {
    if (state.plannerOpen) {
        PlannerBuilderDialog(onDismiss = { state.plannerOpen = false }) { spec ->
            state.plannerOpen = false
            create { canvasLibrary().createPlanner(folder, spec) }
        }
    }
}

private fun InkLibraryHandle.canvasLibrary() =
    CanvasBridge.support.library(this) ?: error("No canvas support")
