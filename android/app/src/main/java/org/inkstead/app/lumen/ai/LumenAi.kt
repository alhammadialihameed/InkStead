// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.ai

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.inkdesign.lumenCard

@Composable
internal fun lumenAiOn() = LocalAppSettings.current?.lumen?.ai == true

internal fun isolatedReference(number: Int) = "\u2066$number\u2069"

@Composable
internal fun LumenAiBadge(caption: String? = null, made: Boolean = false) {
    val ink = LocalInkColors.current
    val label = stringResource(if (made) R.string.lumen_ai_made else R.string.lumen_area_ai)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
    ) {
        Row(
            Modifier.background(ink.aiContainer, CircleShape)
                .padding(horizontal = Spacing.s2, vertical = Spacing.s1)
                .clearAndSetSemantics { contentDescription = label },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
        ) {
            Icon(painterResource(R.drawable.ic_ai), null, Modifier.size(16.dp), tint = ink.ai)
            Text(stringResource(R.string.lumen_area_ai), style = MaterialTheme.typography.labelMedium, color = ink.ai)
        }
        if (caption != null) Text(caption, Modifier.weight(1f, fill = false), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}

@Composable
internal fun AiOutput(caption: String? = null, content: @Composable () -> Unit) {
    if (!lumenAiOn()) return content()
    Column(
        Modifier.fillMaxWidth().lumenCard().padding(horizontal = Spacing.s4, vertical = Spacing.s3).testTag("lumenAiOutput"),
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
    ) {
        LumenAiBadge(caption, made = true)
        content()
    }
}

@Composable
internal fun LumenQuestion(question: String) {
    val ink = LocalInkColors.current
    val radius = LumenSurfaces.cardRadius
    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.CenterEnd) {
        Box(Modifier.fillMaxWidth(0.8f), contentAlignment = Alignment.CenterEnd) {
            Text(
                question,
                Modifier.background(ink.accentContainer, RoundedCornerShape(radius, radius, 6.dp, radius))
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s3),
                style = MaterialTheme.typography.bodyLarge,
                color = ink.onAccentContainer,
            )
        }
    }
}

@Composable
internal fun LumenReference(number: Int, label: String, onOpen: () -> Unit) {
    val ink = LocalInkColors.current
    Box(
        Modifier.sizeIn(minWidth = Size.hitTarget, minHeight = Size.hitTarget)
            .clickable(role = Role.Button, onClick = onOpen).semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Text(
            isolatedReference(number),
            Modifier.background(ink.accentContainer, CircleShape).padding(Spacing.s2),
            style = MaterialTheme.typography.labelMedium,
            color = ink.onAccentContainer,
        )
    }
}

@Composable
internal fun AiSettingsCard(modifier: Modifier, content: @Composable () -> Unit) {
    if (lumenAiOn()) {
        LumenCard(modifier) { content() }
    } else {
        Surface(color = LocalInkColors.current.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = modifier) { content() }
    }
}

@Composable
internal fun LumenTurnOnCard(message: String, onTurnOn: () -> Unit, onDismiss: () -> Unit, modifier: Modifier) {
    val ink = LocalInkColors.current
    Column(
        modifier.fillMaxWidth().testTag("libraryAiCard").lumenCard().padding(Spacing.s4),
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            Icon(painterResource(R.drawable.ic_ai), null, tint = ink.ai)
            Text(stringResource(R.string.ai_turn_on_title), Modifier.semantics { heading() }, style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
        }
        Text(message, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        androidx.compose.foundation.layout.FlowRow(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        ) {
            InkButton(stringResource(R.string.ai_turn_on), onTurnOn)
            org.inkstead.inkdesign.LumenTonalAction(stringResource(R.string.ai_not_now), onDismiss)
        }
    }
}
