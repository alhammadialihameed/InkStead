// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.TagActions
import org.inkstead.app.library.TagCount
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkListMenu
import org.inkstead.inkdesign.InkMenuItem
import org.inkstead.inkdesign.InkTextField

/** Dialog for renaming a tag and its descendants across the library (Flow 3). */
@Composable
fun RenameTagDialog(
    initialTag: String,
    onDismiss: () -> Unit,
    onConfirm: (String) -> Unit,
) {
    var input by remember(initialTag) { mutableStateOf(initialTag) }
    val cleaned = TagActions.clean(input)
    val valid = TagActions.isValid(cleaned) && !cleaned.equals(TagActions.clean(initialTag), ignoreCase = true)
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.tag_rename_title)) },
        text = {
            InkTextField(
                value = input,
                onValueChange = { input = it },
                label = stringResource(R.string.tag_field_label),
                hint = stringResource(R.string.tag_rename_hint),
                modifier = Modifier.fillMaxWidth().testTag("tagRenameField"),
            )
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.rename),
                { onConfirm(cleaned) },
                style = InkButtonStyle.Quiet,
                enabled = valid,
                modifier = Modifier.testTag("tagRenameConfirm"),
            )
        },
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
        },
    )
}

/** Sheet for picking a destination tag to merge [sourceTag] into (Flow 3). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MergeTagSheet(
    sourceTag: String,
    allTags: List<TagCount>,
    onDismiss: () -> Unit,
    onMerge: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    val targets = remember(sourceTag, allTags) { TagActions.mergeTargets(sourceTag, allTags) }
    InkBottomSheet(onDismissRequest = onDismiss, modifier = Modifier.testTag("mergeTagSheet")) {
        Column(Modifier.fillMaxWidth().padding(bottom = Spacing.s4)) {
            Text(
                stringResource(R.string.tag_merge_title),
                style = MaterialTheme.typography.titleLarge,
                color = ink.onSurface,
                modifier = Modifier.padding(horizontal = Spacing.s6).semantics { heading() },
            )
            Text(
                stringResource(R.string.tag_merge_subtitle, isolate("#$sourceTag")),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s6, vertical = Spacing.s2),
            )
            HorizontalDivider(color = ink.outline)
            if (targets.isEmpty()) {
                Text(
                    stringResource(R.string.tag_merge_empty),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(Spacing.s6),
                )
            } else {
                LazyColumn(Modifier.heightIn(max = 360.dp)) {
                    items(targets, key = { it.tag }) { target ->
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = Size.hitTarget)
                                .clickable(role = Role.Button) { onMerge(target.tag) }
                                .padding(horizontal = Spacing.s6)
                                .testTag("mergeTarget-${target.tag}"),
                        ) {
                            Icon(painterResource(R.drawable.ic_tag), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
                            Text(
                                isolate("#" + target.tag),
                                style = MaterialTheme.typography.bodyLarge,
                                color = ink.onSurface,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f).padding(horizontal = Spacing.s3),
                            )
                            Text(
                                target.count.toString(),
                                style = MaterialTheme.typography.labelLarge,
                                color = ink.onSurfaceMuted,
                            )
                        }
                        HorizontalDivider(color = ink.outline, modifier = Modifier.padding(start = Spacing.s6))
                    }
                }
            }
            Row(
                Modifier.fillMaxWidth().padding(horizontal = Spacing.s6, vertical = Spacing.s2),
                horizontalArrangement = Arrangement.End,
            ) {
                InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
            }
        }
    }
}

/**
 * Tag sheet opened from Note info (Flow 3): open notes with the tag, open Board view,
 * Rename tag…, Merge tags…, and Remove from this note.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TagActionSheet(
    tag: String,
    canMerge: Boolean,
    onDismiss: () -> Unit,
    onViewNotes: () -> Unit,
    onBoardView: () -> Unit,
    onRename: () -> Unit,
    onMerge: () -> Unit,
    onRemoveFromNote: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    InkBottomSheet(onDismissRequest = onDismiss, modifier = Modifier.testTag("tagActionSheet")) {
        Column(Modifier.fillMaxWidth().padding(bottom = Spacing.s4)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier.padding(horizontal = Spacing.s6, vertical = Spacing.s2),
            ) {
                Icon(painterResource(R.drawable.ic_tag), contentDescription = null, tint = ink.accent)
                Text(
                    isolate("#$tag"),
                    style = MaterialTheme.typography.titleLarge,
                    color = ink.onSurface,
                    modifier = Modifier.semantics { heading() },
                )
            }
            HorizontalDivider(color = ink.outline)
            TagSheetRow(R.drawable.ic_list, stringResource(R.string.tag_view_notes), "tagSheetView", onViewNotes)
            TagSheetRow(R.drawable.ic_grid, stringResource(R.string.tag_board_view), "tagSheetBoard", onBoardView)
            HorizontalDivider(color = ink.outline)
            TagSheetRow(R.drawable.ic_pencil, stringResource(R.string.tag_rename_action), "tagSheetRename", onRename)
            if (canMerge) {
                TagSheetRow(R.drawable.ic_tag, stringResource(R.string.tag_merge_action), "tagSheetMerge", onMerge)
            }
            if (onRemoveFromNote != null) {
                HorizontalDivider(color = ink.outline)
                TagSheetRow(
                    icon = R.drawable.ic_trash,
                    label = stringResource(R.string.tag_remove_from_note),
                    testTag = "tagSheetRemove",
                    danger = true,
                    onClick = onRemoveFromNote,
                )
            }
        }
    }
}

@Composable
private fun TagSheetRow(
    icon: Int,
    label: String,
    testTag: String,
    onClick: () -> Unit,
    danger: Boolean = false,
) {
    val ink = LocalInkColors.current
    val color = if (danger) ink.danger else ink.onSurface
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s6)
            .testTag(testTag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = if (danger) ink.danger else ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
        Text(label, style = MaterialTheme.typography.bodyLarge, color = color)
    }
}

/**
 * Board view for a tag's items (Flow 3): groups items by folder into scrollable columns of cards.
 * Notes in the board can be opened or have the tag removed directly.
 */
@Composable
fun TagBoardView(
    items: List<LibraryItem>,
    onOpen: (LibraryItem) -> Unit,
    onRemoveTag: ((LibraryItem) -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val columns = remember(items) {
        items.groupBy { it.parent }.entries.sortedBy { it.key.lowercase() }
    }
    Row(
        horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
        modifier = modifier
            .fillMaxSize()
            .horizontalScroll(rememberScrollState())
            .padding(Spacing.s4)
            .testTag("tagBoardView"),
    ) {
        columns.forEach { (folderPath, groupItems) ->
            Surface(
                color = ink.surfaceSunken,
                shape = RoundedCornerShape(14.dp),
                border = BorderStroke(1.dp, ink.outline),
                modifier = Modifier.width(280.dp),
            ) {
                Column(Modifier.padding(Spacing.s3).verticalScroll(rememberScrollState())) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier.padding(bottom = Spacing.s3),
                    ) {
                        Icon(painterResource(R.drawable.ic_folder), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
                        Text(
                            folderLabel(context, folderPath),
                            style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                            color = ink.onSurface,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            groupItems.size.toString(),
                            style = MaterialTheme.typography.labelMedium,
                            color = ink.onSurfaceMuted,
                        )
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        groupItems.forEach { item ->
                            TagBoardCard(
                                item = item,
                                onOpen = { onOpen(item) },
                                onRemoveTag = if (onRemoveTag != null && item.kind == ItemKind.Note) {
                                    { onRemoveTag(item) }
                                } else {
                                    null
                                },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun TagBoardCard(
    item: LibraryItem,
    onOpen: () -> Unit,
    onRemoveTag: (() -> Unit)?,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    var menuOpen by remember { mutableStateOf(false) }
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(12.dp),
        border = BorderStroke(1.dp, ink.outline),
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onOpen)
            .testTag("boardCard-${item.path}"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.padding(start = Spacing.s3, end = Spacing.s1, top = Spacing.s2, bottom = Spacing.s2),
        ) {
            Icon(
                painterResource(iconFor(item.kind, item.path)),
                contentDescription = null,
                tint = ink.accent,
                modifier = Modifier.size(18.dp),
            )
            Column(Modifier.weight(1f).padding(start = Spacing.s2)) {
                Text(
                    shownName(item),
                    style = MaterialTheme.typography.bodyLarge,
                    color = ink.onSurface,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                if (item.modifiedMs > 0L) {
                    Text(
                        formatDate(context, item.modifiedMs),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                    )
                }
            }
            if (onRemoveTag != null) {
                Box {
                    InkIconButton(
                        painterResource(R.drawable.ic_more),
                        stringResource(R.string.more_actions),
                        { menuOpen = true },
                        modifier = Modifier.testTag("boardCardMore-${item.path}"),
                    )
                    InkListMenu(
                        expanded = menuOpen,
                        onDismiss = { menuOpen = false },
                        items = listOf(
                            InkMenuItem.Action(
                                label = stringResource(R.string.tag_remove_from_note),
                                icon = painterResource(R.drawable.ic_trash),
                                danger = true,
                                onClick = {
                                    menuOpen = false
                                    onRemoveTag()
                                },
                            ),
                        ),
                    )
                }
            }
        }
    }
}
