// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository

/** True inside the tablet frame, whose rail has New (P3): the folder toolbar then shows none. */
val LocalNewInRail = androidx.compose.runtime.staticCompositionLocalOf { false }

/**
 * The top of the tablet's navigation rail (#253, Android `library`): which library is open
 * ("My library · On this tablet"), which opens the libraries, then the extended FAB "New"
 * (decision P3 A: New is a FAB on Android, in the rail header on tablets). Its menu has the items
 * of the library's New menu, in the same order; a pick is made in the folder on screen.
 */
@Composable
fun RailHeader(
    repository: InkRepository,
    folder: String,
    onOpenLibraries: (() -> Unit)?,
    onNew: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    val current = java.io.File(repository.libraryRoot).absolutePath
    val own = java.io.File(repository.ownLibraryPath).absolutePath == current
    var sharedName by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(current, repository.librarySwitches) {
        sharedName = if (own) {
            null
        } else {
            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                val dir = repository.sharedLibrariesDir ?: return@withContext null
                runCatching { org.inkstead.app.collab.CollabBridge.support?.librariesIn(dir.absolutePath) }.getOrNull()
                    ?.firstOrNull { java.io.File(it.path).absolutePath == current }?.name
            }
        }
    }
    Column(Modifier.padding(start = Spacing.s3, end = Spacing.s3, top = Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Size.hitTarget)
                .clip(RoundedCornerShape(12.dp))
                .then(if (onOpenLibraries != null) Modifier.clickable(role = Role.Button, onClick = onOpenLibraries) else Modifier)
                .padding(horizontal = Spacing.s2, vertical = Spacing.s1)
                .testTag("railLibrary"),
        ) {
            Box(Modifier.size(32.dp).background(ink.surfaceSunken, RoundedCornerShape(8.dp)), contentAlignment = Alignment.Center) {
                Icon(painterResource(if (own) R.drawable.ic_book else R.drawable.ic_share), contentDescription = null, tint = ink.accent, modifier = Modifier.size(18.dp))
            }
            Column(Modifier.weight(1f)) {
                Text(
                    if (own) stringResource(R.string.collab_my_library) else sharedName ?: stringResource(R.string.collab_shared_section),
                    style = MaterialTheme.typography.titleSmall,
                    color = ink.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    if (own) libraryPlace(repository.inCloudFolder) else stringResource(R.string.collab_shared_section),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            if (onOpenLibraries != null) {
                Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
            }
        }
        var menu by remember { mutableStateOf(false) }
        val newLabel = stringResource(R.string.new_action)
        Box {
            ExtendedFloatingActionButton(
                onClick = { menu = true },
                containerColor = ink.accentContainer,
                contentColor = ink.onAccentContainer,
                icon = { Icon(painterResource(R.drawable.ic_plus), contentDescription = null) },
                text = { Text(stringResource(R.string.new_action), maxLines = 1) },
                // The same tag as the phone's FAB and the toolbar's New: one New on each screen.
                // One button named New for TalkBack (the label is also its text).
                // The tag goes first: clearAndSetSemantics clears what comes after it.
                modifier = Modifier
                    .testTag("newButton")
                    .clearAndSetSemantics {
                        contentDescription = newLabel
                        role = androidx.compose.ui.semantics.Role.Button
                        onClick { menu = true; true }
                    },
            )
            InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                listOf(
                    Triple("Notebook", R.string.kind_notebook, R.drawable.ic_notebook),
                    Triple("Note", R.string.kind_note, R.drawable.ic_note),
                    Triple("Folder", R.string.kind_folder, R.drawable.ic_folder),
                ).forEach { (kind, label, icon) ->
                    DropdownMenuItem(
                        text = { Text(stringResource(label)) },
                        leadingIcon = { Icon(painterResource(icon), contentDescription = null) },
                        onClick = {
                            menu = false
                            onNew(kind)
                        },
                        modifier = Modifier.testTag("new-$kind"),
                    )
                }
                org.inkstead.app.scan.LocalScan.current?.let { scan ->
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.scan_new)) },
                        leadingIcon = { Icon(painterResource(R.drawable.ic_scan), contentDescription = null) },
                        onClick = {
                            menu = false
                            scan.start(org.inkstead.app.scan.ScanOrigin.Library(folder), null)
                        },
                        modifier = Modifier.testTag("new-Scan"),
                    )
                }
                org.inkstead.app.knowledge.KnowledgeNewMenuEntries(folder) { menu = false }
                org.inkstead.app.canvas.NewCanvasMenuItems { kind ->
                    menu = false
                    onNew(kind.name)
                }
            }
        }
    }
}
