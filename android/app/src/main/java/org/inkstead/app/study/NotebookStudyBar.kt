// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

/*
 * Flow 6 in the notebook's title bar and beside the page: "Lasso picks cards" (Make A1) and the
 * tape card (Tape A2) with the strips on the page, "Make N occlusion cards" and "Peel all".
 */

/** "Lasso picks cards": a pill in the title bar, tinted while the lasso picks cards. */
@Composable
fun LassoPicksButton(on: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(10.dp)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier
            .heightIn(min = 40.dp)
            .clip(shape)
            .background(if (on) ink.accentContainer else Color.Transparent, shape)
            .clickable(role = Role.Switch, onClick = onClick)
            .semantics { toggleableState = ToggleableState(on) }
            .padding(horizontal = 12.dp)
            .testTag("lassoPicksCards"),
    ) {
        val color = if (on) ink.onAccentContainer else ink.onSurface
        Icon(painterResource(R.drawable.ic_lasso), contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
        Text(stringResource(R.string.study_lasso_picks), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = color, maxLines = 1)
    }
}

/**
 * The card beside the page while the tape tool is out (flow 6 "Tape" A2): how many strips the
 * page has, what they are for, and the two things to do with them.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TapeCard(
    cards: NotebookCards,
    /** The page's strips, counted again by the editor after each save of the page. */
    strips: Int,
    scope: CoroutineScope,
    /** Peels every strip, or covers them all again when they are all peeled, as in the prototype. */
    onPeelAll: () -> Unit,
    onToast: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val resources = LocalContext.current.resources
    val failed = stringResource(R.string.study_card_failed)
    val shape = RoundedCornerShape(Radius.l)
    Row(
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        modifier = modifier
            .shadow(10.dp, shape, ambientColor = Color.Black.copy(alpha = 0.08f), spotColor = Color.Black.copy(alpha = 0.08f))
            .background(ink.surfaceRaised, shape)
            .border(1.dp, ink.outline, shape)
            .padding(Spacing.s4)
            .testTag("tapeCard"),
    ) {
        Box(contentAlignment = Alignment.Center, modifier = Modifier.size(36.dp).background(ink.warningContainer, RoundedCornerShape(10.dp))) {
            Icon(painterResource(R.drawable.ic_kb_cards), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(18.dp))
        }
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.weight(1f)) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    pluralStringResource(R.plurals.study_tape_strips, strips, strips),
                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                    color = ink.onSurface,
                    modifier = Modifier.semantics { heading() },
                )
                Text(stringResource(R.string.study_tape_line), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                val pill = RoundedCornerShape(11.dp)
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(7.dp),
                    modifier = Modifier
                        .heightIn(min = 40.dp)
                        .clip(pill)
                        .background(ink.accent, pill)
                        .clickable(role = Role.Button) {
                            scope.launch {
                                cards.occlusionFromTape()
                                    .onSuccess { n -> onToast(resources.getQuantityString(R.plurals.study_occlusion_saved, n, n)) }
                                    .onFailure { onToast("$failed: ${it.message}") }
                            }
                        }
                        .padding(horizontal = 14.dp)
                        .testTag("tapeMakeCards"),
                ) {
                    Icon(painterResource(R.drawable.ic_kb_cards), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(16.dp))
                    Text(
                        pluralStringResource(R.plurals.study_make_occlusion, strips, strips),
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                        color = ink.onAccent,
                        maxLines = 1,
                    )
                }
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .heightIn(min = 40.dp)
                        .clip(pill)
                        .background(ink.surfaceRaised, pill)
                        .border(1.dp, ink.outline, pill)
                        .clickable(role = Role.Button, onClick = onPeelAll)
                        .padding(horizontal = 14.dp)
                        .testTag("tapePeelAll"),
                ) {
                    Text(
                        stringResource(R.string.study_peel_all),
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                        color = ink.onSurface,
                        maxLines = 1,
                    )
                }
            }
        }
    }
}
