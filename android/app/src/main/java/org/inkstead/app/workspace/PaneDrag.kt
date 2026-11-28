// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.workspace

import android.content.ClipData
import android.content.ClipDescription
import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import android.view.View
import androidx.compose.foundation.draganddrop.dragAndDropSource
import androidx.compose.foundation.draganddrop.dragAndDropTarget
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draganddrop.DragAndDropEvent
import androidx.compose.ui.draganddrop.DragAndDropTarget
import androidx.compose.ui.draganddrop.DragAndDropTransferData
import androidx.compose.ui.draganddrop.mimeTypes
import androidx.compose.ui.draganddrop.toAndroidDragEvent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasImages
import org.inkstead.app.canvas.ImageLayout
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.CanvasScreenState
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkRect
import org.inkstead.app.library.LibraryPaths

/*
 * Dragging between the two sides of the workspace (M9): selected text from a note, a lasso
 * selection from a notebook page, an image embedded in a note (to other apps too), and images
 * (from other apps too). The clip carries
 * `application/x-inkstead-inkj` (the `.inkj` fragment) and `text/plain`; inside the app the drag
 * also carries a [PaneDragData] with the fragment's SVG.
 *
 * Drops: text on a page becomes a text box; a fragment on a page is pasted where it lands; an
 * image on a page becomes an image object. On a note, text goes in at the cursor, an image is
 * added to the note's folder and embedded, and a fragment is embedded as its SVG.
 */

/** The `.inkj` fragment of a lasso selection on the clip. */
const val INKJ_MIME = "application/x-inkstead-inkj"

/** True in a workspace pane while something else is on screen to drag to (split or floating). */
val LocalPaneDrag = staticCompositionLocalOf { false }

/** What a drag from a pane of this app carries besides its clip. */
sealed interface PaneDragData {
    data class Fragment(val fragment: String, val svg: String) : PaneDragData
}

/** A drag of plain text, also readable by other apps. */
fun textTransfer(text: String): DragAndDropTransferData =
    DragAndDropTransferData(ClipData.newPlainText("text", text), flags = View.DRAG_FLAG_GLOBAL)

/**
 * A drag of an image embedded in a note (M9): a copy of the file in the export cache, shared by
 * content URI, so other apps can read it as well as the other side of a split.
 */
fun imageTransfer(context: Context, file: File, mime: String): DragAndDropTransferData {
    val dir = File(context.cacheDir, "export/drag").apply { deleteRecursively(); mkdirs() }
    val copy = File(dir, file.name)
    file.copyTo(copy, overwrite = true)
    val uri = FileProvider.getUriForFile(context, context.packageName + ".files", copy)
    return DragAndDropTransferData(
        ClipData(ClipDescription(file.name, arrayOf(mime)), ClipData.Item(uri)),
        flags = View.DRAG_FLAG_GLOBAL or View.DRAG_FLAG_GLOBAL_URI_READ,
    )
}

/** A drag of a lasso selection: the fragment as `.inkj` and as text, and its SVG inside the app. */
fun fragmentTransfer(fragment: String, svg: String): DragAndDropTransferData =
    DragAndDropTransferData(
        ClipData(ClipDescription("org.inkstead.inkj", arrayOf(INKJ_MIME, ClipDescription.MIMETYPE_TEXT_PLAIN)), ClipData.Item(fragment)),
        localState = PaneDragData.Fragment(fragment, svg),
    )

/** What a drop brought, read from the clip. */
private class Dropped(val fragment: PaneDragData.Fragment?, val text: String?, val images: List<Uri>)

private fun DragAndDropEvent.accepts(): Boolean = acceptsTypes(mimeTypes())

private fun DragAndDropEvent.read(context: Context): Dropped {
    val event = toAndroidDragEvent()
    val clip = event.clipData
    val types = mimeTypes()
    val local = event.localState as? PaneDragData.Fragment
    if (INKJ_MIME in types) {
        val fragment = local ?: clip?.getItemAt(0)?.text?.toString()?.let { PaneDragData.Fragment(it, "") }
        return Dropped(fragment, null, emptyList())
    }
    if (types.any { it.startsWith("image/") }) {
        // Content from another app needs the drop's permission to read.
        context.findActivity()?.let { runCatching { it.requestDragAndDropPermissions(event) } }
        val uris = (0 until (clip?.itemCount ?: 0)).mapNotNull { clip?.getItemAt(it)?.uri }
        return Dropped(null, null, uris)
    }
    val text = clip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(context)?.toString()?.takeIf { it.isNotEmpty() }
    return Dropped(null, text, emptyList())
}

/** A target that remembers where it is on screen, to turn a drop into a local point. */
private class Target(val onDrop: (DragAndDropEvent, Offset) -> Boolean) : DragAndDropTarget {
    var origin = Offset.Zero

    override fun onDrop(event: DragAndDropEvent): Boolean = onDrop(event, event.toAndroidDragEvent().let { Offset(it.x, it.y) } - origin)
}

/**
 * Drops on a notebook page in [screen]: a fragment is pasted at the drop point, text becomes a
 * text box there, images become image objects.
 */
@Composable
fun Modifier.notebookDropTarget(screen: CanvasScreenState?, onFailed: () -> Unit = {}): Modifier {
    if (screen == null) return this
    val context = LocalContext.current
    val failed by rememberUpdatedState(onFailed)
    val target = remember(screen) {
        Target { event, local ->
            val x = screen.transform.toPageX(local.x)
            val y = screen.transform.toPageY(local.y)
            val dropped = event.read(context)
            val canvas = screen.canvas
            when {
                dropped.fragment != null -> canvas.paste(dropped.fragment.fragment, x, y).also { if (!it) failed() }
                dropped.text != null -> {
                    val box = canvas.addTextBox(x, y, dropped.text)
                    canvas.stopEditing()
                    box != null
                }
                dropped.images.isNotEmpty() -> {
                    val prefs = canvas.state.prefs
                    val prepared = dropped.images.mapNotNull { CanvasImages.prepare(context, it, prefs.imageOriginal, prefs.stripLocation) }
                    if (prepared.isEmpty()) failed()
                    val rects = ImageLayout.place(prepared.map { it.width to it.height }, screen.visibleRect(), canvas.editor.state.currentPage.width)
                    var dx = 0f
                    prepared.zip(rects).forEach { (img, r) ->
                        canvas.addImage(img.bytes, img.ext, InkRect(x + dx, y, r.width, r.height))
                        dx += r.width + 8f
                    }
                    prepared.isNotEmpty()
                }
                else -> false
            }
        }
    }
    return this
        .onGloballyPositioned { target.origin = it.positionInRoot() }
        .dragAndDropTarget(shouldStartDragAndDrop = { it.accepts() }, target = target)
}

/**
 * Drops on a note: text goes in at the cursor through [onInsert]; images are added to the note's
 * folder and embedded; a lasso fragment is embedded as an SVG picture of it.
 */
@Composable
fun Modifier.noteDropTarget(repository: InkRepository, notePath: String, onInsert: (String) -> Unit, onFailed: () -> Unit = {}): Modifier {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    val insert by rememberUpdatedState(onInsert)
    val failed by rememberUpdatedState(onFailed)
    val target = remember(notePath) {
        Target { event, _ ->
            val dropped = event.read(context)
            if (dropped.text != null) {
                insert(dropped.text)
                return@Target true
            }
            val folder = LibraryPaths.parentOf(notePath)
            val svg = dropped.fragment?.svg?.takeIf { it.isNotEmpty() }
            if (svg == null && dropped.images.isEmpty()) return@Target false
            scope.launch {
                val embeds = withContext(Dispatchers.IO) {
                    runCatching {
                        val dir = File(context.cacheDir, "drop").apply { deleteRecursively(); mkdirs() }
                        val files = if (svg != null) {
                            listOf(File(dir, uiResources.getString(R.string.ws_drop_handwriting_name) + ".svg").apply { writeText(svg) })
                        } else {
                            dropped.images.mapIndexed { i, uri -> copyToFile(context, uri, dir, i) }
                        }
                        files.map { f -> repository.library.importFile(f.path, folder) }
                            .map { "![[" + LibraryPaths.fileName(it.path) + "]]" }
                            .also { dir.deleteRecursively() }
                    }.getOrNull()
                }
                if (embeds.isNullOrEmpty()) failed() else {
                    repository.changed()
                    insert(embeds.joinToString("\n", prefix = "\n", postfix = "\n"))
                }
            }
            true
        }
    }
    return this
        .onGloballyPositioned { target.origin = it.positionInRoot() }
        .dragAndDropTarget(shouldStartDragAndDrop = { it.accepts() }, target = target)
}

/** Copies a picked or dropped image to [dir] under its own name. */
internal fun copyToFile(context: Context, uri: Uri, dir: File, i: Int): File {
    val resolver = context.contentResolver
    val name = runCatching {
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
    }.getOrNull() ?: run {
        val ext = android.webkit.MimeTypeMap.getSingleton().getExtensionFromMimeType(resolver.getType(uri).orEmpty()) ?: "png"
        "Image ${i + 1}.$ext"
    }
    val file = File(dir, name.replace('/', '_'))
    resolver.openInputStream(uri)?.use { input -> file.outputStream().use { input.copyTo(it) } } ?: error("No image at $uri")
    return file
}

/**
 * The handle on a lasso selection that drags it to the other side (long press, then drag).
 * Shown only while there is another side.
 */
@Composable
fun LassoDragHandle(screen: CanvasScreenState, modifier: Modifier = Modifier) {
    if (!LocalPaneDrag.current) return
    DragChip(modifier.dragAndDropSource { _ -> screen.canvas.copy()?.let { (fragment, svg) -> fragmentTransfer(fragment, svg) } }.testTag("wsDragLasso"))
}

/** The handle that drags the selected text of a note to the other side. */
@Composable
fun TextDragHandle(text: String, modifier: Modifier = Modifier) {
    if (!LocalPaneDrag.current || text.isEmpty()) return
    val current by rememberUpdatedState(text)
    DragChip(modifier.dragAndDropSource { _ -> textTransfer(current) }.testTag("wsDragText"))
}

/**
 * The handle that drags the image embedded at the caret out of a note (M9): to another app or to the
 * other side of a split, where a page makes it an image object and a note embeds a copy.
 */
@Composable
fun ImageDragHandle(file: File?, mime: String?, modifier: Modifier = Modifier) {
    if (file == null || mime == null) return
    val context = LocalContext.current
    val current by rememberUpdatedState(file to mime)
    DragChip(
        modifier.dragAndDropSource { _ -> runCatching { imageTransfer(context, current.first, current.second) }.getOrNull() }.testTag("wsDragImage"),
        label = R.string.ws_drag_image,
    )
}

@Composable
private fun DragChip(modifier: Modifier, label: Int = R.string.ws_drag) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(16.dp), color = ink.accentContainer, shadowElevation = 2.dp, modifier = modifier) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = Spacing.s3, vertical = 6.dp)) {
            Icon(painterResource(R.drawable.ic_kb_drag_handle), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(16.dp))
            Spacer(Modifier.width(4.dp))
            Text(stringResource(label), style = MaterialTheme.typography.labelLarge, color = ink.onAccentContainer)
        }
    }
}

/** Whether a drag of these types can be dropped on a pane. */
internal fun acceptsTypes(types: Set<String>): Boolean = INKJ_MIME in types || types.any { it.startsWith("text/") || it.startsWith("image/") }
