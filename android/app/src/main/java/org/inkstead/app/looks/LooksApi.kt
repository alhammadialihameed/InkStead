// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.looks

import java.util.WeakHashMap
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.StubLibrary
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem

/*
 * Folder colors and symbols, notebook covers and pinned items (M9), as in
 * docs/formats/library-format.md. The app's copy of the core's calls: NativeLooks maps them to the
 * bindings. No Android imports, so the logic is tested on the JVM.
 */

/** One built-in notebook cover, drawn by the core. */
data class BuiltinCover(
    /** Set it as `builtin:<id>`. */
    val id: String,
    /** English name; the app shows its own translation (see LooksPalette.coverLabel). */
    val name: String,
    /** Its main color, `#RRGGBB`. */
    val color: String,
)

/** The looks calls on one open library. Each returns the updated item; the core also sends a Tree change. */
interface LooksService {
    fun setFolderColor(path: String, color: String?): LibraryItem

    fun setFolderSymbol(path: String, symbol: String?): LibraryItem

    fun setPinned(path: String, pinned: Boolean): LibraryItem

    /** The pinned items, in the order they were pinned. */
    fun pinnedItems(): List<LibraryItem>

    /** `page`, `builtin:<id>`, or null for the default cover. */
    fun setNotebookCover(path: String, cover: String?): LibraryItem

    /** A PNG, JPEG or WebP picture (at most 8 MB) as the cover. */
    fun setNotebookCoverImage(path: String, bytes: ByteArray, ext: String): LibraryItem

    /**
     * The cover to draw (PNG, or the stored picture), [widthPx] wide for drawn covers. Null for the
     * default cover, an encrypted notebook, or a page or picture that has not arrived. Off the main
     * thread.
     */
    fun notebookCover(path: String, widthPx: Int): ByteArray?
}

/** The looks side of the core. */
interface LooksSupport {
    /** Palette names, `red` … `gray`. */
    fun folderColors(): List<String>

    /** Symbol names, `star` … `pencil`. */
    fun folderSymbols(): List<String>

    fun builtinCovers(): List<BuiltinCover>

    /** A built-in cover as PNG; empty for an unknown id. */
    fun builtinCoverPng(id: String, widthPx: Int): ByteArray

    /** The calls for [library], or null when it is not a library of this core. */
    fun service(library: InkLibraryHandle): LooksService?
}

/**
 * Picks the looks side of the core like EncryptionBridge does: the adapter in src/nativelooks when
 * it was compiled and the library loads, the in-memory stub with the stub core, and none when the
 * native core is older than M9 (the app then shows no colors, covers or pins).
 */
object LooksBridge {
    internal const val NATIVE_LOOKS_CLASS = "org.inkstead.app.core.NativeLooks"

    val support: LooksSupport? by lazy {
        load(NATIVE_LOOKS_CLASS) ?: if (CoreBridge.core.isNative) null else StubLooks()
    }

    internal fun load(className: String): LooksSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as LooksSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}

/** What the item menu offers for looks. */
enum class LooksMenuEntry { Pin, Unpin, ColorAndSymbol, Cover }

/** What a notebook's cover is, for the cover sheet's check mark. */
sealed interface CoverChoice {
    data object Plain : CoverChoice
    data object FirstPage : CoverChoice
    data class Builtin(val id: String) : CoverChoice
    data object Picture : CoverChoice
}

/** Pure helpers for the looks screens. */
object LooksText {
    const val PAGE = "page"
    const val BUILTIN_PREFIX = "builtin:"
    const val IMAGE_PREFIX = "image:"

    /** The longest side of a picked cover picture, in pixels. */
    const val PICTURE_MAX_PX = 1200

    /** JPEG quality of a picked cover picture, 0 to 100. */
    const val PICTURE_QUALITY = 85

    /** The width the cover sheet asks built-in covers in. */
    const val SHEET_COVER_PX = 240

    /**
     * The entries for [item], in menu order: Pin or Unpin on every item, Color and symbol on
     * folders, Cover on notebooks that are not encrypted. Empty when looks are not available.
     */
    fun menuEntries(item: LibraryItem, available: Boolean): List<LooksMenuEntry> {
        if (!available) return emptyList()
        return buildList {
            add(if (item.pinned) LooksMenuEntry.Unpin else LooksMenuEntry.Pin)
            if (item.kind == ItemKind.Folder) add(LooksMenuEntry.ColorAndSymbol)
            if (item.kind == ItemKind.Notebook && !item.encrypted) add(LooksMenuEntry.Cover)
        }
    }

    fun coverChoice(cover: String?): CoverChoice = when {
        cover.isNullOrEmpty() -> CoverChoice.Plain
        cover == PAGE -> CoverChoice.FirstPage
        cover.startsWith(BUILTIN_PREFIX) -> CoverChoice.Builtin(cover.removePrefix(BUILTIN_PREFIX))
        cover.startsWith(IMAGE_PREFIX) -> CoverChoice.Picture
        else -> CoverChoice.Plain
    }

    /** The built-in cover's id when [cover] is `builtin:<id>`. */
    fun builtinId(cover: String?): String? = (coverChoice(cover) as? CoverChoice.Builtin)?.id

    fun builtinCover(id: String): String = BUILTIN_PREFIX + id

    /** True when a tile draws the cover from the core instead of the plain look. */
    fun drawsCover(item: LibraryItem): Boolean =
        item.kind == ItemKind.Notebook && !item.encrypted && coverChoice(item.cover) != CoverChoice.Plain

    /** The key of a cached cover: a new cover or new ink on the first page loads it again. */
    fun coverKey(item: LibraryItem, widthPx: Int): String = "${item.path}\u0000${item.cover}\u0000${item.modifiedMs}\u0000$widthPx"

    /** The size a picture of [width] × [height] is scaled to so its longest side is at most [maxPx]. */
    fun scaledSize(width: Int, height: Int, maxPx: Int = PICTURE_MAX_PX): Pair<Int, Int> {
        if (width <= 0 || height <= 0) return 0 to 0
        val longest = maxOf(width, height)
        if (longest <= maxPx) return width to height
        val scale = maxPx.toDouble() / longest
        return maxOf(1, Math.round(width * scale).toInt()) to maxOf(1, Math.round(height * scale).toInt())
    }

    /** The largest power-of-two sample size that keeps the decoded picture at least [maxPx] on its longest side. */
    fun sampleSize(width: Int, height: Int, maxPx: Int = PICTURE_MAX_PX): Int {
        var sample = 1
        val longest = maxOf(width, height)
        while (longest / (sample * 2) >= maxPx) sample *= 2
        return sample
    }

    /** `#RRGGBB` as an opaque ARGB int; null when it is not one. */
    fun parseHex(hex: String?): Int? {
        val digits = hex?.removePrefix("#") ?: return null
        if (digits.length != 6) return null
        return digits.toIntOrNull(16)?.let { 0xFF000000.toInt() or it }
    }
}

/**
 * The stub core's looks: fields on the stub tree's nodes, so the sheets can be tried and tested
 * without a native core. Covers are plain colored pictures here; the stub draws no first page.
 */
class StubLooks : LooksSupport {
    private val services = WeakHashMap<InkLibraryHandle, LooksService>()

    override fun folderColors(): List<String> = COLORS

    override fun folderSymbols(): List<String> = SYMBOLS

    override fun builtinCovers(): List<BuiltinCover> = COVERS

    override fun builtinCoverPng(id: String, widthPx: Int): ByteArray = ByteArray(0)

    override fun service(library: InkLibraryHandle): LooksService? {
        val stub = library as? StubLibrary ?: return null
        return synchronized(this) { services.getOrPut(library) { StubService(stub) } }
    }

    private class StubService(private val library: StubLibrary) : LooksService {
        override fun setFolderColor(path: String, color: String?): LibraryItem = library.editLooks(path) { n ->
            require(n.kind == ItemKind.Folder) { "Only folders have a color." }
            require(color == null || color in COLORS) { "Unknown color $color" }
            n.color = color
        }

        override fun setFolderSymbol(path: String, symbol: String?): LibraryItem = library.editLooks(path) { n ->
            require(n.kind == ItemKind.Folder) { "Only folders have a symbol." }
            require(symbol == null || symbol in SYMBOLS) { "Unknown symbol $symbol" }
            n.symbol = symbol
        }

        override fun setPinned(path: String, pinned: Boolean): LibraryItem = library.setPinned(path, pinned)

        override fun pinnedItems(): List<LibraryItem> = library.pinnedItems()

        override fun setNotebookCover(path: String, cover: String?): LibraryItem = library.editLooks(path) { n ->
            require(n.kind == ItemKind.Notebook) { "Only notebooks have a cover." }
            require(!n.encrypted) { "An encrypted notebook has no cover." }
            val ok = cover == null || cover == LooksText.PAGE || COVERS.any { LooksText.builtinCover(it.id) == cover }
            require(ok) { "Unknown cover $cover" }
            n.cover = cover
        }

        override fun setNotebookCoverImage(path: String, bytes: ByteArray, ext: String): LibraryItem = library.editLooks(path) { n ->
            require(n.kind == ItemKind.Notebook) { "Only notebooks have a cover." }
            require(!n.encrypted) { "An encrypted notebook has no cover." }
            require(bytes.isNotEmpty() && bytes.size <= 8 * 1024 * 1024) { "This picture can't be used." }
            n.cover = "${LooksText.IMAGE_PREFIX}assets/cover.${ext.ifEmpty { "jpg" }}"
        }

        override fun notebookCover(path: String, widthPx: Int): ByteArray? = null
    }

    companion object {
        val COLORS = listOf("red", "orange", "yellow", "green", "teal", "blue", "purple", "pink", "brown", "gray")
        val SYMBOLS = listOf(
            "star", "heart", "book", "briefcase", "school", "science", "lightbulb", "music", "home", "globe", "calendar", "pencil",
        )
        val COVERS = listOf(
            BuiltinCover("navy-linen", "Navy linen", "#1F3A5F"),
            BuiltinCover("forest-linen", "Forest linen", "#2F5D46"),
            BuiltinCover("coral-dots", "Coral dots", "#E06A55"),
            BuiltinCover("sand-dots", "Sand dots", "#D8C3A0"),
            BuiltinCover("ocean-stripes", "Ocean stripes", "#2A6FA8"),
            BuiltinCover("plum-stripes", "Plum stripes", "#6B3F69"),
            BuiltinCover("slate-grid", "Slate grid", "#4A5560"),
            BuiltinCover("teal-waves", "Teal waves", "#2C8C88"),
            BuiltinCover("amber-sun", "Amber sun", "#E3A33B"),
            BuiltinCover("mint-blocks", "Mint blocks", "#8CC7AE"),
            BuiltinCover("ink-marble", "Ink marble", "#22252B"),
            BuiltinCover("kraft", "Kraft", "#B88A5A"),
        )
    }
}
