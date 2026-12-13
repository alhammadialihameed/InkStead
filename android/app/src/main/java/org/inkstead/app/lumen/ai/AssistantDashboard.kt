// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.ai

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.ai.AssistantHome
import org.inkstead.app.ai.HomeAction
import org.inkstead.app.ai.engineTitle
import org.inkstead.app.design.LocalAppLocked
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.isolate
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkSectionHeader
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.LumenTones
import org.inkstead.inkdesign.lumenCard
import org.inkstead.inkdesign.lumenHeroLight

@Composable
internal fun AssistantDashboard(home: AssistantHome, place: Boolean = false, open: (HomeAction) -> Unit) {
    if (LocalAppLocked.current || home.actions.isEmpty()) return
    val ink = LocalInkColors.current
    val type = MaterialTheme.typography
    val tools = home.actions.filter { it in home.engines }
    val privacy = home.actions - tools.toSet()
    Box(if (place) Modifier.fillMaxSize().background(ink.surfaceGrouped) else Modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
        Column(
            Modifier.widthIn(max = if (place) 980.dp else 640.dp).fillMaxWidth().background(ink.surfaceGrouped)
                .verticalScroll(rememberScrollState()).padding(16.dp).testTag("aiDashboard"),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (place) {
                Text(stringResource(R.string.lumen_area_ai), Modifier.semantics { heading() },
                    style = type.headlineLarge, fontWeight = androidx.compose.ui.text.font.FontWeight.Bold, color = ink.onSurface)
                if (HomeAction.Ask in tools || HomeAction.Summary in tools) {
                    AssistantHero(home, open)
                }
            } else Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                LumenAiBadge()
                Text(stringResource(R.string.lumen_ai_assistant), Modifier.weight(1f).semantics { heading() },
                    style = type.headlineSmall, color = ink.onSurface)
            }
            if (tools.isNotEmpty()) BoxWithConstraints(Modifier.fillMaxWidth()) {
                val columns = ((maxWidth + 12.dp) / (152.dp * LocalDensity.current.fontScale)).toInt().coerceIn(1, 3)
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    tools.chunked(columns).forEach { group ->
                        Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            group.forEach { action ->
                                ToolCard(action, place, Modifier.weight(1f).fillMaxHeight().heightIn(min = if (columns == 2) 150.dp else 116.dp)) { open(action) }
                            }
                            repeat(columns - group.size) { Spacer(Modifier.weight(1f)) }
                        }
                    }
                }
            }
            if (privacy.isNotEmpty()) {
                Text(
                    stringResource(R.string.lumen_ai_privacy),
                    style = type.labelLarge,
                    fontWeight = FontWeight.SemiBold,
                    color = ink.accent,
                    modifier = Modifier.padding(top = 4.dp).semantics { heading() },
                )
                LumenCard(Modifier.fillMaxWidth()) {
                    privacy.forEachIndexed { index, action ->
                        if (index > 0) HorizontalDivider(color = ink.outline)
                        val exclusions = action == HomeAction.Exclusions
                        DashboardRow(
                            if (exclusions) R.drawable.ic_lock_shield else R.drawable.ic_history,
                            stringResource(action.label),
                            if (exclusions) stringResource(R.string.lumen_ai_exclusions, home.exclusions)
                            else stringResource(R.string.lumen_ai_requests),
                            Modifier.clickable(role = Role.Button) { open(action) }.testTag("aiHome$action"),
                            link = true,
                            badged = true,
                        )
                    }
                }
            }
            if (tools.isNotEmpty()) {
                InkSectionHeader(stringResource(R.string.lumen_ai_engine))
                LumenCard(Modifier.fillMaxWidth()) {
                    tools.groupBy { home.engines.getValue(it) }.entries.forEachIndexed { index, (config, actions) ->
                        if (index > 0) HorizontalDivider(color = ink.outline)
                        val external = config.kind.isExternal
                        val engine = config.name.takeIf { it.isNotBlank() }?.let(::isolate) ?: engineTitle(config.kind)
                        val location = stringResource(if (external) R.string.ai_leaves_device else R.string.lumen_ai_here)
                        val labels = actions.map { stringResource(it.label) }
                        DashboardRow(
                            if (external) R.drawable.ic_cloud else R.drawable.ic_device,
                            "$engine · $location", labels.joinToString(" · "), Modifier.testTag("aiHomeEngine$index"),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun AssistantHero(home: AssistantHome, open: (HomeAction) -> Unit) {
    val ink = LocalInkColors.current
    val type = MaterialTheme.typography
    val ask = HomeAction.Ask in home.engines
    val primary = if (ask) HomeAction.Ask else HomeAction.Summary
    val external = home.engines.getValue(primary).kind.isExternal
    val mixed = home.engines[HomeAction.Summary]?.kind?.isExternal?.let { it != external } == true
    Column(
        Modifier.fillMaxWidth().lumenCard(radius = 28.dp).lumenHeroLight().padding(20.dp).testTag("aiHero"),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Text(
            stringResource(if (mixed) R.string.lumen_ai_assistant else if (external) R.string.ai_leaves_device else R.string.lumen_ai_here).uppercase(androidx.compose.ui.platform.LocalConfiguration.current.locales[0]),
            color = ink.onSurfaceMuted,
            style = type.labelSmall.copy(fontWeight = FontWeight.Bold, letterSpacing = 0.6.sp),
        )
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(stringResource(if (ask) R.string.ai_ask_notes else R.string.lumen_ai_summary_title),
                Modifier.weight(1f, fill = false), style = type.titleLarge, color = ink.onSurface)
            LumenAiBadge()
        }
        Text(stringResource(if (ask) R.string.lumen_ai_intro else R.string.lumen_ai_summary),
            color = ink.onSurface, style = type.bodyMedium)
        FlowRow(Modifier.padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (ask) InkButton(stringResource(R.string.ai_ask), { open(HomeAction.Ask) },
                Modifier.testTag("aiHeroAsk"), icon = painterResource(R.drawable.ic_ai))
            if (HomeAction.Summary in home.engines) {
                val summary = Modifier.testTag("aiHeroSummary")
                InkButton(
                    onClick = { open(HomeAction.Summary) },
                    modifier = if (ask) summary.background(LumenTones.secondary(ink), CircleShape) else summary,
                    style = if (ask) InkButtonStyle.Quiet else InkButtonStyle.Primary,
                ) {
                    Text(
                        stringResource(R.string.lumen_ai_summary_title),
                        color = if (ask) LumenTones.onSecondary(ink) else ink.onAccentFill,
                        style = type.labelLarge,
                    )
                }
            }
        }
    }
}

@Composable
private fun ToolCard(action: HomeAction, place: Boolean, modifier: Modifier, open: () -> Unit) {
    val ink = LocalInkColors.current
    val (icon, description) = when (action) {
        HomeAction.Ask -> R.drawable.ic_lumen_question_answer to R.string.lumen_ai_ask
        HomeAction.Summary -> R.drawable.ic_lumen_summarize to R.string.lumen_ai_summary
        HomeAction.Views -> R.drawable.ic_lumen_view_agenda to (if (place) R.string.lumen_ai_place_views else R.string.lumen_ai_views)
        HomeAction.Cards -> R.drawable.ic_lumen_style to R.string.ai_feature_cards_hint
        HomeAction.Listen -> R.drawable.ic_lumen_headphones to R.string.ai_feature_listen_hint
        HomeAction.Recording -> R.drawable.ic_mic to R.string.ai_feature_ask_recording_hint
        else -> error("Expected an assistant tool")
    }
    Column(
        modifier.lumenCard().clickable(role = Role.Button, onClick = open)
            .testTag("aiHome$action").padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Box(Modifier.size(40.dp).background(LumenTones.tertiary(ink), RoundedCornerShape(12.dp)), contentAlignment = Alignment.Center) {
            Icon(painterResource(icon), null, Modifier.size(22.dp), tint = LumenTones.onTertiary(ink))
        }
        Text(stringResource(if (place && action == HomeAction.Ask) R.string.ai_ask_notes else action.label), Modifier.padding(top = 10.dp), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
        Text(stringResource(description), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}

@Composable
private fun DashboardRow(icon: Int, title: String, detail: String, modifier: Modifier, link: Boolean = false, badged: Boolean = false) {
    val ink = LocalInkColors.current
    Row(modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        if (badged) {
            Box(Modifier.size(36.dp).background(ink.surfaceSunken, CircleShape), contentAlignment = Alignment.Center) {
                Icon(painterResource(icon), null, Modifier.size(20.dp), tint = ink.onSurface)
            }
        } else {
            Icon(painterResource(icon), null, Modifier.size(22.dp), tint = ink.onSurfaceMuted)
        }
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        if (link) Icon(painterResource(R.drawable.ic_chevron_right), null, Modifier.size(22.dp), tint = ink.onSurfaceMuted)
    }
}
