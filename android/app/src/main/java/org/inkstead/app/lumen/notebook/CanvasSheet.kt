// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import android.view.WindowManager
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.LocalAppLocked
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.sheetSurface
import org.inkstead.inkdesign.InkToolbarButton

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun CanvasSheet(
    title: String,
    tag: String,
    onClose: () -> Unit,
    panelWidth: Dp = 380.dp,
    tabletScrim: Color = LocalInkColors.current.scrim,
    content: @Composable ColumnScope.() -> Unit,
) {
    if (LocalAppLocked.current) {
        // Also clear the host's saved open state so unlocking cannot reopen the panel.
        SideEffect { onClose() }
        return
    }
    val ink = LocalInkColors.current
    val close = stringResource(R.string.close)
    val body: @Composable () -> Unit = {
        Column(Modifier.fillMaxWidth().background(ink.sheetSurface).semantics { paneTitle = title }.testTag(tag)) {
            Row(Modifier.padding(start = 16.dp, end = 6.dp).heightIn(min = 60.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(title, Modifier.weight(1f), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
                InkToolbarButton(painterResource(R.drawable.ic_close), close, onClose, modifier = Modifier.testTag("$tag.close"))
            }
            Column(
                Modifier.fillMaxWidth().weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
                content = content,
            )
        }
    }
    val config = LocalConfiguration.current
    if (config.screenWidthDp < 600) {
        InkBottomSheet(
            onClose, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = ink.sheetSurface,
        ) {
            Box(Modifier.heightIn(max = config.screenHeightDp.dp * .80f)) { body() }
        }
    } else {
        InkDialog(onClose, DialogProperties(usePlatformDefaultWidth = false)) {
            // Draw the panel scrim once, without a second system dim layer.
            val window = (LocalView.current.parent as? DialogWindowProvider)?.window
            SideEffect { window?.clearFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND) }
            Row(Modifier.fillMaxSize().background(tabletScrim).imePadding()) {
                Spacer(Modifier.weight(1f).fillMaxHeight().clickable(onClickLabel = close, onClick = onClose))
                Surface(
                    Modifier.width(panelWidth.coerceAtMost(config.screenWidthDp.dp - 64.dp)).fillMaxHeight(),
                    color = ink.sheetSurface,
                    shape = RoundedCornerShape(topStart = 24.dp, bottomStart = 24.dp),
                ) { body() }
            }
        }
    }
}
