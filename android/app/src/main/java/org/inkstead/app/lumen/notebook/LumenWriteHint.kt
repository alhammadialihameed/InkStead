// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkSwitchRow

/** Show only one bottom card at a time: hide the write hint while an audio player, recording bar, or card draft sits there. */
internal fun showsWriteHint(
    hasTray: Boolean,
    isBoard: Boolean,
    bare: Boolean,
    reading: Boolean,
    penBoxOpen: Boolean,
    hasToast: Boolean,
    hasBottomCard: Boolean,
    hintRequested: Boolean,
): Boolean = hasTray && !isBoard && !bare && !reading && !penBoxOpen && !hasToast && !hasBottomCard && hintRequested

@Composable
internal fun LumenWriteHint(
    first: Boolean,
    compact: Boolean,
    finger: Boolean,
    gestures: Boolean,
    onToggle: () -> Unit,
    onDone: () -> Unit,
    modifier: Modifier,
) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceSunken,
        contentColor = ink.onSurface,
        shape = RoundedCornerShape(12.dp),
        shadowElevation = if (LocalEink.current) 0.dp else 8.dp,
        modifier = modifier.padding(horizontal = 12.dp).width(if (compact) 312.dp else 340.dp)
            .testTag(if (first) "firstNotebookHint" else "writeHint"),
    ) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 8.dp)) {
            Text(stringResource(if (finger) R.string.lumen_nb_finger_on else R.string.lumen_nb_hint), style = MaterialTheme.typography.titleSmall)
            Text(
                stringResource(if (gestures) R.string.lumen_nb_gestures else R.string.lumen_nb_pen_hint),
                style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(vertical = 4.dp),
            )
            InkSwitchRow(stringResource(R.string.settings_draw_finger), finger, { onToggle() })
            InkButton(stringResource(R.string.tip_got_it), onDone, style = InkButtonStyle.Quiet)
        }
    }
}
