// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.extras

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.LargeTopAppBar
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenTones

/** A destination owns its scroll connection. A dialog or a detail opened later cannot collapse it. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LumenPage(
    title: String,
    onBack: (() -> Unit)?,
    backTag: String,
    modifier: Modifier = Modifier,
    snackbar: SnackbarHostState? = null,
    actions: @Composable RowScope.() -> Unit = {},
    content: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    val behavior = TopAppBarDefaults.exitUntilCollapsedScrollBehavior()
    val scale = LocalDensity.current.fontScale.coerceAtLeast(1f)
    val layoutDirection = LocalLayoutDirection.current
    Scaffold(
        modifier = modifier.fillMaxSize().nestedScroll(behavior.nestedScrollConnection),
        containerColor = ink.surfaceGrouped,
        contentColor = ink.onSurface,
        snackbarHost = { if (snackbar != null) SnackbarHost(snackbar) },
    ) { padding ->
        // Stack the bar and body in one Column so the bar never paints over the first card when window insets arrive.
        Column(
            Modifier.fillMaxSize().padding(
                start = padding.calculateStartPadding(layoutDirection),
                end = padding.calculateEndPadding(layoutDirection),
                bottom = padding.calculateBottomPadding(),
            ),
        ) {
            LargeTopAppBar(
                title = {
                    Text(
                        title, Modifier.semantics { heading() }, fontWeight = FontWeight.Bold,
                        maxLines = 2, overflow = TextOverflow.Ellipsis,
                    )
                },
                navigationIcon = {
                    if (onBack != null) InkIconButton(
                        painterResource(R.drawable.ic_back), stringResource(R.string.back), onBack, Modifier.testTag(backTag),
                    )
                },
                actions = actions,
                expandedHeight = 64.dp + 68.dp * scale,
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = ink.surfaceGrouped, scrolledContainerColor = ink.surfaceGrouped,
                    titleContentColor = ink.onSurface, navigationIconContentColor = ink.onSurface,
                    actionIconContentColor = ink.onSurface,
                ),
                scrollBehavior = behavior,
            )
            Box(Modifier.weight(1f).fillMaxWidth()) { content() }
        }
    }
}

@Composable
internal fun TonalAction(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    @DrawableRes icon: Int? = null,
    enabled: Boolean = true,
) {
    val ink = LocalInkColors.current
    val tint = if (enabled) LumenTones.onSecondary(ink) else ink.onSurfaceDisabled
    InkButton(
        onClick = onClick, modifier = modifier.background(LumenTones.secondary(ink), CircleShape),
        style = InkButtonStyle.Quiet, enabled = enabled,
    ) {
        if (icon != null) Icon(painterResource(icon), null, Modifier.padding(end = 8.dp).size(18.dp), tint = tint)
        Text(text, Modifier.padding(horizontal = 4.dp), color = tint,
            style = MaterialTheme.typography.labelLarge, textAlign = TextAlign.Center)
    }
}
