// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

/*
 * Small pieces the M6 screens share, in the style of the rest of the app (Style A): a flat
 * title bar, outlined chips, quiet section headers.
 */

/** The title bar of a full-screen M6 view. [onBack] is null where the screen is a sidebar place. */
@Composable
fun KbTopBar(
    title: String,
    subtitle: String? = null,
    onBack: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
    actions: @Composable RowScope.() -> Unit = {},
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = modifier
            .fillMaxWidth()
            .height(60.dp)
            .background(ink.surface)
            .padding(horizontal = Spacing.s3),
    ) {
        if (onBack != null) KbIconButton(R.drawable.ic_back, stringResource(R.string.back), onClick = onBack, tag = "kbBack")
        Column(Modifier.weight(1f).padding(start = Spacing.s1)) {
            if (subtitle != null) {
                Text(subtitle, style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Text(
                title,
                style = MaterialTheme.typography.titleMedium,
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.semantics { heading() }.testTag("kbTitle"),
            )
        }
        actions()
    }
}

@Composable
fun KbIconButton(icon: Int, label: String, pressed: Boolean = false, enabled: Boolean = true, tag: String? = null, tint: Color? = null, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    IconButton(
        onClick = onClick,
        enabled = enabled,
        colors = IconButtonDefaults.iconButtonColors(
            containerColor = if (pressed) ink.accentContainer else Color.Transparent,
            contentColor = tint ?: if (pressed) ink.onAccentContainer else ink.onSurface,
            disabledContentColor = ink.onSurfaceMuted.copy(alpha = 0.5f),
        ),
        modifier = if (tag != null) Modifier.testTag(tag) else Modifier,
    ) {
        Icon(painterResource(icon), contentDescription = label)
    }
}

/** An outlined filter or view chip; filled when [selected]. */
@Composable
fun KbChip(text: String, selected: Boolean = false, icon: Int? = null, tag: String? = null, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(InkTokens.Radius.full)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
        modifier = Modifier
            .heightIn(min = 36.dp)
            .background(if (selected) ink.accentContainer else ink.surface, shape)
            .border(1.dp, if (selected) ink.accent else ink.outline, shape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { this.selected = selected }
            .padding(horizontal = Spacing.s3, vertical = Spacing.s1)
            .then(if (tag != null) Modifier.testTag(tag) else Modifier),
    ) {
        if (icon != null) {
            Icon(painterResource(icon), contentDescription = null, tint = if (selected) ink.onAccentContainer else ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
        }
        Text(text, style = MaterialTheme.typography.labelLarge, color = if (selected) ink.onAccentContainer else ink.onSurface, maxLines = 1)
    }
}

/** A section header with an optional count, as in the Tasks overview. */
@Composable
fun KbSectionHeader(title: String, count: Int? = null, modifier: Modifier = Modifier, accent: Color? = null, trailing: @Composable RowScope.() -> Unit = {}) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = modifier
            .fillMaxWidth()
            .background(ink.surface)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
            .semantics(mergeDescendants = true) { heading() },
    ) {
        Text(title, style = MaterialTheme.typography.titleSmall, color = accent ?: ink.onSurface)
        if (count != null) Text(count.toString(), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        Box(Modifier.weight(1f))
        trailing()
    }
}

/** The empty state of a list: a title, a line of help and an optional action. */
@Composable
fun KbEmpty(title: String, body: String, modifier: Modifier = Modifier, action: String? = null, onAction: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.CenterVertically),
        modifier = modifier.fillMaxSize().padding(Spacing.s8),
    ) {
        Text(title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface, textAlign = TextAlign.Center)
        Text(body, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, textAlign = TextAlign.Center, modifier = Modifier.widthIn(max = 420.dp))
        if (action != null && onAction != null) {
            Box(Modifier.padding(top = Spacing.s2)) { KbChip(action, selected = true, onClick = onAction) }
        }
    }
}

/** A notice band, for unsupported expressions and read-only views. */
@Composable
fun KbNotice(text: String, modifier: Modifier = Modifier, warning: Boolean = false) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = modifier
            .fillMaxWidth()
            .background(if (warning) ink.warningContainer else ink.surfaceSunken, RoundedCornerShape(InkTokens.Radius.s))
            .padding(Spacing.s3),
    ) {
        Icon(painterResource(R.drawable.ic_info), contentDescription = null, tint = if (warning) ink.warning else ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
        Text(text, style = MaterialTheme.typography.bodySmall, color = ink.onSurface)
    }
}

/** Wraps text in a first-strong isolate so names in another script do not flip the line. */
fun isolate(s: String): String = "⁨$s⁩"
