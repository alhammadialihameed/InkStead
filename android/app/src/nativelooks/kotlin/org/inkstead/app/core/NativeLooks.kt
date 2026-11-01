// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SyncErrors
import org.inkstead.app.looks.BuiltinCover
import org.inkstead.app.looks.LooksService
import org.inkstead.app.looks.LooksSupport
import org.inkstead.core.InkLibrary
import org.inkstead.core.InksteadException
import org.inkstead.core.builtinCoverPng as ffiBuiltinCoverPng
import org.inkstead.core.builtinCovers as ffiBuiltinCovers
import org.inkstead.core.folderColors as ffiFolderColors
import org.inkstead.core.folderSymbols as ffiFolderSymbols
import org.inkstead.core.LibraryItem as FfiLibraryItem

/**
 * The M9 looks API of the bindings (folder colors and symbols, notebook covers, pins) adapted to
 * [LooksSupport]. Compiled only when the bindings have it; LooksBridge loads it by name.
 */
object NativeLooks : LooksSupport {
    override fun folderColors(): List<String> = ffiFolderColors()

    override fun folderSymbols(): List<String> = ffiFolderSymbols()

    override fun builtinCovers(): List<BuiltinCover> = ffiBuiltinCovers().map { BuiltinCover(it.id, it.name, it.color) }

    override fun builtinCoverPng(id: String, widthPx: Int): ByteArray = ffiBuiltinCoverPng(id, widthPx.coerceIn(64, 2048).toUInt())

    override fun service(library: InkLibraryHandle): LooksService? =
        (library as? NativeLibrary)?.lib?.let { NativeLooksService(it) }
}

/** The core's looks on a library item; NativeCore maps items with them. */
internal fun FfiLibraryItem.withLooks(item: LibraryItem): LibraryItem =
    item.copy(color = color, symbol = symbol, cover = cover, pinned = pinned)

private class NativeLooksService(private val lib: InkLibrary) : LooksService {
    override fun setFolderColor(path: String, color: String?): LibraryItem = mapped { lib.setFolderColor(path, color).toApp() }

    override fun setFolderSymbol(path: String, symbol: String?): LibraryItem = mapped { lib.setFolderSymbol(path, symbol).toApp() }

    override fun setPinned(path: String, pinned: Boolean): LibraryItem = mapped { lib.setPinned(path, pinned).toApp() }

    override fun pinnedItems(): List<LibraryItem> = mapped { lib.pinnedItems().map { it.toApp() } }

    override fun setNotebookCover(path: String, cover: String?): LibraryItem = mapped { lib.setNotebookCover(path, cover).toApp() }

    override fun setNotebookCoverImage(path: String, bytes: ByteArray, ext: String): LibraryItem =
        mapped { lib.setNotebookCoverImage(path, bytes, ext).toApp() }

    override fun notebookCover(path: String, widthPx: Int): ByteArray? =
        lib.notebookCover(path, widthPx.coerceIn(64, 2048).toUInt())
}

private inline fun <T> mapped(block: () -> T): T =
    try {
        block()
    } catch (e: InksteadException) {
        throw IllegalStateException(SyncErrors.clean(e.message), e)
    }
