// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.math

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.ui.unit.dp
import androidx.compose.ui.Alignment
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.unit.LayoutDirection
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.inkdesign.lumenCard

@Composable
internal fun lumenMathOn() = LocalAppSettings.current?.lumen?.math == true

internal fun isolatedFormula(text: String) = "\u2066$text\u2069"

@Composable
internal fun LumenFormula(display: String, latex: String) {
    val ink = LocalInkColors.current
    Column(Modifier.fillMaxWidth().lumenCard().padding(horizontal = Spacing.s4, vertical = Spacing.s3)) {
        Text(
            isolatedFormula(display),
            style = MaterialTheme.typography.headlineSmall.copy(fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic),
            color = ink.onSurface,
        )
        Text(isolatedFormula(latex), style = MaterialTheme.typography.bodySmall, fontFamily = FontFamily.Monospace, color = ink.onSurfaceMuted)
    }
}

@Composable
internal fun LumenResult(formulas: List<String>, actions: @Composable ColumnScope.() -> Unit) {
    val ink = LocalInkColors.current
    Column(
        Modifier.fillMaxWidth().background(ink.accentContainer, RoundedCornerShape(LumenSurfaces.cardRadius))
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3).testTag("lumenMathResult"),
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
    ) {
        Text(stringResource(R.string.lumen_math_result), style = MaterialTheme.typography.labelMedium, color = ink.onAccentContainer)
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            SelectionContainer {
                Column(Modifier.fillMaxWidth()) {
                    formulas.forEach {
                        Text(isolatedFormula(it), style = MaterialTheme.typography.headlineSmall, fontFamily = FontFamily.Serif, color = ink.onAccentContainer)
                    }
                }
            }
        }
        actions()
    }
}

@Composable
internal fun Modifier.mathPlot(): Modifier =
    if (lumenMathOn()) clip(RoundedCornerShape(LumenSurfaces.cardRadius)).background(LocalInkColors.current.surfaceSunken)
    else background(LocalInkColors.current.surfaceRaised, MaterialTheme.shapes.medium)

@Composable
internal fun Modifier.mathOptions(): Modifier =
    if (lumenMathOn()) verticalScroll(rememberScrollState()).lumenCard().padding(Spacing.s4).testTag("lumenMathOptions")
    else this


@Composable
internal fun FormulaAction(label: String, icon: Int, tag: String, enabled: Boolean, run: () -> Unit) {
    val ink = LocalInkColors.current
    val color = if (enabled) ink.onSurface else ink.onSurfaceMuted
    Column(
        Modifier.widthIn(min = 80.dp).heightIn(min = 72.dp).clip(RoundedCornerShape(20.dp))
            .background(ink.surfaceSunken).clickable(enabled = enabled, role = Role.Button, onClick = run)
            .padding(horizontal = 10.dp, vertical = 6.dp).testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        androidx.compose.material3.Icon(painterResource(icon), null, tint = color)
        Text(label, style = MaterialTheme.typography.labelMedium, color = color)
    }
}
