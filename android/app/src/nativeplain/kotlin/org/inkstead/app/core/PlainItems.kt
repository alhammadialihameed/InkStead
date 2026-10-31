// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.core.LibraryItem as FfiLibraryItem

/**
 * Bindings without the M8 encryption API have no flag on library items. Compiled instead of
 * src/nativeencryption, so NativeCore maps items the same way with either.
 */
internal fun FfiLibraryItem.isEncryptedItem(): Boolean = false
