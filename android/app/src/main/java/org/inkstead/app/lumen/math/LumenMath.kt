// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.math

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.inkdesign.lumenCard

@Composable
internal fun lumenMathOn() = LocalAppSettings.current?.lumen?.math == true

internal fun isolatedFormula(text: String) = "\u2066$text\u2069"

@Composable
internal fun Modifier.mathPlot(): Modifier =
    if (lumenMathOn()) clip(RoundedCornerShape(LumenSurfaces.cardRadius)).background(LocalInkColors.current.surfaceSunken)
    else background(LocalInkColors.current.surfaceRaised, MaterialTheme.shapes.medium)

@Composable
internal fun Modifier.mathOptions(): Modifier =
    if (lumenMathOn()) verticalScroll(rememberScrollState()).lumenCard().padding(Spacing.s4).testTag("lumenMathOptions")
    else this

