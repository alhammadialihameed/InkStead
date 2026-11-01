// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.library.LibraryItem
import org.inkstead.core.GraphNode as FfiGraphNode
import org.inkstead.core.InkLibrary
import org.inkstead.core.LibraryItem as FfiLibraryItem

/*
 * Bindings without the hidden titles of locked notebooks: every title shows. Compiled instead of
 * src/nativelockedtitles, so NativeCore, NativeGraph and NativeAppLock read items the same way.
 */

internal fun FfiLibraryItem.withTitleHidden(item: LibraryItem): LibraryItem = item

internal fun FfiGraphNode.hidesTitle(): Boolean = false

internal fun InkLibrary.lockedTitlesShown(): Boolean = true

internal fun InkLibrary.showLockedTitles(show: Boolean) = Unit
