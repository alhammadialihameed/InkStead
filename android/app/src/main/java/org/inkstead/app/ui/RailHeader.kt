// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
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
import androidx.compose.ui.unit.sp
import androidx.compose.ui.text.font.FontWeight
import org.inkstead.app.lumen.shell.LocalDrawerAction
import org.inkstead.app.lumen.shell.LocalLumenShell
import org.inkstead.inkdesign.LumenBrandTile
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import kotlinx.coroutines.launch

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
    /** M8: the share sheet of the open library, in the library menu (flow 1, Ali 2026-11-26); null hides it. */
    onShareLibrary: (() -> Unit)? = null,
    /** False in the tablet's modal drawer, whose rail already has New (flow 1, Ali 2026-11-26). */
    showNew: Boolean = true,
) {
    val ink = LocalInkColors.current
    val context = androidx.compose.ui.platform.LocalContext.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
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
    // Flow 1 (`f1_library_switch`): the row opens the Libraries menu, with the libraries on this device.
    var switcher by remember { mutableStateOf(false) }
    var shared by remember { mutableStateOf<List<org.inkstead.app.collab.SharedLibrary>>(emptyList()) }
    LaunchedEffect(switcher) {
        if (!switcher) return@LaunchedEffect
        shared = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            val dir = repository.sharedLibrariesDir ?: return@withContext emptyList()
            runCatching { org.inkstead.app.collab.CollabBridge.support?.librariesIn(dir.absolutePath) }.getOrNull().orEmpty()
        }
    }
    fun open(path: String) {
        switcher = false
        scope.launch {
            runCatching { if (path == repository.ownLibraryPath) repository.openOwnLibrary() else repository.openExisting(path) }
                .onFailure { android.widget.Toast.makeText(context, R.string.collab_switch_failed, android.widget.Toast.LENGTH_LONG).show() }
        }
    }
    val lumen = LocalLumenShell.current
    Column(Modifier.padding(start = Spacing.s3, end = Spacing.s3, top = if (lumen) 4.dp else Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        Box {
        if (lumen) {
            Row(Modifier.fillMaxWidth().heightIn(min = 64.dp), verticalAlignment = Alignment.CenterVertically) {
                Row(
                    Modifier.weight(1f).heightIn(min = Size.hitTarget).clip(RoundedCornerShape(16.dp))
                        .then(if (onOpenLibraries != null) Modifier.clickable(role = Role.Button) { switcher = true } else Modifier)
                        .padding(start = 12.dp, end = 4.dp).testTag("railLibrary"),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    LumenBrandTile(36.dp)
                    Text(
                        if (own) stringResource(R.string.collab_my_library) else sharedName ?: stringResource(R.string.collab_shared_section),
                        style = MaterialTheme.typography.titleMedium.copy(fontSize = 18.sp),
                        fontWeight = FontWeight.Bold,
                        color = ink.onSurface,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                }
                LocalDrawerAction.current?.invoke()
            }
        } else {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = Size.hitTarget)
                    .clip(RoundedCornerShape(12.dp))
                    .then(if (onOpenLibraries != null) Modifier.clickable(role = Role.Button, onClick = { switcher = true }) else Modifier)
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
        }
        InkDropdownMenu(expanded = switcher, onDismissRequest = { switcher = false }, modifier = Modifier.testTag("librarySwitcher")) {
            Text(
                stringResource(R.string.collab_libraries),
                style = MaterialTheme.typography.labelLarge,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
            )
            val check: @Composable (Boolean) -> Unit = { on -> if (on) Icon(painterResource(R.drawable.ic_check), contentDescription = null) }
            DropdownMenuItem(
                text = { LibraryChoice(stringResource(R.string.collab_my_library), libraryPlace(repository.inCloudFolder)) },
                trailingIcon = { check(own) },
                onClick = { open(repository.ownLibraryPath) },
                modifier = Modifier.testTag("switchOwn"),
            )
            shared.forEach { lib ->
                DropdownMenuItem(
                    text = { LibraryChoice(lib.name, stringResource(R.string.collab_shared_section)) },
                    trailingIcon = { check(java.io.File(lib.path).absolutePath == current) },
                    onClick = { open(lib.path) },
                    modifier = Modifier.testTag("switch-${lib.name}"),
                )
            }
            androidx.compose.material3.HorizontalDivider()
            DropdownMenuItem(
                text = { Text(stringResource(R.string.lib_add_library)) },
                onClick = {
                    switcher = false
                    SettingsRequests.openPage(SettingsRequests.LOCATION)
                },
                modifier = Modifier.testTag("switchAdd"),
            )
            if (onShareLibrary != null) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.collab_share_library)) },
                    onClick = {
                        switcher = false
                        onShareLibrary()
                    },
                    modifier = Modifier.testTag("switchShare"),
                )
            }
            if (onOpenLibraries != null) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.lib_manage_libraries)) },
                    onClick = {
                        switcher = false
                        onOpenLibraries()
                    },
                    modifier = Modifier.testTag("switchManage"),
                )
            }
        }
        }
        if (showNew) RailNewButton(folder, onNew, compact = false)
    }
}

/**
 * New on a tablet (decision P3 A): the extended FAB in the drawer's header, or the 56 dp FAB in the collapsed rail. Its
 * menu has the items of the library's New menu, in the same order; a pick is made in the folder on screen.
 */
@Composable
fun RailNewButton(folder: String, onNew: (String) -> Unit, compact: Boolean, newTask: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    var menu by remember { mutableStateOf(false) }
    // T5 (Ali 2026-11-27): on Tasks the FAB adds a task at once, as the phone's does.
    val newLabel = stringResource(if (newTask != null) R.string.kb_new_task else R.string.new_action)
    val open: () -> Unit = { if (newTask != null) newTask() else menu = true }
    Box {
        // The same tag as the phone's FAB and the toolbar's New: one New on each screen.
        // One button named New for TalkBack (the label is also its text).
        // The tag goes first: clearAndSetSemantics clears what comes after it.
        val semantics = Modifier
            .testTag("newButton")
            .clearAndSetSemantics {
                contentDescription = newLabel
                role = androidx.compose.ui.semantics.Role.Button
                onClick { open(); true }
            }
        if (LocalLumenShell.current) {
            val eink = org.inkstead.app.design.LocalEink.current
            val shape = RoundedCornerShape(16.dp)
            androidx.compose.material3.FloatingActionButton(
                onClick = open,
                containerColor = ink.accentContainer,
                contentColor = ink.onAccentContainer,
                shape = shape,
                elevation = if (eink) androidx.compose.material3.FloatingActionButtonDefaults.elevation(0.dp, 0.dp, 0.dp, 0.dp)
                    else androidx.compose.material3.FloatingActionButtonDefaults.elevation(),
                modifier = semantics.then(if (eink) Modifier.border(1.5.dp, ink.onSurface, shape) else Modifier),
            ) {
                Row(
                    if (compact) Modifier else Modifier.padding(start = 16.dp, end = 20.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(painterResource(R.drawable.ic_pencil), contentDescription = null, modifier = Modifier.size(24.dp))
                    if (!compact) Text(newLabel, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                }
            }
        } else if (compact) {
            // The collapsed rail's 56 dp FAB (flow 1, Ali 2026-11-26), its menu dropping below it.
            androidx.compose.material3.FloatingActionButton(
                onClick = open,
                containerColor = ink.accentContainer,
                contentColor = ink.onAccentContainer,
                shape = RoundedCornerShape(16.dp),
                modifier = semantics,
            ) { Icon(painterResource(R.drawable.ic_plus), contentDescription = null) }
        } else {
            ExtendedFloatingActionButton(
                onClick = open,
                containerColor = ink.accentContainer,
                contentColor = ink.onAccentContainer,
                icon = { Icon(painterResource(R.drawable.ic_plus), contentDescription = null) },
                text = { Text(newLabel, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis) },
                modifier = semantics,
            )
        }
        // Lumen: in the drawer the menu is as wide as the drawer's rows (the drawer less the header's margins), so the
        // count of the place under it (All notes "1") no longer shows past the menu's end edge.
        val lumenDrawer = !compact && org.inkstead.app.lumen.shell.LocalLumenShell.current
        val menuWidth = if (lumenDrawer) Modifier.width(org.inkstead.app.lumen.shell.LumenShellSize.drawer - Spacing.s3 * 2) else Modifier
        // The Lumen shell with the Lumen library: the library's own New menu, in the board's order. A pick goes to the
        // library on screen through LibraryNewRequest, as the other items here do.
        val lumenMenu = org.inkstead.app.lumen.shell.LocalLumenShell.current && LocalAppSettings.current?.lumen?.library == true
        if (lumenMenu) {
            InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }, modifier = menuWidth.testTag("railNewMenu")) {
                LumenNewMenuEntries(
                    folder,
                    onDone = { menu = false },
                    onNew = { kind -> onNew(kind.name) },
                    onNewCanvas = { kind -> onNew(kind.name) },
                    onImport = { onNew("Import") },
                )
            }
        } else InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }, modifier = menuWidth) {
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
            // DOC-16 (f4-m12 "Save a web page"): New › Web page asks how to keep it.
            DropdownMenuItem(
                text = { Text(stringResource(R.string.web_new_page)) },
                leadingIcon = { Icon(painterResource(R.drawable.ic_globe), contentDescription = null) },
                onClick = {
                    menu = false
                    org.inkstead.app.document.WebPageAsk.open()
                },
                modifier = Modifier.testTag("new-WebPage"),
            )
            org.inkstead.app.knowledge.KnowledgeNewMenuEntries(folder) { menu = false }
            org.inkstead.app.canvas.NewCanvasMenuItems { kind ->
                menu = false
                onNew(kind.name)
            }
        }
    }
}

/** A library in the Libraries menu: its name and, under it, where it is. */
@Composable
private fun LibraryChoice(name: String, where: String) {
    Column {
        Text(name, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(where, style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}
