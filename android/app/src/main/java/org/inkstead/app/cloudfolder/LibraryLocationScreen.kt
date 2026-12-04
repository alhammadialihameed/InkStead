// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.cloudfolder

import android.net.Uri
import android.util.Log
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.DrawableRes
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkTextField

/** What the folder picker was opened for. */
private enum class Pick { Open, New, Again }

/** Leaving the open cloud folder: for the library on this device, or for another folder. */
private sealed interface Leave {
    data object Device : Leave

    data class Open(val uri: String, val reason: Pick) : Leave
}

/**
 * Settings › Library location (M8, docs/cloud-folders.md): where the library is, opening or
 * making a library in a folder another app syncs, its status, and going back to the library on
 * this tablet. [onLibraryChanged] runs after another library was opened.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LibraryLocationScreen(onBack: () -> Unit, onLibraryChanged: () -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val location = CloudFolderSync.location
    var pick by rememberSaveable { mutableStateOf<Pick?>(null) }
    // The folder picked for Open or New, waiting for "Open this library?".
    var picked by rememberSaveable { mutableStateOf<String?>(null) }
    var pickedFor by rememberSaveable { mutableStateOf<Pick?>(null) }
    var name by rememberSaveable { mutableStateOf(CloudFolderText.DEFAULT_NAME) }
    var busy by rememberSaveable { mutableStateOf(false) }
    var failed by rememberSaveable { mutableStateOf(false) }
    // Flow 11 (Library A4): the folder was picked, but access to it wasn't given.
    var denied by rememberSaveable { mutableStateOf(false) }
    // Leaving a working copy whose changes aren't proven to be in the cloud folder asks first.
    var leaveAsk by remember { mutableStateOf<Leave?>(null) }
    // The switch that runs now, for Cancel while it waits for a check of the folder.
    var switching by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }
    // The person chose to leave without a copy, but something changed after the check: the copy was kept.
    var keptAfterCheck by remember { mutableStateOf(false) }
    var giveUp by remember { mutableStateOf<KeptCopy?>(null) }
    var giveUpFailed by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { CloudFolderSync.refreshKept() }

    BackHandler(enabled = !busy) { onBack() }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
        val reason = pick
        pick = null
        if (uri == null || reason == null) return@rememberLauncherForActivityResult
        if (reason == Pick.Again) {
            scope.launch { runCatching { CloudFolderSync.pickAgain(uri) }.onFailure { Log.w("Inkstead", "Pick again failed", it) } }
        } else {
            failed = false
            name = CloudFolderText.DEFAULT_NAME
            picked = uri.toString()
            pickedFor = reason
        }
    }

    fun launch(reason: Pick) {
        pick = reason
        runCatching { picker.launch(null) }.onFailure { pick = null }
    }

    fun open(uri: String, reason: Pick, keepPrevious: Boolean = false) {
        busy = true
        failed = false
        denied = false
        keptAfterCheck = false
        switching = scope.launch {
            runCatching { CloudFolderSync.open(Uri.parse(uri), if (reason == Pick.New) name else null, keepPrevious) }
                .onSuccess { kept ->
                    keptAfterCheck = kept && !keepPrevious
                    onLibraryChanged()
                }
                .onFailure {
                    Log.w("Inkstead", "Opening a library in a folder failed", it)
                    failed = it !is kotlinx.coroutines.CancellationException
                    denied = generateSequence(it) { e -> e.cause }.any { e -> e is SecurityException }
                }
            busy = false
        }
    }

    /** Leaves the open cloud folder; with [keep], its working copy is kept and listed (Ali's choice). */
    fun leave(action: Leave, keep: Boolean) {
        when (action) {
            Leave.Device -> {
                busy = true
                failed = false
                keptAfterCheck = false
                switching = scope.launch {
                    runCatching { CloudFolderSync.useDeviceLibrary(keepCopy = keep) }
                        .onSuccess { kept ->
                            keptAfterCheck = kept && !keep
                            onLibraryChanged()
                        }
                        .onFailure {
                            Log.w("Inkstead", "Going back to the library on this device failed", it)
                            if (it !is kotlinx.coroutines.CancellationException) failed = true
                        }
                    busy = false
                }
            }
            is Leave.Open -> open(action.uri, action.reason, keepPrevious = keep)
        }
    }

    /** Leaves at once only when the working copy is proven to be in the cloud folder; otherwise asks first. */
    fun tryLeave(action: Leave) {
        busy = true
        scope.launch {
            val proven = runCatching { CloudFolderSync.leaveCheck() }.getOrDefault(false)
            busy = false
            if (proven) leave(action, keep = false) else leaveAsk = action
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.location_title), style = MaterialTheme.typography.titleLarge) },
                navigationIcon = {
                    InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), { if (!busy) onBack() }, modifier = Modifier.testTag("locationBack"))
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = ink.surface,
                    titleContentColor = ink.onSurface,
                    navigationIconContentColor = ink.onSurface,
                ),
            )
        },
        containerColor = ink.surface,
    ) { padding ->
        Box(Modifier.padding(padding).fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(
                Modifier
                    .widthIn(max = 640.dp)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s4),
            ) {
                SectionTitle(stringResource(R.string.location_your_library), top = false)
                Card {
                    Place(location)
                    if (location != null) {
                        HorizontalDivider(color = ink.outline)
                        FolderStatus(location, onPickAgain = { launch(Pick.Again) })
                    }
                }

                Spacer(Modifier.height(Spacing.s6))
                Card {
                    NavRow(R.drawable.ic_folder, stringResource(R.string.location_open_folder), enabled = !busy, tag = "locationOpen") { launch(Pick.Open) }
                    HorizontalDivider(color = ink.outline)
                    NavRow(R.drawable.ic_plus, stringResource(R.string.location_new_folder), enabled = !busy, tag = "locationNew") { launch(Pick.New) }
                    if (location != null) {
                        HorizontalDivider(color = ink.outline)
                        NavRow(R.drawable.ic_device, stringResource(R.string.location_use_device), enabled = !busy, tag = "locationUseDevice") {
                            tryLeave(Leave.Device)
                        }
                    }
                }
                val keptCopies = CloudFolderSync.kept
                val keptUnreadable = CloudFolderSync.keptUnreadable
                if (keptCopies.isNotEmpty() || keptUnreadable) {
                    SectionTitle(stringResource(R.string.location_kept_title))
                    if (keptUnreadable) {
                        // Never shown as empty: the list is still on this device, set aside.
                        Text(
                            stringResource(R.string.location_kept_unreadable),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.danger,
                            modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, bottom = Spacing.s2).testTag("locationKeptUnreadable"),
                        )
                    }
                    if (keptCopies.isNotEmpty()) {
                        Card {
                            keptCopies.forEachIndexed { i, copy ->
                                if (i > 0) HorizontalDivider(color = ink.outline)
                                KeptRow(copy, onGiveUp = { giveUp = copy })
                            }
                        }
                    }
                    Footer(stringResource(R.string.location_kept_footer))
                }
                if (busy) {
                    Row(Modifier.padding(Spacing.s4), verticalAlignment = Alignment.CenterVertically) {
                        CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = ink.accent)
                        Text(
                            stringResource(if (CloudFolderSync.waitingForRun) R.string.location_waiting_check else R.string.location_opening),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                            modifier = Modifier.padding(start = Spacing.s2).weight(1f),
                        )
                        // Only while it waits: nothing has changed yet, and Cancel changes nothing.
                        if (CloudFolderSync.waitingForRun) {
                            InkButton(
                                stringResource(R.string.cancel),
                                {
                                    switching?.cancel()
                                    busy = false
                                },
                                style = InkButtonStyle.Quiet,
                                modifier = Modifier.testTag("locationCancelWait"),
                            )
                        }
                    }
                }
                if (keptAfterCheck) {
                    Text(
                        stringResource(R.string.location_kept_after_check),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurface,
                        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s2).testTag("locationKeptAfterCheck"),
                    )
                }
                if (failed) {
                    Text(
                        stringResource(if (denied) R.string.location_denied else R.string.location_open_failed),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.danger,
                        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s2).testTag("locationFailed"),
                    )
                }
                if (giveUpFailed) {
                    Text(
                        stringResource(R.string.location_give_up_failed),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.danger,
                        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s2),
                    )
                }
                Footer(stringResource(R.string.location_footer))
                Footer(stringResource(R.string.location_footer_android))
            }
        }
    }

    val uri = picked
    val reason = pickedFor
    if (uri != null && reason != null) {
        InkAlertDialog(
            onDismissRequest = { picked = null },
            title = { Text(stringResource(R.string.location_confirm_title)) },
            text = {
                Column {
                    Text(stringResource(R.string.location_confirm_text))
                    if (reason == Pick.New) {
                        Spacer(Modifier.height(Spacing.s4))
                        InkTextField(name, { name = it }, stringResource(R.string.location_name_label), modifier = Modifier.fillMaxWidth().testTag("locationName"), keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done))
                    }
                }
            },
            confirmButton = {
                InkButton(stringResource(R.string.location_open), {
                        picked = null
                        // Another folder replaces the open one: that one is checked first, like leaving.
                        if (location != null) tryLeave(Leave.Open(uri, reason)) else open(uri, reason)
                    }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("confirm"))
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { picked = null }, style = InkButtonStyle.Quiet) },
        )
    }

    // Ali's choice: leaving with changes that may not be in the cloud folder asks first. The copy is kept, nothing
    // is deleted, and Stay and Leave both work.
    leaveAsk?.let { action ->
        InkAlertDialog(
            onDismissRequest = { leaveAsk = null },
            title = { Text(stringResource(R.string.location_leave_title)) },
            text = { Text(stringResource(R.string.location_leave_text)) },
            confirmButton = {
                InkButton(stringResource(R.string.location_leave), {
                        leaveAsk = null
                        leave(action, keep = true)
                    }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("locationLeave"))
            },
            dismissButton = {
                Row {
                    InkButton(stringResource(R.string.location_try_again), {
                            leaveAsk = null
                            tryLeave(action)
                        }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("locationLeaveRetry"))
                    InkButton(stringResource(R.string.location_stay), { leaveAsk = null }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("locationStay"))
                }
            },
        )
    }

    giveUp?.let { copy ->
        InkAlertDialog(
            onDismissRequest = { giveUp = null },
            title = { Text(stringResource(R.string.location_give_up_title)) },
            text = { Text(stringResource(R.string.location_give_up_text)) },
            confirmButton = {
                InkButton(stringResource(R.string.location_give_up), {
                        giveUp = null
                        giveUpFailed = false
                        scope.launch {
                            giveUpFailed = try {
                                !CloudFolderSync.giveUpAccess(copy)
                            } catch (_: MirrorBusy) {
                                true
                            }
                        }
                    }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("locationGiveUpConfirm"))
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { giveUp = null }, style = InkButtonStyle.Quiet) },
        )
    }
}

/** A working copy that was kept: its name, whether Inkstead still has access to its folder, and Give up access. */
@Composable
private fun KeptRow(copy: KeptCopy, onGiveUp: () -> Unit) {
    val ink = LocalInkColors.current
    Column(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag("locationKept"),
    ) {
        // Isolated, so a Latin folder name keeps its order in Arabic.
        Text("⁨${copy.location.name}⁩", style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
        Text(
            stringResource(if (copy.permissionKept) R.string.location_kept_access else R.string.location_kept_no_access),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
        )
        if (copy.permissionKept) {
            InkButton(
                stringResource(R.string.location_give_up),
                onGiveUp,
                style = InkButtonStyle.Quiet,
                modifier = Modifier.padding(top = Spacing.s2).testTag("locationGiveUp"),
            )
        }
    }
}

/** "On this tablet", or the folder's name with the app it belongs to below it. */
@Composable
private fun Place(location: LibraryLocation?) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .semantics(mergeDescendants = true) {}
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag("locationPlace"),
    ) {
        Icon(
            painterResource(if (location == null) R.drawable.ic_device else R.drawable.ic_folder),
            contentDescription = null,
            tint = ink.accent,
            modifier = Modifier.size(22.dp),
        )
        Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
            if (location == null) {
                Text(stringResource(R.string.location_on_device), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            } else {
                // Isolated, so a Latin folder name keeps its order in Arabic.
                Text("\u2068${location.name}\u2069", style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                location.provider?.let {
                    Text("\u2068$it\u2069", style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
            }
        }
    }
}

/** The status line and Check now, or the lost access and Pick it again. */
@Composable
private fun FolderStatus(location: LibraryLocation, onPickAgain: () -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val state = CloudFolderSync.state
    Column(Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s3)) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.semantics(mergeDescendants = true) {}) {
            Icon(
                painterResource(
                    when (state) {
                        FolderState.UpToDate -> R.drawable.ic_synced
                        is FolderState.Waiting, is FolderState.Checking -> R.drawable.ic_syncing
                        FolderState.Unreachable -> R.drawable.ic_alert
                    },
                ),
                contentDescription = null,
                tint = if (state == FolderState.Unreachable) ink.danger else ink.onSurfaceMuted,
                modifier = Modifier.size(18.dp),
            )
            Text(
                statusText(state, location.provider),
                style = MaterialTheme.typography.bodyMedium,
                color = if (state == FolderState.Unreachable) ink.danger else ink.onSurfaceMuted,
                modifier = Modifier.padding(start = Spacing.s2).testTag("locationStatus"),
            )
        }
        Spacer(Modifier.height(Spacing.s3))
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (state == FolderState.Unreachable) {
                InkButton(stringResource(R.string.location_choose_again), onPickAgain, modifier = Modifier.testTag("locationPickAgain"))
            } else {
                InkButton(stringResource(R.string.location_check_now), { scope.launch { CloudFolderSync.checkNow() } }, style = InkButtonStyle.Secondary, enabled = !CloudFolderSync.checking, modifier = Modifier.testTag("locationCheckNow"))
                if (CloudFolderSync.checking) {
                    CircularProgressIndicator(Modifier.padding(start = Spacing.s3).size(20.dp), strokeWidth = 2.dp, color = ink.accent)
                }
            }
        }
    }
}

@Composable
private fun statusText(state: FolderState, provider: String?): String = when (state) {
    FolderState.UpToDate -> stringResource(R.string.location_up_to_date)
    is FolderState.Waiting -> {
        val files = pluralStringResource(R.plurals.location_files, state.count, state.count)
        if (provider != null) stringResource(R.string.location_waiting_from, files, "\u2068$provider\u2069") else stringResource(R.string.location_waiting, files)
    }
    is FolderState.Checking -> pluralStringResource(R.plurals.location_checking, state.count, state.count)
    FolderState.Unreachable -> stringResource(R.string.location_unreachable)
}

@Composable
private fun Card(content: @Composable () -> Unit) {
    Surface(color = LocalInkColors.current.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun SectionTitle(text: String, top: Boolean = true) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = if (top) Spacing.s6 else 0.dp, bottom = Spacing.s2),
    )
}

@Composable
private fun Footer(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.bodySmall,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s3),
    )
}

@Composable
private fun NavRow(@DrawableRes icon: Int, title: String, enabled: Boolean, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
        Text(title, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f).padding(start = Spacing.s3))
    }
}
