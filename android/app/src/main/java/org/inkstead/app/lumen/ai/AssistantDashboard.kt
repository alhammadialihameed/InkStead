// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.ai

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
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
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.ai.AssistantHome
import org.inkstead.app.ai.HomeAction
import org.inkstead.app.ai.engineTitle
import org.inkstead.app.design.LocalAppLocked
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.isolate
import org.inkstead.inkdesign.InkSectionHeader
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.lumenCard

@Composable
internal fun AssistantDashboard(home: AssistantHome, open: (HomeAction) -> Unit) {
    if (LocalAppLocked.current || home.actions.isEmpty()) return
    val ink = LocalInkColors.current
    val type = MaterialTheme.typography
    val tools = home.actions.filter { it in home.engines }
    val privacy = home.actions - tools.toSet()
    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
        Column(
            Modifier.widthIn(max = 640.dp).fillMaxWidth().background(ink.surfaceGrouped)
                .verticalScroll(rememberScrollState()).padding(16.dp).testTag("aiDashboard"),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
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
                                ToolCard(action, Modifier.weight(1f).fillMaxHeight()) { open(action) }
                            }
                        }
                    }
                }
            }
            if (privacy.isNotEmpty()) {
                InkSectionHeader(stringResource(R.string.lumen_ai_privacy))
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
private fun ToolCard(action: HomeAction, modifier: Modifier, open: () -> Unit) {
    val ink = LocalInkColors.current
    val (icon, description) = when (action) {
        HomeAction.Ask -> R.drawable.ic_ai to R.string.lumen_ai_ask
        HomeAction.Summary -> R.drawable.ic_text to R.string.lumen_ai_summary
        HomeAction.Views -> R.drawable.ic_grid to R.string.lumen_ai_views
        else -> error("Expected an assistant tool")
    }
    Column(
        modifier.lumenCard().clickable(role = Role.Button, onClick = open)
            .testTag("aiHome$action").padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Box(Modifier.size(40.dp).background(ink.aiContainer, RoundedCornerShape(12.dp)), contentAlignment = Alignment.Center) {
            Icon(painterResource(icon), null, Modifier.size(22.dp), tint = ink.ai)
        }
        Text(stringResource(action.label), Modifier.padding(top = 6.dp), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
        Text(stringResource(description), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}

@Composable
private fun DashboardRow(icon: Int, title: String, detail: String, modifier: Modifier, link: Boolean = false) {
    val ink = LocalInkColors.current
    Row(modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(painterResource(icon), null, Modifier.size(22.dp), tint = ink.onSurfaceMuted)
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        if (link) Icon(painterResource(R.drawable.ic_chevron_right), null, Modifier.size(22.dp), tint = ink.onSurfaceMuted)
    }
}
