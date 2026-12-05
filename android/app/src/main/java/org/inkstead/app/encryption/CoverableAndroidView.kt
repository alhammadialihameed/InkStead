// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import android.content.Context
import android.view.View
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView

/**
 * The only way an Android view goes into a notebook or a note: an AndroidView that hides itself, with its own
 * accessibility nodes, focus and keys, while it is under a lock cover ([LocalCovered], [coverView]). Its own [update]
 * runs after that. CoverableViewsTest fails when a plain AndroidView appears in the folders a notebook can hold.
 */
@Composable
fun <T : View> CoverableAndroidView(
    factory: (Context) -> T,
    modifier: Modifier = Modifier,
    onRelease: (T) -> Unit = {},
    update: (T) -> Unit = {},
) {
    val covered = LocalCovered.current
    AndroidView( // coverable: this is the wrapper itself
        factory = factory,
        modifier = modifier,
        onRelease = onRelease,
        update = { view ->
            view.coverView(covered)
            update(view)
        },
    )
}
