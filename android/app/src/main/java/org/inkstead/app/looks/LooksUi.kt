// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.looks

import org.inkstead.app.design.onSwatch
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.LruCache
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import java.io.ByteArrayOutputStream
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.EncryptionSheet
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/** The sheet the looks actions show. */
sealed interface LooksSheet {
    val item: LibraryItem

    data class ColorAndSymbol(override val item: LibraryItem) : LooksSheet
    data class Cover(override val item: LibraryItem) : LooksSheet
}

/**
 * The looks calls of the app frame, in a scope that outlives the item menus (pinning moves an item
 * to the top, so the tile that started it is recomposed elsewhere).
 */
@Stable
class LooksActions(
    val support: LooksSupport,
    private val repository: InkRepository,
    private val scope: CoroutineScope,
    private val context: Context,
) {
    var sheet by mutableStateOf<LooksSheet?>(null)
        private set

    /** The app frame's snackbars, for "“Physics lab” unpinned · Undo" (flow 1, `f1_unpinned`); set by the frame. */
    var snackbar: androidx.compose.material3.SnackbarHostState? = null

    /** The main color of each built-in cover, for list rows. */
    val coverColors: Map<String, Int> by lazy {
        runCatching { support.builtinCovers() }.getOrDefault(emptyList())
            .mapNotNull { c -> LooksText.parseHex(c.color)?.let { c.id to it } }
            .toMap()
    }

    val builtinCovers: List<BuiltinCover> by lazy { runCatching { support.builtinCovers() }.getOrDefault(emptyList()) }

    /** The calls on the open library; null before it is open (the getter would open it here). */
    fun service(): LooksService? = if (repository.ready) runCatching { support.service(repository.library) }.getOrNull() else null

    fun openColorAndSymbol(item: LibraryItem) {
        sheet = LooksSheet.ColorAndSymbol(item)
    }

    fun openCover(item: LibraryItem) {
        sheet = LooksSheet.Cover(item)
    }

    fun dismiss() {
        sheet = null
    }

    fun togglePin(item: LibraryItem) = run(item, onDone = { if (item.pinned) unpinned(item) }) { setPinned(item.path, !item.pinned) }

    /** Says the item was unpinned, with Undo, which pins it again. */
    private fun unpinned(item: LibraryItem) {
        val host = snackbar ?: return
        scope.launch {
            val result = host.showSnackbar(
                context.getString(R.string.looks_unpinned_toast, if (item.titleHidden) context.getString(R.string.applock_locked_notebook) else item.name),
                actionLabel = context.getString(R.string.undo),
                // Ali 2026-11-26: Undo after trash, unpin or move stays 10 s (Long).
                duration = androidx.compose.material3.SnackbarDuration.Long,
            )
            if (result == androidx.compose.material3.SnackbarResult.ActionPerformed) run(item) { setPinned(item.path, true) }
        }
    }

    fun setColor(item: LibraryItem, color: String?) = run(item) { setFolderColor(item.path, color) }

    fun setSymbol(item: LibraryItem, symbol: String?) = run(item) { setFolderSymbol(item.path, symbol) }

    fun setCover(item: LibraryItem, cover: String?) = run(item) { setNotebookCover(item.path, cover) }

    /** Scales the picked picture down, then makes it the cover; says so when it can't be used. */
    fun setPicture(item: LibraryItem, uri: Uri) {
        scope.launch {
            val bytes = withContext(Dispatchers.IO) { runCatching { CoverPictures.prepare(context, uri) }.getOrNull() }
            if (bytes == null) {
                pictureFailed()
                return@launch
            }
            run(item, onError = ::pictureFailed) { setNotebookCoverImage(item.path, bytes, "jpg") }
        }
    }

    private fun pictureFailed() {
        Toast.makeText(context, R.string.looks_picture_failed, Toast.LENGTH_LONG).show()
    }

    private fun run(item: LibraryItem, onError: () -> Unit = ::failed, onDone: () -> Unit = {}, block: LooksService.() -> LibraryItem) {
        scope.launch {
            val updated = withContext(Dispatchers.IO) { runCatching { service()?.block() } }
            updated
                .onSuccess { new ->
                    if (new == null) return@onSuccess
                    // The sheet shows the item as it is now.
                    sheet = when (val s = sheet) {
                        is LooksSheet.ColorAndSymbol -> if (s.item.path == item.path) s.copy(item = new) else s
                        is LooksSheet.Cover -> if (s.item.path == item.path) s.copy(item = new) else s
                        null -> null
                    }
                    repository.changed()
                    onDone()
                }
                .onFailure {
                    android.util.Log.w("Inkstead", "Looks change on '${item.path}' failed", it)
                    onError()
                }
        }
    }

    private fun failed() {
        Toast.makeText(context, R.string.toast_action_failed, Toast.LENGTH_SHORT).show()
    }
}

/** The looks actions of the app frame; null when this build has no folder looks. */
val LocalLooks = staticCompositionLocalOf<LooksActions?> { null }

/** Makes the looks actions for the app frame; null without the core API. */
@Composable
fun rememberLooks(repository: InkRepository, scope: CoroutineScope): LooksActions? {
    val context = LocalContext.current.applicationContext
    return remember(repository) { LooksBridge.support?.let { LooksActions(it, repository, scope, context) } }
}

/** True when the app shows its dark colors. */
@Composable
fun inkIsDark(): Boolean = LocalInkColors.current.surface.luminance() < 0.5f

/** The folder's color in this theme, or null for none. */
@Composable
fun folderTint(item: LibraryItem): Color? =
    if (item.kind == ItemKind.Folder) LooksPalette.color(item.color, inkIsDark()) else null

/** The tile color and border of a folder tile: the color at about 15 % over [base], or null for none. */
@Composable
fun folderTileColors(item: LibraryItem, base: Color): Pair<Color, Color>? {
    val tint = folderTint(item) ?: return null
    return tint.copy(alpha = LooksPalette.TILE_TINT_ALPHA).compositeOver(base) to tint
}

/**
 * The folder art of a grid tile and of the sheet's preview: the folder in its color with the
 * symbol over it in black or white, whichever reads on the color. Without a color or symbol, the plain folder icon as before.
 */
@Composable
fun FolderArt(color: String?, symbol: String?, size: Dp = 40.dp, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val tint = LooksPalette.color(color, inkIsDark())
    val symbolIcon = LooksPalette.symbolIcon(symbol)
    if (tint == null && symbolIcon == null) {
        Icon(painterResource(R.drawable.ic_folder), contentDescription = null, tint = ink.accent, modifier = modifier.size(size))
        return
    }
    val body = tint ?: ink.accent
    val onBody = if (tint == null) ink.onAccent else onSwatch(tint)
    Box(contentAlignment = Alignment.Center, modifier = modifier.size(size * 1.4f)) {
        Icon(painterResource(R.drawable.ic_folder_filled), contentDescription = null, tint = body, modifier = Modifier.fillMaxSize())
        if (symbolIcon != null) {
            // The folder's body sits a little below the middle of the glyph.
            Icon(
                painterResource(symbolIcon),
                contentDescription = null,
                tint = onBody,
                modifier = Modifier.offset(y = size * 0.08f).size(size * 0.58f).testTag("folderSymbol"),
            )
        }
    }
}

/**
 * The icon of an item in small places (list rows, the sidebar, Move to…): a folder's symbol or
 * folder icon in its color, a notebook in its built-in cover's color, else [defaultIcon] in
 * [defaultTint].
 */
@Composable
fun smallIconFor(item: LibraryItem, defaultIcon: Int, defaultTint: Color): Pair<Int, Color> {
    if (item.kind == ItemKind.Folder) {
        val icon = LooksPalette.smallFolderIcon(item.symbol)
        return icon to (folderTint(item) ?: defaultTint)
    }
    if (item.kind == ItemKind.Notebook && !item.encrypted) {
        val id = LooksText.builtinId(item.cover)
        val color = id?.let { LocalLooks.current?.coverColors?.get(it) }
        if (color != null) return defaultIcon to Color(color)
    }
    return defaultIcon to defaultTint
}

/** The small pin in a circle at the top leading corner of a pinned tile. */
@Composable
fun PinBadge(modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.looks_pinned)
    Surface(
        color = ink.surfaceRaised,
        shape = CircleShape,
        border = BorderStroke(1.dp, ink.outline),
        modifier = modifier
            .size(24.dp)
            .semantics { contentDescription = label }
            .testTag("pinBadge"),
    ) {
        Box(contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.ic_pin_filled), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(14.dp))
        }
    }
}

/** The pin after the name of a pinned item in a list row. */
@Composable
fun PinMark(modifier: Modifier = Modifier) {
    Icon(
        painterResource(R.drawable.ic_pin_filled),
        contentDescription = stringResource(R.string.looks_pinned),
        tint = LocalInkColors.current.onSurfaceMuted,
        modifier = modifier.size(14.dp).testTag("pinMark"),
    )
}

/** Covers in memory, by path, cover, modified time and width; drawn once, shown many times. */
internal object CoverCache {
    private val memory = object : LruCache<String, Bitmap>(16 shl 20) {
        override fun sizeOf(key: String, value: Bitmap): Int = value.byteCount
    }

    fun get(key: String): Bitmap? = memory.get(key)

    fun put(key: String, bitmap: Bitmap) {
        memory.put(key, bitmap)
    }
}

/** A tile width in pixels, rounded up so close sizes share one cached cover. */
private fun coverWidth(px: Int): Int = ((px * 2 + 63) / 64 * 64).coerceIn(128, 1024)

/**
 * A notebook tile's cover from the core, filling the tile (scaled to fill, clipped). [fallback]
 * shows for the default cover, while it loads, and when there is none (an encrypted notebook or a
 * page not here yet).
 */
@Composable
fun NotebookCover(item: LibraryItem, fallback: @Composable () -> Unit) {
    val looks = LocalLooks.current
    if (looks == null || !LooksText.drawsCover(item)) {
        fallback()
        return
    }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val width = coverWidth(constraints.maxWidth.takeIf { it > 0 && it < Int.MAX_VALUE } ?: 300)
        val key = LooksText.coverKey(item, width)
        var bitmap by remember(key) { mutableStateOf(CoverCache.get(key)) }
        LaunchedEffect(key) {
            if (bitmap == null) {
                bitmap = withContext(Dispatchers.IO) {
                    runCatching {
                        looks.service()?.notebookCover(item.path, width)?.let { bytes -> decode(bytes, width) }
                    }.getOrNull()
                }?.also { CoverCache.put(key, it) }
            }
        }
        val b = bitmap
        if (b == null) {
            fallback()
        } else {
            Image(
                b.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize().testTag("notebookCover"),
            )
        }
    }
}

/** Decodes a cover, sampled down when a stored picture is much wider than needed. */
private fun decode(bytes: ByteArray, widthPx: Int): Bitmap? {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
    var sample = 1
    while (bounds.outWidth / (sample * 2) >= widthPx) sample *= 2
    return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
}

/** Picked pictures as covers: at most 1200 px on the long side, JPEG at quality 85. */
internal object CoverPictures {
    fun prepare(context: Context, uri: Uri): ByteArray? {
        val resolver = context.contentResolver
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        val sample = LooksText.sampleSize(bounds.outWidth, bounds.outHeight)
        val decoded = resolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
        } ?: return null
        val (w, h) = LooksText.scaledSize(decoded.width, decoded.height)
        val scaled = if (w == decoded.width && h == decoded.height) decoded else Bitmap.createScaledBitmap(decoded, w, h, true)
        val out = ByteArrayOutputStream()
        scaled.compress(Bitmap.CompressFormat.JPEG, LooksText.PICTURE_QUALITY, out)
        return out.toByteArray()
    }
}

/** Pin or Unpin, Color and symbol…, Cover… in an item menu. */
@Composable
fun LooksMenuItems(item: LibraryItem, onDismiss: () -> Unit) {
    val looks = LocalLooks.current ?: return
    LooksText.menuEntries(item, available = true).forEach { entry ->
        val (label, icon, tag) = when (entry) {
            LooksMenuEntry.Pin -> Triple(R.string.looks_pin, R.drawable.ic_pin_filled, "menuPin")
            LooksMenuEntry.Unpin -> Triple(R.string.looks_unpin, R.drawable.ic_pin_filled, "menuUnpin")
            LooksMenuEntry.ColorAndSymbol -> Triple(R.string.looks_color_symbol_action, R.drawable.ic_palette, "menuColorSymbol")
            LooksMenuEntry.Cover -> Triple(R.string.looks_cover_action, R.drawable.ic_image, "menuCover")
        }
        DropdownMenuItem(
            text = { Text(stringResource(label)) },
            leadingIcon = { Icon(painterResource(icon), contentDescription = null, modifier = Modifier.size(20.dp)) },
            onClick = {
                onDismiss()
                when (entry) {
                    LooksMenuEntry.Pin, LooksMenuEntry.Unpin -> looks.togglePin(item)
                    LooksMenuEntry.ColorAndSymbol -> looks.openColorAndSymbol(item)
                    LooksMenuEntry.Cover -> looks.openCover(item)
                }
            },
            modifier = Modifier.testTag(tag),
        )
    }
}

/** The sheets of the looks actions, shown over the app frame. */
@Composable
fun LooksDialogs(actions: LooksActions) {
    when (val sheet = actions.sheet) {
        null -> Unit
        is LooksSheet.ColorAndSymbol -> ColorSymbolSheet(actions, sheet.item)
        is LooksSheet.Cover -> CoverSheet(actions, sheet.item)
    }
}

@Composable
private fun SheetTitle(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.titleLarge,
        color = LocalInkColors.current.onSurface,
        modifier = Modifier.semantics { heading() },
    )
}

@Composable
private fun SheetSection(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.labelLarge,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier
            .padding(top = Spacing.s6, bottom = Spacing.s2)
            .semantics { heading() },
    )
}

@Composable
private fun DoneButton(onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Row(Modifier.fillMaxWidth().padding(top = Spacing.s6)) {
        Spacer(Modifier.weight(1f))
        InkButton(stringResource(R.string.looks_done), onClick, modifier = Modifier.testTag("looksDone"))
    }
}

/** "Color and symbol": a preview, the ten colors and the twelve symbols. Changes apply at once. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ColorSymbolSheet(actions: LooksActions, item: LibraryItem) {
    val ink = LocalInkColors.current
    val dark = inkIsDark()
    val colors = remember { runCatching { actions.support.folderColors() }.getOrDefault(LooksPalette.colorNames) }
        .filter { LooksPalette.color(it, dark) != null }
    val symbols = remember { runCatching { actions.support.folderSymbols() }.getOrDefault(LooksPalette.symbolNames) }
        .filter { LooksPalette.symbolIcon(it) != null }
    EncryptionSheet(onDismiss = actions::dismiss, tag = "colorSymbolSheet") {
        SheetTitle(stringResource(R.string.looks_color_symbol_title))
        // The preview: the folder as its tile shows it, with its name.
        val tile = folderTileColors(item, ink.surface)
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier.fillMaxWidth().padding(top = Spacing.s4),
        ) {
            Surface(
                color = tile?.first ?: ink.surface,
                shape = MaterialTheme.shapes.medium,
                border = BorderStroke(1.dp, tile?.second ?: ink.outline),
                modifier = Modifier.size(width = 96.dp, height = 96.dp).testTag("looksPreview"),
            ) {
                Box(contentAlignment = Alignment.Center) { FolderArt(item.color, item.symbol, size = 40.dp) }
            }
            Text(
                item.name,
                style = MaterialTheme.typography.titleSmall.copy(fontFamily = ReadingFont),
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = Spacing.s2),
            )
        }

        SheetSection(stringResource(R.string.looks_color))
        FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Swatch(color = null, label = stringResource(R.string.looks_none), selected = item.color == null, tag = "color-none") {
                actions.setColor(item, null)
            }
            colors.forEach { name ->
                Swatch(
                    color = LooksPalette.color(name, dark),
                    label = LooksPalette.colorLabel(name)?.let { stringResource(it) } ?: name,
                    selected = item.color == name,
                    tag = "color-$name",
                ) { actions.setColor(item, name) }
            }
        }

        SheetSection(stringResource(R.string.looks_symbol))
        FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            SymbolCell(icon = R.drawable.ic_none, label = stringResource(R.string.looks_none), selected = item.symbol == null, tag = "symbol-none") {
                actions.setSymbol(item, null)
            }
            symbols.forEach { name ->
                SymbolCell(
                    icon = LooksPalette.symbolIcon(name)!!,
                    label = LooksPalette.symbolLabel(name)?.let { stringResource(it) } ?: name,
                    selected = item.symbol == name,
                    tag = "symbol-$name",
                ) { actions.setSymbol(item, name) }
            }
        }
        DoneButton(actions::dismiss)
    }
}

/** A color circle; "None" is an outlined circle with a slash. The selected one has a ring and a check. */
@Composable
private fun Swatch(color: Color?, label: String, selected: Boolean, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(44.dp)
            .clip(CircleShape)
            .then(if (selected) Modifier.border(2.dp, ink.onSurface, CircleShape) else Modifier)
            .clickable(role = Role.RadioButton, onClickLabel = label, onClick = onClick)
            .semantics {
                contentDescription = label
                this.selected = selected
            }
            .testTag(tag),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(34.dp)
                .clip(CircleShape)
                .background(color ?: ink.surface)
                .then(if (color == null) Modifier.border(1.dp, ink.outlineStrong, CircleShape) else Modifier),
        ) {
            if (color == null) {
                Icon(painterResource(R.drawable.ic_none), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(22.dp))
            } else if (selected) {
                Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = onSwatch(color), modifier = Modifier.size(18.dp))
            }
        }
    }
}

/** A symbol in the grid; the selected one sits on the accent container. */
@Composable
private fun SymbolCell(icon: Int, label: String, selected: Boolean, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(48.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(if (selected) ink.accentContainer else ink.surfaceSunken)
            .then(if (selected) Modifier.border(2.dp, ink.accent, RoundedCornerShape(10.dp)) else Modifier)
            .clickable(role = Role.RadioButton, onClickLabel = label, onClick = onClick)
            .semantics {
                contentDescription = label
                this.selected = selected
            }
            .testTag(tag),
    ) {
        Icon(
            painterResource(icon),
            contentDescription = null,
            tint = if (selected) ink.onAccentContainer else ink.onSurface,
            modifier = Modifier.size(24.dp),
        )
    }
}

/**
 * "Cover": Plain color, First page, the built-in covers, and Choose a picture…. The current choice
 * has a check. Applies at once.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun CoverSheet(actions: LooksActions, item: LibraryItem) {
    val ink = LocalInkColors.current
    val choice = LooksText.coverChoice(item.cover)
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri: Uri? ->
        if (uri != null) actions.setPicture(item, uri)
    }
    EncryptionSheet(onDismiss = actions::dismiss, tag = "coverSheet") {
        SheetTitle(stringResource(R.string.looks_cover_title))
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier.padding(top = Spacing.s4),
        ) {
            CoverTile(stringResource(R.string.looks_plain_color), choice == CoverChoice.Plain, "cover-plain", { actions.setCover(item, null) }) {
                Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxSize().background(ink.surfaceRaised)) {
                    Icon(painterResource(R.drawable.ic_notebook), contentDescription = null, tint = ink.outlineStrong, modifier = Modifier.size(28.dp))
                }
            }
            CoverTile(stringResource(R.string.looks_first_page), choice == CoverChoice.FirstPage, "cover-page", { actions.setCover(item, LooksText.PAGE) }) {
                val pageIcon: @Composable () -> Unit = {
                    Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxSize().background(ink.page)) {
                        Icon(painterResource(R.drawable.ic_paper), contentDescription = null, tint = ink.outlineStrong, modifier = Modifier.size(28.dp))
                    }
                }
                // Before it is chosen, a page icon; after, the page itself.
                if (choice == CoverChoice.FirstPage) NotebookCover(item, pageIcon) else pageIcon()
            }
            if (choice == CoverChoice.Picture) {
                CoverTile(stringResource(R.string.looks_cover_title), true, "cover-picture", {}) {
                    NotebookCover(item) { Box(Modifier.fillMaxSize().background(ink.surfaceSunken)) }
                }
            }
        }
        SheetSection(stringResource(R.string.looks_covers))
        FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            actions.builtinCovers.forEach { cover ->
                val label = LooksPalette.coverLabel(cover.id)?.let { stringResource(it) } ?: cover.name
                val selected = choice == CoverChoice.Builtin(cover.id)
                CoverTile(label, selected, "cover-${cover.id}", { actions.setCover(item, LooksText.builtinCover(cover.id)) }) {
                    BuiltinCoverImage(actions, cover)
                }
            }
        }
        InkButton(stringResource(R.string.looks_choose_picture), { picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }, style = InkButtonStyle.Secondary, icon = painterResource(R.drawable.ic_image), modifier = Modifier.padding(top = Spacing.s4).testTag("coverPicture"))
        DoneButton(actions::dismiss)
    }
}

/** A 3:4 tile in the cover sheet with its name below; the current one has a ring and a check. */
@Composable
private fun CoverTile(label: String, selected: Boolean, tag: String, onClick: () -> Unit, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .width(84.dp)
            .clickable(role = Role.RadioButton, onClickLabel = label, onClick = onClick)
            .semantics(mergeDescendants = true) { this.selected = selected }
            .testTag(tag),
    ) {
        Box {
            Surface(
                shape = MaterialTheme.shapes.small,
                border = BorderStroke(if (selected) 2.dp else 1.dp, if (selected) ink.accent else ink.outline),
                modifier = Modifier.fillMaxWidth().aspectRatio(3f / 4f),
            ) { content() }
            if (selected) {
                Surface(
                    color = ink.accent,
                    shape = CircleShape,
                    modifier = Modifier.align(Alignment.TopEnd).padding(Spacing.s1).size(20.dp),
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(14.dp))
                    }
                }
            }
        }
        Text(
            label,
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            textAlign = TextAlign.Center,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = Spacing.s1),
        )
    }
}

/** A built-in cover drawn by the core, cached by id; its color until it loads. */
@Composable
private fun BuiltinCoverImage(actions: LooksActions, cover: BuiltinCover) {
    val key = "builtin\u0000${cover.id}\u0000${LooksText.SHEET_COVER_PX}"
    var bitmap by remember(key) { mutableStateOf(CoverCache.get(key)) }
    LaunchedEffect(key) {
        if (bitmap == null) {
            bitmap = withContext(Dispatchers.IO) {
                runCatching {
                    actions.support.builtinCoverPng(cover.id, LooksText.SHEET_COVER_PX).takeIf { it.isNotEmpty() }
                        ?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
                }.getOrNull()
            }?.also { CoverCache.put(key, it) }
        }
    }
    val b = bitmap
    if (b != null) {
        Image(b.asImageBitmap(), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
    } else {
        Box(Modifier.fillMaxSize().background(LooksText.parseHex(cover.color)?.let { Color(it) } ?: LocalInkColors.current.surfaceSunken))
    }
}
