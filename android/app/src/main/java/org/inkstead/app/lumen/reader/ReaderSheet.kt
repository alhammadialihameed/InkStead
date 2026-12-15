// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.reader

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CornerSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.SideEffect
import androidx.compose.animation.core.Animatable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.inkAnimates
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.inMode
import org.inkstead.inkdesign.lumenMotionMode
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.window.DialogWindowProvider
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkSwitch
import org.inkstead.inkdesign.InkToolbarButton
import org.inkstead.inkdesign.LumenGlowLight
import org.inkstead.inkdesign.LumenTones

/** A chosen control is filled; it gets an edge only where fills alone do not tell it apart: high contrast and e-ink. */
@Composable
@ReadOnlyComposable
internal fun needsEdge(): Boolean = LocalEink.current || !LumenGlowLight.shows(LocalInkColors.current)

/**
 * A reader's sheet as on the Lumen boards (`m-bs`, `m-ss`): on a phone a bottom sheet, on a wider screen a panel over
 * the full height of the trailing edge. [scroll] is off for content that scrolls by itself.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ReaderSheet(
    title: String,
    tag: String,
    onClose: () -> Unit,
    panelWidth: Dp = 400.dp,
    margin: Dp = 16.dp,
    scroll: Boolean = true,
    spacing: Dp = 0.dp,
    content: @Composable ColumnScope.() -> Unit,
) {
    val ink = LocalInkColors.current
    val config = LocalConfiguration.current
    val phone = config.screenWidthDp < 600
    val close = stringResource(R.string.close)
    val heading: @Composable (Modifier) -> Unit = { modifier ->
        Text(
            title, modifier.semantics { heading() }, color = ink.onSurface,
            style = MaterialTheme.typography.titleLarge.copy(fontSize = 22.sp, lineHeight = 28.sp, fontWeight = FontWeight.SemiBold),
        )
    }
    val body: @Composable ColumnScope.() -> Unit = {
        Column(
            Modifier.fillMaxWidth().weight(1f, fill = false)
                .then(if (scroll) Modifier.verticalScroll(rememberScrollState()) else Modifier)
                .padding(start = margin, end = margin, bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(spacing),
            content = content,
        )
    }
    if (phone) {
        InkBottomSheet(
            onClose, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = ink.surfaceGrouped, tightHandle = true,
        ) {
            Column(
                Modifier.fillMaxWidth().heightIn(max = config.screenHeightDp.dp * 0.86f).imePadding()
                    .semantics { paneTitle = title }.testTag(tag),
            ) {
                heading(Modifier.fillMaxWidth().padding(start = 24.dp, end = 16.dp, bottom = 8.dp))
                body()
            }
        }
    } else {
        InkDialog(onClose, DialogProperties(usePlatformDefaultWidth = false)) {
            val view = LocalView.current
            // The window's own enter fade shows the slides through a half-transparent sheet. Turn it off and slide
            // the opaque sheet in from its edge instead (standard token); Reduce motion and e-ink: there at once,
            // since a fade would bring the see-through frames back.
            SideEffect { (view.parent as? DialogWindowProvider)?.window?.setWindowAnimations(0) }
            val motion = lumenMotionMode()
            val slide = Motion.standard.inMode(motion)?.takeIf { motion == LumenMotionMode.Full && inkAnimates() }
            val offset = remember { Animatable(if (slide == null) 0f else 1f) }
            LaunchedEffect(Unit) { if (slide != null) offset.animateTo(0f, slide.spec()) }
            val towardEnd = if (LocalLayoutDirection.current == LayoutDirection.Rtl) -1f else 1f
            Row(Modifier.fillMaxSize().imePadding()) {
                Spacer(Modifier.weight(1f).fillMaxHeight().clickable(onClickLabel = close, onClick = onClose))
                Surface(
                    Modifier.width(panelWidth.coerceAtMost(config.screenWidthDp.dp - 64.dp)).fillMaxHeight()
                        .graphicsLayer { translationX = offset.value * size.width * towardEnd },
                    color = ink.surfaceGrouped,
                    tonalElevation = 0.dp,
                    shape = RoundedCornerShape(topStart = 16.dp, bottomStart = 16.dp),
                ) {
                    Column(Modifier.fillMaxSize().safeDrawingPadding().semantics { paneTitle = title }.testTag(tag)) {
                        Row(
                            Modifier.padding(start = 24.dp, end = 12.dp, top = 12.dp).heightIn(min = 64.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            heading(Modifier.weight(1f))
                            InkToolbarButton(painterResource(R.drawable.ic_close), close, onClose, modifier = Modifier.testTag("$tag.close"))
                        }
                        body()
                    }
                }
            }
        }
    }
}

/** Rows of one group (`m-sgl`): white tiles 2 dp apart, the group rounded at 20 dp and its inner corners at 4. */
@Composable
internal fun ReaderRows(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(20.dp)
    Column(
        modifier.fillMaxWidth().clip(shape).then(if (LocalEink.current) Modifier.border(1.dp, ink.outlineStrong, shape) else Modifier),
        verticalArrangement = Arrangement.spacedBy(2.dp),
        content = content,
    )
}

@Composable
internal fun ReaderRow(
    title: String,
    modifier: Modifier = Modifier,
    hint: String? = null,
    value: String? = null,
    icon: Painter? = null,
    selected: Boolean = false,
    chevron: Boolean = false,
    /** Put before the fill and the padding, so the whole tile answers. */
    action: Modifier = Modifier,
    trailing: (@Composable () -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(4.dp)
    val color = if (selected) LumenTones.onSecondary(ink) else ink.onSurface
    Row(
        modifier.fillMaxWidth().heightIn(min = if (hint != null) 60.dp else 56.dp).clip(shape)
            .background(if (selected) LumenTones.secondary(ink) else ink.surfaceRaised)
            .then(if (selected && needsEdge()) Modifier.border(2.dp, ink.accent, shape) else Modifier)
            .then(action)
            .padding(horizontal = 16.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Box(Modifier.size(40.dp), contentAlignment = Alignment.Center) { Icon(icon, null, Modifier.size(22.dp), tint = color) }
        }
        Column(Modifier.weight(1f)) {
            Text(title, color = color, style = MaterialTheme.typography.bodyLarge)
            if (hint != null) Text(hint, color = if (selected) color else ink.onSurfaceMuted, style = MaterialTheme.typography.bodyMedium)
        }
        if (value != null) {
            // A long path wraps in its own column and leaves the label readable.
            Text(
                value, Modifier.widthIn(max = 200.dp), color = ink.onSurfaceMuted,
                style = MaterialTheme.typography.bodyMedium, textAlign = TextAlign.End,
            )
        }
        if (chevron) Icon(painterResource(R.drawable.ic_chevron_right), null, Modifier.size(22.dp), tint = ink.onSurfaceMuted)
        trailing?.invoke()
    }
}

/** A tile of the same group around a control that is wider than a row's end, such as a slider. */
@Composable
internal fun ReaderTile(content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(4.dp)).background(LocalInkColors.current.surfaceRaised)
            .padding(horizontal = 16.dp, vertical = 10.dp),
        content = content,
    )
}

@Composable
internal fun ReaderSwitchRow(title: String, checked: Boolean, tag: String, hint: String? = null, onChange: (Boolean) -> Unit) {
    ReaderRow(
        title, Modifier.testTag(tag), hint = hint,
        action = Modifier.toggleable(checked, role = Role.Switch, onValueChange = onChange),
    ) { InkSwitch(checked, onCheckedChange = null) }
}

/** A row that shows its choice and opens a menu with all of them. */
@Composable
internal fun ReaderChoiceRow(title: String, options: List<String>, selected: Int, tag: String, hint: String? = null, none: String? = null, onSelect: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val selectedIndex = selected
    Box {
        ReaderRow(
            title, Modifier.testTag(tag), hint = hint, value = options.getOrNull(selected) ?: none, chevron = true,
            action = Modifier.clickable(role = Role.DropdownList) { open = true },
        )
        Box(Modifier.align(Alignment.BottomEnd)) {
            InkDropdownMenu(open, { open = false }) {
                options.forEachIndexed { index, label ->
                    DropdownMenuItem(
                        text = { Text(label) },
                        trailingIcon = if (index == selected) ({ Icon(painterResource(R.drawable.ic_check), null) }) else null,
                        onClick = { open = false; onSelect(index) },
                        modifier = Modifier.testTag("$tag.$index").semantics { this.selected = index == selectedIndex },
                    )
                }
            }
        }
    }
}

/** The boards' underlined tabs (`m-tabs`). */
@Composable
internal fun ReaderSheetTabs(options: List<String>, selected: Int, tags: List<String>, onSelect: (Int) -> Unit) {
    val ink = LocalInkColors.current
    Row(
        Modifier.fillMaxWidth().background(ink.surface).drawBehind {
            drawRect(ink.outline, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx()))
        }.selectableGroup(),
    ) {
        options.forEachIndexed { index, label ->
            val on = index == selected
            Box(
                Modifier.weight(1f).heightIn(min = 48.dp).testTag(tags[index])
                    .selectable(on, role = Role.Tab) { onSelect(index) },
                contentAlignment = Alignment.Center,
            ) {
                // The line is 12 dp wider than its word on both sides, with round top corners.
                Text(
                    label, color = if (on) ink.accent else ink.onSurfaceMuted, textAlign = TextAlign.Center,
                    style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                    modifier = Modifier.drawBehind {
                        if (on) {
                            val extra = 12.dp.toPx()
                            val bottom = size.height + 14.dp.toPx()
                            drawRoundRect(
                                ink.accent, Offset(-extra, bottom - 3.dp.toPx()), Size(size.width + extra * 2, 3.dp.toPx()),
                                CornerRadius(2.dp.toPx()),
                            )
                        }
                    },
                )
            }
        }
    }
}

/**
 * Connected buttons (`m-cbg`): a fixed choice of a few words. 40 dp pills ([small]: 32) in 48 dp targets, the chosen one filled.
 */
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
internal fun ReaderButtonGroup(options: List<String>, selected: Int, tags: List<String>, modifier: Modifier = Modifier, small: Boolean = false, onSelect: (Int) -> Unit) {
    val ink = LocalInkColors.current
    val round = CornerSize(50)
    val inner = CornerSize(8.dp)
    FlowRow(modifier.selectableGroup(), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        options.forEachIndexed { index, label ->
            val on = index == selected
            val start = if (on || index == 0) round else inner
            val end = if (on || index == options.lastIndex) round else inner
            val shape = RoundedCornerShape(topStart = start, topEnd = end, bottomEnd = end, bottomStart = start)
            Box(
                Modifier.heightIn(min = 48.dp).testTag(tags[index]).selectable(on, role = Role.RadioButton) { onSelect(index) },
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    Modifier.heightIn(min = if (small) 32.dp else 40.dp).widthIn(min = if (small) 64.dp else 48.dp).clip(shape).background(if (on) ink.accentFill else LumenTones.secondary(ink))
                        .then(if (needsEdge()) Modifier.border(1.dp, ink.onSurface, shape) else Modifier)
                        .padding(horizontal = 16.dp, vertical = if (small) 6.dp else 8.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        label, color = if (on) ink.onAccentFill else LumenTones.onSecondary(ink), maxLines = 1,
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                    )
                }
            }
        }
    }
}

/** A chip of a one-of-many row (`m-chip`): 32 dp high in a 48 dp target; the chosen one filled with a check. */
@Composable
internal fun ReaderChip(
    label: String,
    selected: Boolean,
    modifier: Modifier = Modifier,
    role: Role = Role.RadioButton,
    text: @Composable (androidx.compose.ui.graphics.Color) -> Unit = {
        Text(label, color = it, maxLines = 1, style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold))
    },
    onClick: () -> Unit,
) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(8.dp)
    val color = if (selected) LumenTones.onSecondary(ink) else ink.onSurfaceMuted
    val press = if (role == Role.RadioButton) Modifier.selectable(selected, role = role, onClick = onClick) else Modifier.clickable(role = role, onClick = onClick)
    Box(modifier.heightIn(min = 48.dp).then(press), contentAlignment = Alignment.Center) {
        Row(
            Modifier.heightIn(min = 32.dp).clip(shape)
                .then(if (selected) Modifier.background(LumenTones.secondary(ink)) else Modifier)
                .then(
                    when {
                        !selected -> Modifier.border(1.dp, if (needsEdge()) ink.outlineStrong else lerp(ink.surfaceGrouped, ink.outlineStrong, 0.5f), shape)
                        needsEdge() -> Modifier.border(2.dp, ink.accent, shape)
                        else -> Modifier
                    },
                )
                .padding(start = if (selected) 8.dp else 16.dp, end = 16.dp, top = 6.dp, bottom = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
            if (selected) Icon(painterResource(R.drawable.ic_check), null, Modifier.size(18.dp), tint = color)
            text(color)
        }
    }
}

/** Chips in one line that runs on under the sheet's edge when there are more than fit. */
@Composable
internal fun ReaderChips(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Row(
        modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).selectableGroup(),
        horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically,
    ) { content() }
}
