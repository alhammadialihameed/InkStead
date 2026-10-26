// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.PermanentDrawerSheet
import androidx.compose.material3.PermanentNavigationDrawer
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.tooling.preview.Preview
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.NotebookEditorScreen

/** Picks the layout from the window size class and shows the app frame. */
@Composable
fun InksteadApp() {
    val context = LocalContext.current
    val repository = remember { InkRepository.forApp(context) }
    val layout = AppLayout.from(currentWindowAdaptiveInfo().windowSizeClass)
    CompositionLocalProvider(LocalInkRepository provides repository) {
        AppFrame(layout = layout, coreVersion = { CoreBridge.version })
    }
}

/**
 * The shared frame: a permanent sidebar on tablets, a bottom bar on phones, and the settings
 * screen over either. [coreVersion] is read only when Settings opens.
 */
@Composable
fun AppFrame(layout: AppLayout, coreVersion: () -> CoreBridge.Version) {
    val repository = LocalInkRepository.current ?: remember { InkRepository.inMemory() }
    var showSettings by rememberSaveable { mutableStateOf(false) }
    var openNotebook by rememberSaveable { mutableStateOf<String?>(null) }
    BackHandler(enabled = showSettings) { showSettings = false }

    openNotebook?.let { id ->
        NotebookHost(repository, id, onClose = { openNotebook = null })
        return
    }
    if (showSettings) {
        SettingsScreen(coreVersion = coreVersion(), onBack = { showSettings = false })
        return
    }
    val library: @Composable () -> Unit = { LibraryGrid(repository, onOpen = { openNotebook = it }) }
    when (layout) {
        AppLayout.Sidebar -> TabletFrame(library, onOpenSettings = { showSettings = true })
        AppLayout.BottomBar -> PhoneFrame(library, onOpenSettings = { showSettings = true })
    }
}

/** Opens the editor for one notebook and closes it (saving every page) when it leaves. */
@Composable
private fun NotebookHost(repository: InkRepository, notebookId: String, onClose: () -> Unit) {
    val controller = remember(notebookId) { runCatching { repository.openEditor(notebookId) }.getOrNull() }
    DisposableEffect(controller) {
        onDispose { controller?.close() }
    }
    if (controller == null) {
        BackHandler(onBack = onClose)
        PlaceholderScreen(text = stringResource(R.string.library_error))
        return
    }
    NotebookEditorScreen(controller = controller, onBack = onClose)
}

@Composable
private fun TabletFrame(library: @Composable () -> Unit, onOpenSettings: () -> Unit) {
    var selected by rememberSaveable { mutableStateOf(SidebarDestination.AllNotes) }
    val ink = LocalInkColors.current
    PermanentNavigationDrawer(
        drawerContent = {
            PermanentDrawerSheet(
                modifier = Modifier.width(InkTokens.Size.sidebarWidth).testTag("sidebar"),
                drawerContainerColor = ink.surface,
            ) {
                Sidebar(
                    selected = selected,
                    onSelect = { selected = it },
                    onOpenSettings = onOpenSettings,
                )
            }
        },
    ) {
        Scaffold(
            topBar = { FrameTopBar(title = stringResource(selected.label)) },
            containerColor = ink.surface,
        ) { padding ->
            Box(Modifier.padding(padding).fillMaxSize()) {
                if (selected == SidebarDestination.AllNotes) {
                    library()
                } else {
                    PlaceholderScreen()
                }
            }
        }
    }
}

@Composable
private fun PhoneFrame(library: @Composable () -> Unit, onOpenSettings: () -> Unit) {
    var selected by rememberSaveable { mutableStateOf(PhoneTab.Notes) }
    val ink = LocalInkColors.current
    Scaffold(
        topBar = {
            FrameTopBar(
                title = stringResource(if (selected == PhoneTab.Notes) R.string.all_notes else selected.label),
                onOpenSettings = onOpenSettings,
            )
        },
        bottomBar = {
            NavigationBar(modifier = Modifier.testTag("bottomBar"), containerColor = ink.surfaceRaised) {
                PhoneTab.entries.forEach { tab ->
                    NavigationBarItem(
                        selected = tab == selected,
                        onClick = { selected = tab },
                        icon = { Icon(painterResource(tab.icon), contentDescription = null) },
                        label = { Text(stringResource(tab.label)) },
                    )
                }
            }
        },
        containerColor = ink.surface,
    ) { padding ->
        Box(Modifier.padding(padding).fillMaxSize()) {
            if (selected == PhoneTab.Notes) library() else PlaceholderScreen()
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun FrameTopBar(title: String, onOpenSettings: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    TopAppBar(
        title = { Text(title, style = MaterialTheme.typography.titleLarge) },
        actions = {
            if (onOpenSettings != null) {
                IconButton(onClick = onOpenSettings) {
                    Icon(
                        painterResource(R.drawable.ic_settings),
                        contentDescription = stringResource(R.string.settings),
                    )
                }
            }
        },
        colors = TopAppBarDefaults.topAppBarColors(
            containerColor = ink.surface,
            titleContentColor = ink.onSurface,
            actionIconContentColor = ink.onSurface,
        ),
    )
}

@Preview(name = "Tablet", widthDp = 1280, heightDp = 800)
@Composable
private fun TabletPreview() {
    InksteadTheme { AppFrame(AppLayout.Sidebar) { CoreBridge.Version(CoreBridge.STUB_VERSION, false) } }
}

@Preview(name = "Phone, dark", widthDp = 390, heightDp = 844)
@Composable
private fun PhonePreview() {
    InksteadTheme(darkTheme = true) {
        AppFrame(AppLayout.BottomBar) { CoreBridge.Version(CoreBridge.STUB_VERSION, false) }
    }
}
