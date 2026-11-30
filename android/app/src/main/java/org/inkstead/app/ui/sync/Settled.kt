// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import kotlinx.coroutines.delay

/** How long something new is on screen before its buttons take a tap. */
internal const val SETTLE_MS = 700L

/**
 * False for a moment after [shown] changes. A tap meant for the request that was there a moment ago
 * never answers the one that took its place.
 */
@Composable
internal fun rememberSettled(shown: Any?): Boolean {
    var settled by remember(shown) { mutableStateOf(false) }
    LaunchedEffect(shown) {
        delay(SETTLE_MS)
        settled = true
    }
    return settled
}
