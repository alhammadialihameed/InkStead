// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/**
 * The shortcuts can be used in either order. Only Got it dismisses the card for good.
 */
@Composable
fun LumenReadyCard(
    onHide: () -> Unit,
    modifier: Modifier = Modifier,
    onImport: (() -> Unit)? = null,
    onAddDevice: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val phone = LocalConfiguration.current.smallestScreenWidthDp < 600
    LumenPlaceCard(modifier.testTag("libraryReady")) {
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalAlignment = Alignment.Top) {
            if (!LocalEink.current) {
                Box(Modifier.size(40.dp).background(ink.successContainer, CircleShape), contentAlignment = Alignment.Center) {
                    Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.success, modifier = Modifier.size(22.dp))
                }
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                Text(
                    stringResource(R.string.ready_title_banner),
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    color = ink.onSurface,
                    modifier = Modifier.semantics { heading() },
                )
                Text(
                    stringResource(if (phone) R.string.ready_place_phone else R.string.ready_place_tablet),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                )
                onImport?.let {
                    InkButton(stringResource(R.string.import_action), it, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("readyImport"))
                }
                onAddDevice?.let {
                    InkButton(stringResource(R.string.sync_add_device), it, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("readyAddDevice"))
                }
                Row(Modifier.align(Alignment.End)) {
                    InkButton(stringResource(R.string.tip_got_it), onHide, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("libraryReadyHide"))
                }
            }
        }
    }
}
