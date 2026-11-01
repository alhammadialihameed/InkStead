// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.library.LibraryItem
import org.inkstead.core.LibraryItem as FfiLibraryItem

/**
 * Bindings without the M9 looks API have no colors, symbols, covers or pins on library items.
 * Compiled instead of src/nativelooks, so NativeCore maps items the same way with either.
 */
internal fun FfiLibraryItem.withLooks(item: LibraryItem): LibraryItem = item
