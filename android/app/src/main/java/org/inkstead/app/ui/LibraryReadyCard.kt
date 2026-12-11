// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.inkdesign.InkBanner
import org.inkstead.inkdesign.InkBannerKind

/**
 * "Your library is ready." (flow 1 `f1_ready`, decided by Ali on 2026-11-26): a success banner at the top of All
 * notes after the first run made a new library on this device. It says where the library lives, as plain files;
 * Got it hides it for good. The sample notebook is a notebook like any other: it opens from its tile, and its item
 * menu moves it to the trash.
 */
@Composable
fun LibraryReadyBanner(onHide: () -> Unit, modifier: Modifier = Modifier) {
    // Lumen (LumenFlags library): a card on the grouped canvas, same words.
    if (LocalAppSettings.current?.lumen?.library == true) {
        org.inkstead.app.lumen.library.LumenReadyCard(onHide, modifier)
        return
    }
    val phone = LocalConfiguration.current.smallestScreenWidthDp < 600
    InkBanner(
        title = stringResource(R.string.ready_title_banner),
        kind = InkBannerKind.Success,
        message = stringResource(if (phone) R.string.ready_place_phone else R.string.ready_place_tablet),
        actionLabel = stringResource(R.string.tip_got_it),
        onAction = onHide,
        modifier = modifier.fillMaxWidth().testTag("libraryReady"),
    )
}
