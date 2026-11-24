// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.inkblock

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.InkBlockInfo
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.inkdesign.InkIconButton

/**
 * A test screen for handwriting blocks, reached from the editor's More menu in debug builds:
 * some text, a block made in a scratch note, more text below to scroll. It shows the paths the
 * Markdown side will get, so both sides can be checked before they are connected.
 */
@Composable
fun InkBlockScratch(library: InkLibraryHandle, onBack: () -> Unit) {
    val ink = LocalInkColors.current
    val info: InkBlockInfo? = remember(library) {
        runCatching { CanvasBridge.support.library(library)?.createInkBlock(SCRATCH_NOTE, 600f, InkBlockSizing.DEFAULT_HEIGHT, "blank") }.getOrNull()
    }
    Surface(color = ink.surface, modifier = Modifier.fillMaxSize().testTag("inkBlockScratch")) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s4), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), onBack)
                Text(stringResource(R.string.cv_inkblock_scratch), style = MaterialTheme.typography.titleLarge, color = ink.onSurface)
            }
            Text(stringResource(R.string.cv_inkblock_scratch_hint), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            if (info == null) {
                Text(stringResource(R.string.cv_inkblock_unavailable), color = ink.onSurfaceMuted)
            } else {
                Column(Modifier.widthIn(max = 720.dp)) {
                    InkBlockEditor(library, SCRATCH_NOTE, info.svgPath, info.inkjPath, info.width)
                }
                Text(info.embed, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                Text(info.svgPath, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            repeat(12) { Text(stringResource(R.string.cv_inkblock_scratch_filler), color = ink.onSurfaceMuted) }
        }
    }
}

private const val SCRATCH_NOTE = "Ink block test.md"
