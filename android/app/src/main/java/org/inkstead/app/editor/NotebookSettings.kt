// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.EditorController
import org.inkstead.app.inktools.LiveMathMode
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkRadio
import org.inkstead.inkdesign.InkSwitch

/**
 * Notebook settings (flow 2, More → Notebook settings): the paper new pages get, the reading
 * direction and live math for every page. The boards have no drawing of this sheet ("not part of
 * this prototype yet"); it is built from the Add page sheet's parts: the same header, group titles,
 * radios, chips and switch.
 */
@Composable
fun NotebookSettingsDialog(
    controller: EditorController,
    hasLiveMath: Boolean,
    onChoosePaper: () -> Unit,
    /** Whether this notebook opens in read mode; null without the canvas (Ali 2026-11-26, A2: moved from the page menu). */
    openInRead: Boolean? = null,
    onOpenInRead: (Boolean) -> Unit = {},
    onDismiss: () -> Unit,
) {
    val ink = LocalInkColors.current
    val defaults = controller.pageDefaults()
    var direction by remember { mutableStateOf(controller.state.direction) }
    var flow by remember { mutableStateOf(controller.state.flowDirection) }
    var liveMath by remember { mutableStateOf(controller.liveMathMode() == LiveMathMode.Notebook) }
    var readOnOpen by remember { mutableStateOf(openInRead ?: false) }
    InkDialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(22.dp),
            modifier = Modifier.padding(Spacing.s6).widthIn(max = 560.dp).testTag("notebookSettingsSheet"),
        ) {
            Column {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier.heightIn(min = 64.dp).padding(horizontal = Spacing.s4),
                ) {
                    val close = stringResource(R.string.close)
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .size(44.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(ink.surface)
                            .clickable(onClick = onDismiss)
                            .semantics { contentDescription = close; role = Role.Button },
                    ) {
                        Icon(painterResource(R.drawable.ic_close), contentDescription = null, tint = ink.onSurface)
                    }
                    Text(
                        stringResource(R.string.notebook_settings),
                        style = MaterialTheme.typography.titleMedium,
                        color = ink.onSurface,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.weight(1f).semantics { heading() },
                    )
                    Spacer(Modifier.width(44.dp))
                }
                HorizontalDivider(color = ink.surfaceSunken)
                Column(
                    verticalArrangement = Arrangement.spacedBy(Spacing.s6),
                    modifier = Modifier
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = Spacing.s6, vertical = 20.dp),
                ) {
                    Group(R.string.new_pages_get) {
                        Radio(R.string.paper_of_page_before, selected = defaults == null, tag = "newPagesBefore") {
                            controller.setPageDefaults(null)
                            onDismiss()
                        }
                        Radio(R.string.this_notebooks_paper, selected = defaults != null, tag = "newPagesNotebook") {
                            onDismiss()
                            onChoosePaper()
                        }
                        if (defaults != null) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                                modifier = Modifier.padding(start = 40.dp),
                            ) {
                                TemplatePreview(defaults.template, Modifier.size(34.dp, 46.dp), paperColor = defaults.color)
                                Text(
                                    paperSummary(defaults),
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = ink.onSurface,
                                    modifier = Modifier.weight(1f).testTag("notebookPaperSummary"),
                                )
                                InkButton(stringResource(R.string.paper_change), { onDismiss(); onChoosePaper() }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("notebookPaperChange"))
                            }
                        }
                        Text(stringResource(R.string.notebook_paper_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                    Group(R.string.reading_direction) {
                        Chips(
                            items = listOf("ltr", "rtl"),
                            selected = direction,
                            label = { stringResource(if (it == "rtl") R.string.right_to_left else R.string.left_to_right) },
                            tag = { "direction-$it" },
                        ) {
                            controller.setRightToLeft(it == "rtl")
                            direction = controller.state.direction
                        }
                        Text(stringResource(R.string.reading_direction_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                    // Page flow (PAG-09, #199): per notebook, synced.
                    Group(R.string.page_flow) {
                        Chips(
                            items = FlowDirection.entries.map { it.stored },
                            selected = flow.stored,
                            label = { stringResource(if (it == FlowDirection.Horizontal.stored) R.string.page_flow_horizontal else R.string.page_flow_vertical) },
                            tag = { "pageFlow-$it" },
                        ) { stored ->
                            controller.setFlowDirection(FlowDirection.entries.first { it.stored == stored })
                            flow = controller.state.flowDirection
                        }
                        Text(stringResource(R.string.page_flow_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                    if (openInRead != null) {
                        Group(R.string.read_mode_group) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 44.dp)
                                    .toggleable(value = readOnOpen, role = Role.Switch) { on ->
                                        onOpenInRead(on)
                                        readOnOpen = on
                                    }
                                    .testTag("notebookOpenInRead"),
                            ) {
                                Text(stringResource(R.string.cv_open_in_read), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.weight(1f))
                                InkSwitch(checked = readOnOpen, onCheckedChange = null)
                            }
                            Text(stringResource(R.string.open_in_read_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                        }
                    }
                    if (hasLiveMath) {
                        Group(R.string.live_math_group) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 44.dp)
                                    .toggleable(value = liveMath, role = Role.Switch) { on ->
                                        controller.setLiveMathMode(if (on) LiveMathMode.Notebook else LiveMathMode.Off)
                                        liveMath = controller.liveMathMode() == LiveMathMode.Notebook
                                    }
                                    .testTag("notebookLiveMath"),
                            ) {
                                Text(stringResource(R.string.live_math_every_page), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.weight(1f))
                                InkSwitch(checked = liveMath, onCheckedChange = null)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Group(title: Int, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Text(stringResource(title), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted, modifier = Modifier.semantics { heading() })
        content()
    }
}

@Composable
private fun Radio(label: Int, selected: Boolean, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .clip(RoundedCornerShape(10.dp))
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .testTag(tag),
    ) {
        InkRadio(selected = selected, onClick = null)
        Text(stringResource(label), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.padding(start = Spacing.s2))
    }
}
