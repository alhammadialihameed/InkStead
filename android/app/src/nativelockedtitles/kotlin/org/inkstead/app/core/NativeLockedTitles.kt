// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.library.LibraryItem
import org.inkstead.core.GraphNode as FfiGraphNode
import org.inkstead.core.InkLibrary
import org.inkstead.core.LibraryItem as FfiLibraryItem

/*
 * The hidden titles of locked notebooks (M9, PAG-25): the core says which items show
 * "Locked notebook" instead of their name. Compiled only when the bindings have them; older
 * bindings get src/nativenolockedtitles instead, where every title shows.
 */

internal fun FfiLibraryItem.withTitleHidden(item: LibraryItem): LibraryItem = item.copy(titleHidden = titleHidden)

internal fun FfiGraphNode.hidesTitle(): Boolean = titleHidden

internal fun InkLibrary.lockedTitlesShown(): Boolean = encryptionStatus().showLockedTitles

internal fun InkLibrary.showLockedTitles(show: Boolean) = setShowLockedTitles(show)
