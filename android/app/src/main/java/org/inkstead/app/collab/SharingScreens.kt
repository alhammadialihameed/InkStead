// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.collab

import org.inkstead.inkdesign.InkFilterChip
import android.content.Context
import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.ui.platform.LocalConfiguration
import org.inkstead.inkdesign.LumenBrandTile
import org.inkstead.inkdesign.LumenSettingsTile
import org.inkstead.inkdesign.LumenTileHue
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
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
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.Transport
import org.inkstead.app.library.TransportText
import org.inkstead.app.lumen.library.overview
import org.inkstead.app.lumen.extras.LumenPage
import org.inkstead.app.lumen.extras.TonalAction
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import org.inkstead.app.library.SortOrder
import org.inkstead.app.library.ItemKind
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.library.SYNC_PLATFORM
import org.inkstead.app.library.SyncErrors
import org.inkstead.app.ui.ConfirmDialog
import org.inkstead.app.ui.formatDate
import org.inkstead.app.ui.isolate
import java.io.File
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSwitch
import org.inkstead.inkdesign.InkTextField

/*
 * The screens of sharing (M8, SYN-24 and SYN-25, docs/collaboration.md 2 and 3): the list of
 * libraries on this device, joining with an invite link, the share sheet of the open library and
 * "Share with people…" for a folder, note or notebook.
 */

/** An invite link that came in through `inkstead://join?…`, waiting for the frame. */
object PendingInvite {
    var link by mutableStateOf<String?>(null)
}

/**
 * What the frame shows for collaboration, and the item menus' way to it. One per frame; the
 * screens are full screen ([librariesOpen], [joinLink]) or sheets over whatever is on screen.
 */
@Stable
class CollabActions(val support: CollabSupport) {
    var librariesOpen by mutableStateOf(false)

    /** Non-null opens the join screen with this link in the field. */
    var joinLink by mutableStateOf<String?>(null)

    var shareSheetOpen by mutableStateOf(false)

    /** The folder, note or notebook to share, while its dialog is open. */
    var sharing by mutableStateOf<LibraryItem?>(null)

    fun share(item: LibraryItem) {
        sharing = item
    }
}

/** The collaboration actions of the app frame; null when this build has no collaboration. */
val LocalCollab = staticCompositionLocalOf<CollabActions?> { null }

/** A failure as the screens say it: the core's sentence when there is one. */
fun collabError(context: Context, e: Throwable): String =
    SyncErrors.clean(e.message)?.let { context.getString(R.string.collab_failed, it) } ?: context.getString(R.string.collab_failed_unknown)

@Composable
fun roleLabel(role: MemberRole): String = stringResource(
    when (role) {
        MemberRole.Owner -> R.string.collab_role_owner
        MemberRole.Admin -> R.string.collab_role_admin
        MemberRole.Editor -> R.string.collab_role_editor
        MemberRole.Reader -> R.string.collab_role_reader
    },
)

private fun roleLabel(context: Context, role: MemberRole): String = context.getString(
    when (role) {
        MemberRole.Owner -> R.string.collab_role_owner
        MemberRole.Admin -> R.string.collab_role_admin
        MemberRole.Editor -> R.string.collab_role_editor
        MemberRole.Reader -> R.string.collab_role_reader
    },
)

/** An empty folder the core did not use goes again; a folder with a library in it stays. */
private fun dropIfEmpty(dir: File) {
    if (dir.isDirectory && dir.list()?.isEmpty() == true) dir.delete()
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CollabScaffold(title: String, onBack: () -> Unit, snackbar: SnackbarHostState, tag: String, home: Boolean = false, content: @Composable ColumnScope.() -> Unit) {
    val ink = LocalInkColors.current
    val canvas = ink.surface
    val inset = if (home && LocalConfiguration.current.screenWidthDp >= 600) 32.dp else Spacing.s4
    if (home) {
        LumenPage(title, onBack, "${tag}Back", snackbar = snackbar) {
            Column(
                Modifier.fillMaxSize().testTag(tag).verticalScroll(rememberScrollState())
                    .padding(horizontal = inset, vertical = Spacing.s3),
                content = content,
            )
        }
        return
    }
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(title, style = MaterialTheme.typography.titleLarge) },
                navigationIcon = {
                    InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), onBack, modifier = Modifier.testTag("${tag}Back"))
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = canvas,
                    titleContentColor = ink.onSurface,
                    navigationIconContentColor = ink.onSurface,
                ),
            )
        },
        snackbarHost = { SnackbarHost(snackbar) },
        containerColor = canvas,
    ) { padding ->
        Box(Modifier.padding(padding).fillMaxSize().testTag(tag), contentAlignment = Alignment.TopCenter) {
            Column(
                Modifier
                    .widthIn(max = 640.dp)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = inset, vertical = Spacing.s4),
            ) { content() }
        }
    }
}

@Composable
private fun Card(content: @Composable () -> Unit) {
    Surface(color = LocalInkColors.current.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun SectionTitle(text: String) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier
            .padding(start = Spacing.s4, top = Spacing.s6, bottom = Spacing.s2)
            .semantics { heading() },
    )
}

/**
 * The libraries on this device: "My library" and those in the shared-libraries folder. Tapping
 * one makes it the open library; nothing moves on disk.
 */
@Composable
fun LibrariesScreen(repository: InkRepository, actions: CollabActions, onBack: () -> Unit, onLibraryChanged: () -> Unit) {
    val lumen = LocalAppSettings.current?.lumen?.share == true
    if (lumen && org.inkstead.app.design.LocalAppLocked.current) return
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }
    var shared by remember(repository.librarySwitches) { mutableStateOf<List<SharedLibrary>?>(null) }
    var readFailed by remember { mutableStateOf(false) }
    var retry by remember { mutableStateOf(0) }
    var opening by remember { mutableStateOf<String?>(null) }
    BackHandler(onBack = onBack)
    LaunchedEffect(repository.librarySwitches, repository.revision, retry) {
        val dir = repository.sharedLibrariesDir
        if (dir == null) {
            if (lumen) shared = emptyList()
            return@LaunchedEffect
        }
        readFailed = false
        shared = runCatching { withContext(Dispatchers.IO) { actions.support.librariesIn(dir.absolutePath) } }
            .onFailure { readFailed = lumen }.getOrDefault(emptyList())
    }
    val current = File(repository.libraryRoot).absolutePath

    fun open(path: String) {
        if (opening != null || File(path).absolutePath == current) return
        opening = path
        scope.launch {
            runCatching {
                if (path == repository.ownLibraryPath) repository.openOwnLibrary() else repository.openExisting(path)
            }
                .onSuccess { onLibraryChanged() }
                .onFailure { snackbar.showSnackbar(uiResources.getString(R.string.collab_switch_failed)) }
            opening = null
        }
    }

    val mountService = if (lumen && repository.ready) remember(repository, repository.librarySwitches, actions.support) {
        runCatching { actions.support.service(repository.library) }.getOrNull()
    } else null
    val title = if (lumen) R.string.collab_share_link else R.string.collab_libraries
    val membership = if (mountService != null && canReviewSharing(repository.syncStatus)) {
        repository.overview(mountService, repository.membersRevision, actions.shareSheetOpen) {
            mountService.myRole()?.let { role ->
                Membership(role, mountService.members().filterNot { it.thisPerson })
            }
        }?.getOrNull()
    } else null
    val personal = if (mountService != null) {
        repository.overview(mountService, repository.membersRevision, actions.shareSheetOpen) {
            !mountService.isShared()
        }?.getOrNull() == true
    } else false
    val own = File(repository.ownLibraryPath).absolutePath == current
    CollabScaffold(stringResource(title), onBack, snackbar, tag = "libraries", home = lumen) {
        if (lumen) {
            ShareHome(repository, actions, mountService)
            ShareHeading(stringResource(R.string.collab_libraries))
        }
        val mine: @Composable () -> Unit = {
            LibraryRow(
                name = stringResource(R.string.collab_my_library),
                icon = R.drawable.ic_book,
                current = own,
                membership = membership.takeIf { own },
                onlyMe = own && personal,
                busy = opening == repository.ownLibraryPath,
                onClick = { open(repository.ownLibraryPath) },
                tag = "libraryMine",
            )
        }
        if (!lumen) {
            Card { mine() }
            SectionTitle(stringResource(R.string.collab_shared_section))
        }
        Card {
            if (lumen) mine()
            val list = shared
            when {
                readFailed -> {
                    Text(stringResource(R.string.kb_action_failed), modifier = Modifier.padding(Spacing.s4))
                    InkButton(stringResource(R.string.kb_try_again), { retry++ })
                }
                list == null && lumen -> org.inkstead.inkdesign.InkProgress(stringResource(R.string.round7_reading), null)
                list == null -> Spacer(Modifier.height(Size.hitTarget))
                list.isEmpty() -> if (!lumen) Text(
                    stringResource(R.string.collab_no_shared),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(Spacing.s4),
                )
                else -> list.forEachIndexed { i, lib ->
                    if (i > 0 || lumen) HorizontalDivider(color = ink.outline)
                    LibraryRow(
                        name = lib.name,
                        icon = R.drawable.ic_share,
                        current = File(lib.path).absolutePath == current,
                        membership = membership.takeIf { File(lib.path).absolutePath == current },
                        busy = opening == lib.path,
                        onClick = { open(lib.path) },
                        tag = "library-${lib.name}",
                    )
                    // A mount of it in My library, while that is the open one.
                    if (File(repository.ownLibraryPath).absolutePath == current && (!lumen || mountService != null)) {
                        androidx.compose.material3.TextButton(
                            onClick = {
                                val service = mountService ?: runCatching { actions.support.service(repository.library) }.getOrNull()
                                scope.launch {
                                    val done = runCatching {
                                        withContext(Dispatchers.IO) {
                                            service?.addLibraryMount("", lib.id, lib.name)
                                        }
                                    }
                                    repository.changed()
                                    snackbar.showSnackbar(
                                        done.fold({ uiResources.getString(R.string.collab_mount_added, lib.name) }, { collabError(context, it) }),
                                    )
                                }
                            },
                            modifier = Modifier.padding(start = Spacing.s4).testTag("mount-library-${lib.name}"),
                        ) { Text(stringResource(R.string.collab_mount_in_mine)) }
                    }
                }
            }
        }
        Spacer(Modifier.height(if (lumen) Spacing.s3 else Spacing.s6))
        if (lumen) {
            val available = mountService != null && canReviewSharing(repository.syncStatus)
            val folders = if (available && repository.sharedLibrariesDir != null) {
                repository.overview {
                    listFolder("", SortOrder.Default).filter {
                        it.kind == ItemKind.Folder && !it.encrypted && CollabText.canShareItem(it)
                    }
                }?.getOrNull().orEmpty()
            } else emptyList()
            var picking by remember(repository.librarySwitches, repository.encryptionRevision) { mutableStateOf(false) }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                if (folders.isNotEmpty()) InkButton(
                    stringResource(if (picking) R.string.cancel else R.string.lumen_share_folder), { picking = !picking },
                    icon = painterResource(R.drawable.ic_folder), modifier = Modifier.testTag("shareFolder"),
                )
                if (repository.sharedLibrariesDir != null) TonalAction(
                    stringResource(R.string.collab_join_with_link), { actions.joinLink = "" },
                    Modifier.testTag("joinWithLink"), R.drawable.ic_link,
                )
                if (available) InkButton(
                    stringResource(R.string.collab_share_title), { actions.shareSheetOpen = true },
                    style = InkButtonStyle.Quiet, modifier = Modifier.testTag("shareLibrary"),
                )
            }
            if (picking && folders.isNotEmpty()) Card {
                LazyColumn(Modifier.fillMaxWidth().heightIn(max = 320.dp)) {
                    items(folders, key = { it.path }) { folder ->
                        org.inkstead.app.lumen.sync.LumenSyncRow(
                            R.drawable.ic_folder, LumenTileHue.Blue,
                            { picking = false; actions.share(folder) }, Modifier.testTag("shareFolderItem"),
                        ) { Text(isolate(folder.name)) }
                    }
                }
            }
            if (membership != null && membership.others.isNotEmpty()) {
                ShareHeading(stringResource(membership.heading))
                Card {
                    Row(
                        Modifier.fillMaxWidth().padding(Spacing.s4).testTag("shareParticipants"),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    ) {
                        LumenSettingsTile(painterResource(R.drawable.ic_book), membership.hue)
                        Column(Modifier.weight(1f)) {
                            val name = if (own) stringResource(R.string.collab_my_library)
                                else shared?.find { File(it.path).absolutePath == current }?.name
                            Text(name ?: stringResource(R.string.collab_people), style = MaterialTheme.typography.titleMedium)
                            Text(membership.others.joinToString { isolate(it.name) },
                                style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted,
                                maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy((-6).dp)) {
                            membership.others.take(3).forEach { PeerAvatar(it.name, it.color, size = 36) }
                        }
                    }
                }
            }
            org.inkstead.app.ui.rememberExchange(repository)?.let { exchange ->
                ShareHeading(stringResource(R.string.round7_copy))
                Card { SendCopy(repository, exchange) }
            }
        } else Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            InkButton(stringResource(R.string.collab_share_library), { actions.shareSheetOpen = true }, modifier = Modifier.testTag("shareLibrary"))
            InkButton(stringResource(R.string.collab_join_with_link), { actions.joinLink = "" }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("joinWithLink"))
        }
    }
}

internal data class Membership(val role: MemberRole, val others: List<Member>) {
    val heading get() = if (role == MemberRole.Owner) R.string.lumen_share_by_me else R.string.lumen_share_with_me
    val hue get() = if (role == MemberRole.Owner) LumenTileHue.Teal else LumenTileHue.Purple
}

@Composable
private fun ShareHeading(text: String) {
    Text(text, Modifier.padding(top = Spacing.s4, bottom = Spacing.s2).semantics { heading() },
        style = MaterialTheme.typography.titleLarge, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold, color = LocalInkColors.current.onSurface)
}

internal fun canReviewSharing(status: SyncStatus): Boolean =
    status.isOn && !status.secretsMissing && !status.secretsUnavailable &&
        (TransportText.serverOf(status) != null || Transport.Lan in status.transports)

@Composable
private fun ShareHome(repository: InkRepository, actions: CollabActions, service: CollabService?) {
    val ink = LocalInkColors.current
    Column(Modifier.fillMaxWidth().testTag("shareHome"), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        if (service != null && canReviewSharing(repository.syncStatus)) {
            var retry by remember { mutableStateOf(0) }
            // Refresh independently of member notifications, which the refresh itself may emit.
            var refreshed by remember(service, retry) { mutableStateOf<Boolean?>(null) }
            LaunchedEffect(service, retry) {
                refreshed = runCatching {
                    withContext(Dispatchers.IO) {
                        if (service.myRole()?.canManage == true) service.checkJoinRequests()
                    }
                }.isSuccess
            }
            val requests = repository.overview(service, repository.membersRevision, actions.shareSheetOpen, retry, refreshed) {
                if (service.myRole()?.canManage == true) service.joinRequests().map { it.name } else null
            }
            val names = requests?.getOrNull()
            val count = names?.size
            when {
                requests == null || (refreshed == null && count == 0) -> org.inkstead.inkdesign.InkProgress(stringResource(R.string.round7_reading), null)
                requests.isFailure || (refreshed == false && count == 0) -> {
                    Text(stringResource(R.string.kb_action_failed), color = ink.onSurface)
                    InkButton(stringResource(R.string.kb_try_again), { retry++ })
                }
                count == null || count == 0 -> Unit
                else -> Row(
                    Modifier.fillMaxWidth().background(ink.accentContainer, MaterialTheme.shapes.large)
                        .padding(start = Spacing.s4, end = Spacing.s2, top = Spacing.s1, bottom = Spacing.s1),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(stringResource(R.string.collab_requests), style = MaterialTheme.typography.labelLarge, color = ink.onAccentContainer)
                        Text(names.orEmpty().take(3).joinToString { isolate(it) },
                            style = MaterialTheme.typography.bodyMedium, color = ink.onAccentContainer)
                    }
                    InkButton(
                        stringResource(R.string.round7_requests, count), { actions.shareSheetOpen = true },
                        style = InkButtonStyle.Quiet, modifier = Modifier.testTag("shareRequests"),
                    )
                }
            }
        } else if (!canReviewSharing(repository.syncStatus)) {
            Row(
                Modifier.fillMaxWidth().background(ink.accentContainer, MaterialTheme.shapes.large).padding(Spacing.s3)
                    .testTag("shareSyncBanner"),
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(painterResource(R.drawable.ic_syncing), null, tint = ink.onAccentContainer)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                    Text(stringResource(R.string.round7_sync), color = ink.onAccentContainer, style = MaterialTheme.typography.bodyMedium)
                    InkButton(
                        stringResource(R.string.lumen_share_setup),
                        {
                            actions.librariesOpen = false
                            org.inkstead.app.ui.SettingsRequests.openPage(org.inkstead.app.ui.sync.SyncPage.Main.name)
                        },
                        style = InkButtonStyle.Quiet, modifier = Modifier.testTag("shareSetupSync"),
                    )
                }
            }
        }
    }
}

@Composable
private fun LibraryRow(name: String, icon: Int, current: Boolean, busy: Boolean, onClick: () -> Unit, tag: String, membership: Membership? = null, onlyMe: Boolean = false) {
    val ink = LocalInkColors.current
    val lumen = LocalAppSettings.current?.lumen?.share == true
    val enabled = !lumen || (!current && !busy)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .then(if (lumen && current) Modifier.background(ink.accentContainer) else Modifier)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag(tag),
    ) {
        if (lumen) {
            if (icon == R.drawable.ic_book) LumenBrandTile(36.dp)
            else LumenSettingsTile(painterResource(icon), membership?.hue ?: LumenTileHue.Purple, Modifier.size(36.dp))
        } else {
            Icon(painterResource(icon), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
        }
        Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
            Text(name, style = MaterialTheme.typography.bodyLarge, color = if (lumen && current) ink.onAccentContainer else ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (lumen) {
                val detail = when {
                    membership != null && membership.others.isNotEmpty() -> stringResource(
                        R.string.lumen_share_participants, roleLabel(membership.role), membership.others.size + 1,
                    )
                    onlyMe -> stringResource(R.string.lumen_share_only_me)
                    membership != null -> roleLabel(membership.role)
                    icon == R.drawable.ic_share -> stringResource(R.string.collab_shared_section)
                    else -> null
                }
                if (detail != null) Text(detail, style = MaterialTheme.typography.bodyMedium,
                    color = if (current) ink.onAccentContainer else ink.onSurfaceMuted)
            }
            if (current && !lumen) Text(stringResource(R.string.collab_open_now), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        when {
            busy -> CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp, color = ink.onSurfaceMuted)
            lumen && current -> Text(stringResource(R.string.collab_open_now), style = MaterialTheme.typography.labelMedium, color = ink.onAccentContainer)
            lumen -> Icon(painterResource(R.drawable.ic_chevron_right), null, tint = ink.onSurfaceMuted)
            current -> Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.accent, modifier = Modifier.size(20.dp))
        }
    }
}

/** Where a join stands. */
private sealed interface JoinStep {
    data object Form : JoinStep

    data object Starting : JoinStep

    class Waiting(val join: InviteJoin, val dir: File) : JoinStep
}

/**
 * Joining someone else's library with an invite link: the link and your name, then the 6-digit
 * code both screens show while this device waits to be let in. The library goes into a new
 * folder under the shared-libraries folder and opens.
 */
@Composable
fun JoinScreen(repository: InkRepository, actions: CollabActions, initialLink: String, onBack: () -> Unit, onJoined: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }
    val service = rememberCollabService(repository)
    var link by rememberSaveable { mutableStateOf(initialLink) }
    var name by rememberSaveable { mutableStateOf("") }
    var step by remember { mutableStateOf<JoinStep>(JoinStep.Form) }
    var error by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(service) {
        if (name.isEmpty()) name = runCatching { withContext(Dispatchers.IO) { service?.displayName() } }.getOrNull().orEmpty()
    }
    val linkName = remember(link) { runCatching { actions.support.parseInviteLink(link.trim())?.libraryName }.getOrNull() ?: CollabText.nameInLink(link) }
    val overLan = remember(link) {
        runCatching { actions.support.parseInviteLink(link.trim())?.overLan }.getOrNull() ?: CollabText.isLanInvite(link)
    }

    fun cancel() {
        val s = step
        step = JoinStep.Form
        if (s is JoinStep.Waiting) {
            // Off the main thread and not tied to this screen, so leaving still says goodbye.
            scope.launch(Dispatchers.IO + NonCancellable) {
                runCatching { s.join.cancel() }
                dropIfEmpty(s.dir)
            }
        }
    }

    fun back() {
        cancel()
        onBack()
    }
    BackHandler(onBack = ::back)
    val latestCancel by rememberUpdatedState(::cancel)
    DisposableEffect(Unit) { onDispose { if (step is JoinStep.Waiting) latestCancel() } }

    fun start() {
        val l = link.trim()
        if (runCatching { actions.support.parseInviteLink(l) }.getOrNull() == null) {
            error = uiResources.getString(R.string.collab_not_invite)
            return
        }
        error = null
        step = JoinStep.Starting
        scope.launch {
            var dir: File? = null
            runCatching {
                withContext(Dispatchers.IO) {
                    val d = repository.newSharedLibraryDir().also { dir = it }
                    actions.support.startInviteJoin(l, d.absolutePath, repository.keysDirectory, name.trim(), repository.defaultDeviceName, SYNC_PLATFORM) to d
                }
            }.onSuccess { (join, d) -> step = JoinStep.Waiting(join, d) }
                .onFailure { e ->
                    dir?.let { withContext(Dispatchers.IO) { dropIfEmpty(it) } }
                    step = JoinStep.Form
                    error = collabError(context, e)
                }
        }
    }

    // Waits two seconds at a time until the other person let this device in.
    val waiting = step as? JoinStep.Waiting
    LaunchedEffect(waiting) {
        val w = waiting ?: return@LaunchedEffect
        while (true) {
            val lib = runCatching { withContext(Dispatchers.IO) { w.join.wait(CollabText.JOIN_WAIT_MS) } }
                .getOrElse { e ->
                    step = JoinStep.Form
                    withContext(Dispatchers.IO) { dropIfEmpty(w.dir) }
                    error = uiResources.getString(R.string.collab_join_failed, SyncErrors.clean(e.message) ?: "")
                    return@LaunchedEffect
                }
            if (lib != null) {
                runCatching { repository.adopt(w.dir, lib) }
                    .onSuccess {
                        step = JoinStep.Form
                        onJoined()
                    }
                    .onFailure { e ->
                        step = JoinStep.Form
                        error = collabError(context, e)
                    }
                return@LaunchedEffect
            }
        }
    }

    CollabScaffold(stringResource(R.string.collab_join_title), ::back, snackbar, tag = "join") {
        when (val s = step) {
            is JoinStep.Waiting -> {
                Text(
                    stringResource(R.string.collab_waiting, isolate(s.join.libraryName.ifBlank { linkName.orEmpty() })),
                    style = MaterialTheme.typography.titleMedium,
                    color = ink.onSurface,
                )
                Spacer(Modifier.height(Spacing.s6))
                ConfirmCode(s.join.confirmCode, Modifier.align(Alignment.CenterHorizontally))
                Spacer(Modifier.height(Spacing.s3))
                Text(stringResource(R.string.collab_code_hint), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                Text(stringResource(R.string.collab_join_as, roleLabel(s.join.role)), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                if (overLan) {
                    Text(stringResource(R.string.collab_join_wait_lan), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
                Spacer(Modifier.height(Spacing.s4))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp, color = ink.onSurfaceMuted)
                    Spacer(Modifier.weight(1f))
                    InkButton(stringResource(R.string.cancel), ::cancel, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("joinCancel"))
                }
            }
            else -> {
                if (linkName != null) {
                    Text(stringResource(R.string.collab_join_named, isolate(linkName)), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                    Spacer(Modifier.height(Spacing.s2))
                }
                Text(
                    stringResource(if (overLan) R.string.collab_join_intro_lan else R.string.collab_join_intro),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.testTag(if (overLan) "joinOverLan" else "joinIntro"),
                )
                Spacer(Modifier.height(Spacing.s3))
                InkTextField(link, { link = it; error = null }, stringResource(R.string.collab_link), modifier = Modifier.fillMaxWidth().testTag("joinLink"), textStyle = MaterialTheme.typography.bodyMedium.copy(textDirection = TextDirection.Ltr))
                Spacer(Modifier.height(Spacing.s3))
                NameField(name, { name = it }, tag = "joinName")
                error?.let {
                    Spacer(Modifier.height(Spacing.s2))
                    Text(it, style = MaterialTheme.typography.bodyMedium, color = ink.danger)
                }
                Spacer(Modifier.height(Spacing.s4))
                InkButton(
                    stringResource(if (step == JoinStep.Starting) R.string.collab_joining else R.string.collab_join),
                    ::start,
                    enabled = step == JoinStep.Form && link.isNotBlank() && name.isNotBlank(),
                    modifier = Modifier.testTag("joinStart"),
                )
            }
        }
    }
}

@Composable
private fun NameField(value: String, onValueChange: (String) -> Unit, tag: String, modifier: Modifier = Modifier) {
    InkTextField(value, onValueChange, stringResource(R.string.collab_your_name), modifier = modifier.fillMaxWidth().testTag(tag), hint = stringResource(R.string.collab_your_name_hint), keyboardOptions = KeyboardOptions(capitalization = androidx.compose.ui.text.input.KeyboardCapitalization.Words))
}

/** The 6 digits both screens show, as "123 456". */
@Composable
private fun ConfirmCode(code: String, modifier: Modifier = Modifier) {
    val shown = if (code.length == 6) code.substring(0, 3) + " " + code.substring(3) else code
    Text(
        shown,
        style = MaterialTheme.typography.displaySmall.copy(fontFamily = FontFamily.Monospace, letterSpacing = 2.sp, textDirection = TextDirection.Ltr),
        color = LocalInkColors.current.onSurface,
        modifier = modifier.testTag("confirmCode"),
    )
}

/** The sheet as a centered card, as the other sheets of the app. */
@Composable
private fun Sheet(onDismiss: () -> Unit, tag: String, content: @Composable () -> Unit) {
    InkDialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = LocalInkColors.current.surfaceRaised,
            shape = MaterialTheme.shapes.large,
            modifier = Modifier
                .padding(Spacing.s6)
                .widthIn(max = 560.dp)
                .testTag(tag),
        ) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s6)) { content() }
        }
    }
}

/**
 * The share sheet of the open library: your name, the people and their roles, who waits to be
 * let in (with the code), new invites and the open ones. Readers see the people only.
 */
@Composable
fun ShareSheet(repository: InkRepository, onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val appLock = remember(context) { org.inkstead.app.encryption.AppLockController.of(context) }
    val appLocked = org.inkstead.app.design.LocalAppLocked.current
    val scope = rememberCoroutineScope()
    val service = rememberCollabService(repository)
    var name by remember { mutableStateOf("") }
    var savedName by remember { mutableStateOf("") }
    var members by remember { mutableStateOf(emptyList<Member>()) }
    var requests by remember { mutableStateOf(emptyList<JoinRequest>()) }
    var invites by remember { mutableStateOf(emptyList<Invite>()) }
    var role by remember { mutableStateOf<MemberRole?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var created by remember { mutableStateOf<Invite?>(null) }
    var inviteRole by rememberSaveable { mutableStateOf(MemberRole.Editor) }
    var askFirst by rememberSaveable { mutableStateOf(true) }
    var removing by remember { mutableStateOf<Member?>(null) }
    // Before anyone else joined the core may not know a role yet: this person made the library.
    val manage = role?.canManage ?: true
    // No server: people join over this network, and always by hand.
    val overLan = CollabText.sharesOverLan(repository.syncStatus)

    suspend fun reload(network: Boolean) {
        val s = service ?: return
        runCatching {
            withContext(Dispatchers.IO) {
                if (network) {
                    runCatching { s.refreshMembers() }
                    runCatching { s.checkJoinRequests() }
                }
                val r = s.myRole()
                val list = s.invites().takeIf { r?.canManage ?: true }.orEmpty()
                Triple(r, s.members(), s.joinRequests()) to list
            }
        }.onSuccess { (state, list) ->
            role = state.first
            members = state.second
            requests = state.third
            invites = list.filter { it.uses < it.maxUses }
        }.onFailure { e -> if (network) message = collabError(context, e) }
    }

    fun run(block: CollabService.() -> Unit) {
        val s = service ?: return
        if (busy) return
        busy = true
        message = null
        scope.launch {
            runCatching { withContext(Dispatchers.IO) { s.block() } }.onFailure { e -> message = collabError(context, e) }
            reload(network = false)
            busy = false
        }
    }

    LaunchedEffect(service) {
        val s = service ?: return@LaunchedEffect
        val n = runCatching { withContext(Dispatchers.IO) { s.displayName() } }.getOrDefault("")
        name = n
        savedName = n
        reload(network = true)
    }
    LaunchedEffect(service, repository.membersRevision) { if (repository.membersRevision > 0) reload(network = false) }

    Sheet(onDismiss, tag = "shareSheet") {
        Text(stringResource(R.string.collab_share_title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface, modifier = Modifier.semantics { heading() })
        Spacer(Modifier.height(Spacing.s4))
        Row(verticalAlignment = Alignment.CenterVertically) {
            NameField(name, { name = it }, tag = "shareName", modifier = Modifier.weight(1f))
            if (name.isNotBlank() && name.trim() != savedName) {
                InkButton(stringResource(R.string.collab_save_name), {
                    val n = name.trim()
                    run {
                        setDisplayName(n)
                        savedName = n
                    }
                }, style = InkButtonStyle.Quiet)
            }
        }
        message?.let {
            Spacer(Modifier.height(Spacing.s2))
            Text(it, style = MaterialTheme.typography.bodyMedium, color = ink.danger)
        }
        if (overLan) {
            Spacer(Modifier.height(Spacing.s2))
            Text(
                stringResource(R.string.collab_over_lan_note),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.testTag("shareOverLan"),
            )
        }

        SheetSection(stringResource(R.string.collab_people))
        if (members.size <= 1) {
            Text(stringResource(R.string.collab_only_you), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        }
        members.forEach { m ->
            MemberRow(
                member = m,
                roles = CollabText.rolesFor(m, role),
                canRemove = CollabText.canRemove(m, role),
                onRole = { r -> run { setMemberRole(m.personId, r) } },
                onRemove = { removing = m },
            )
        }
        if (role == MemberRole.Reader) {
            Spacer(Modifier.height(Spacing.s3))
            Text(stringResource(R.string.collab_reader_note), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }

        if (manage && requests.isNotEmpty() && !appLocked) {
            SheetSection(stringResource(R.string.collab_requests))
            Text(stringResource(R.string.collab_request_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            requests.forEach { r ->
                Column(Modifier.fillMaxWidth().padding(vertical = Spacing.s2).testTag("request-${r.name}")) {
                    Text(r.name, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                    Text(stringResource(R.string.collab_request_line, roleLabel(r.role)), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            stringResource(R.string.collab_request_code, r.confirmCode.let { if (it.length == 6) it.substring(0, 3) + " " + it.substring(3) else it }),
                            style = MaterialTheme.typography.titleMedium.copy(fontFamily = FontFamily.Monospace, textDirection = TextDirection.Ltr),
                            color = ink.onSurface,
                            modifier = Modifier.weight(1f),
                        )
                        InkButton(
                            stringResource(R.string.collab_decline),
                            {
                                if (org.inkstead.app.encryption.AppLockGuards.canAnswerRequest(appLock.locked)) {
                                    run {
                                        if (org.inkstead.app.encryption.AppLockGuards.canAnswerRequest(appLock.locked)) {
                                            answerJoinRequest(r.id, false)
                                        }
                                    }
                                }
                            },
                            style = InkButtonStyle.Quiet,
                            enabled = !busy,
                        )
                        InkButton(
                            stringResource(R.string.collab_accept),
                            {
                                if (org.inkstead.app.encryption.AppLockGuards.canAnswerRequest(appLock.locked)) {
                                    run {
                                        if (org.inkstead.app.encryption.AppLockGuards.canAnswerRequest(appLock.locked)) {
                                            answerJoinRequest(r.id, true)
                                        }
                                    }
                                }
                            },
                            enabled = !busy,
                            modifier = Modifier.testTag("accept-${r.name}"),
                        )
                    }
                }
            }
        }

        if (manage) {
            SheetSection(stringResource(R.string.collab_invite_people))
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                MemberRole.INVITABLE.forEach { r ->
                    InkFilterChip(roleLabel(r), inviteRole == r, { inviteRole = r }, modifier = Modifier.testTag("inviteRole-${r.name}"))
                }
            }
            if (!overLan) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().heightIn(min = Size.hitTarget)) {
                    Text(stringResource(R.string.collab_ask_first), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
                    InkSwitch(checked = askFirst, onCheckedChange = { askFirst = it }, modifier = Modifier.testTag("inviteAskFirst"))
                }
            }
            InkButton(stringResource(R.string.collab_create_invite), {
                    val s = service ?: return@InkButton
                    if (busy) return@InkButton
                    busy = true
                    message = null
                    scope.launch {
                        runCatching { withContext(Dispatchers.IO) { s.createInvite(inviteRole, askFirst || overLan, CollabText.INVITE_VALID_HOURS, CollabText.INVITE_MAX_USES) } }
                            .onSuccess { created = it }
                            .onFailure { e -> message = collabError(context, e) }
                        reload(network = false)
                        busy = false
                    }
                }, enabled = !busy && service != null, modifier = Modifier.testTag("createInvite"))
            created?.let { invite -> CreatedInvite(invite, overLan) }

            if (invites.isNotEmpty()) {
                SheetSection(stringResource(R.string.collab_open_invites))
                invites.forEach { inv ->
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().heightIn(min = Size.hitTarget)) {
                        Text(
                            stringResource(R.string.collab_invite_line, roleLabel(inv.role), inv.uses, inv.maxUses, formatDate(context, inv.expiresMs)),
                            style = MaterialTheme.typography.bodyMedium,
                            color = ink.onSurface,
                            modifier = Modifier.weight(1f),
                        )
                        if (inv.link.isNotEmpty()) {
                            InkIconButton(painterResource(R.drawable.ic_share), stringResource(R.string.collab_share_link), { shareLink(context, inv.link, null) })
                        }
                        InkButton(stringResource(R.string.collab_revoke), { run { revokeInvite(inv.id) } }, style = InkButtonStyle.QuietDanger, enabled = !busy)
                    }
                }
            }
        }
        Spacer(Modifier.height(Spacing.s4))
        Row {
            Spacer(Modifier.weight(1f))
            InkButton(stringResource(R.string.done), onDismiss, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("shareSheetDone"))
        }
    }
    removing?.let { m ->
        ConfirmDialog(
            title = stringResource(R.string.collab_remove_title, isolate(m.name)),
            text = stringResource(R.string.collab_remove_text),
            confirmLabel = stringResource(R.string.collab_remove),
            onDismiss = { removing = null },
            onConfirm = {
                removing = null
                run { removeMember(m.personId) }
            },
        )
    }
}

@Composable
private fun SheetSection(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(top = Spacing.s6, bottom = Spacing.s2).semantics { heading() },
    )
}

@Composable
private fun MemberRow(member: Member, roles: List<MemberRole>, canRemove: Boolean, onRole: (MemberRole) -> Unit, onRemove: () -> Unit) {
    val ink = LocalInkColors.current
    var menu by remember { mutableStateOf(false) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().heightIn(min = Size.hitTarget).padding(vertical = Spacing.s1).testTag("member-${member.name}"),
    ) {
        PeerAvatar(member.name, member.color, size = 32)
        Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
            Text(
                if (member.thisPerson) stringResource(R.string.collab_you, member.name) else member.name,
                style = MaterialTheme.typography.bodyLarge,
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                roleLabel(member.role) + if (member.online && !member.thisPerson) " · " + stringResource(R.string.collab_online) else "",
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
            )
        }
        if (roles.isNotEmpty() || canRemove) {
            Box {
                InkIconButton(painterResource(R.drawable.ic_more), stringResource(R.string.collab_change_role), { menu = true }, modifier = Modifier.testTag("memberMenu-${member.name}"))
                InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    roles.forEach { r ->
                        DropdownMenuItem(
                            text = { Text(roleLabel(r)) },
                            leadingIcon = if (r == member.role) ({ Icon(painterResource(R.drawable.ic_check), contentDescription = null) }) else null,
                            onClick = {
                                menu = false
                                if (r != member.role) onRole(r)
                            },
                        )
                    }
                    if (canRemove) {
                        if (roles.isNotEmpty()) HorizontalDivider(color = ink.outline)
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.collab_remove), color = ink.danger) },
                            onClick = {
                                menu = false
                                onRemove()
                            },
                        )
                    }
                }
            }
        }
    }
}

/** A new invite: the link, with Share and Copy. */
@Composable
private fun CreatedInvite(invite: Invite, overLan: Boolean) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    var copied by remember(invite.id) { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().padding(top = Spacing.s3).testTag("createdInvite")) {
        Text(
            stringResource(if (overLan) R.string.collab_invite_ready_lan else R.string.collab_invite_ready),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
        )
        if (overLan) {
            // In the same room: the other device scans it.
            org.inkstead.app.ui.sync.QrImage(
                invite.link,
                stringResource(R.string.collab_invite_qr),
                Modifier.align(Alignment.CenterHorizontally).widthIn(max = 240.dp).padding(vertical = Spacing.s2).testTag("inviteQr"),
            )
        }
        Surface(color = ink.surfaceSunken, shape = MaterialTheme.shapes.medium, modifier = Modifier.fillMaxWidth().padding(vertical = Spacing.s2)) {
            Text(
                invite.link,
                style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace, textDirection = TextDirection.Ltr),
                color = ink.onSurface,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(Spacing.s3).testTag("inviteLink"),
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
            InkButton(stringResource(R.string.collab_share_link), { shareLink(context, invite.link, CollabText.nameInLink(invite.link)) }, modifier = Modifier.testTag("inviteShare"))
            InkButton(stringResource(R.string.collab_copy_link), {
                org.inkstead.app.editor.copyToClipboard(context, invite.link, "inkstead-invite")
                copied = true
            }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("inviteCopy"))
            if (copied) Text(stringResource(R.string.collab_copied), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

/** Hands an invite link to another app (messages, mail). */
private fun shareLink(context: Context, link: String, libraryName: String?) {
    val send = Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(Intent.EXTRA_TEXT, link)
        if (libraryName != null) putExtra(Intent.EXTRA_SUBJECT, context.getString(R.string.collab_invite_subject, libraryName))
    }
    val chooser = Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    org.inkstead.app.encryption.AppLockController.of(context).runOrDeferWhileLocked {
        runCatching { context.startActivity(chooser) }
    }
}

/**
 * "Share with people…" for a folder, note or notebook: asks for your name, makes a shared library
 * of the item in a new folder under the shared-libraries folder, and opens it. [onShared] then
 * opens the share sheet of the new library.
 */
@Composable
fun ShareItemDialog(repository: InkRepository, item: LibraryItem, onDismiss: () -> Unit, onShared: () -> Unit) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val service = rememberCollabService(repository)
    var name by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(service) {
        val shown = runCatching { withContext(Dispatchers.IO) { service?.displayName() } }.getOrNull()
        if (name.isEmpty()) name = shown?.takeIf { it.isNotBlank() } ?: repository.defaultDeviceName
    }

    fun share() {
        val s = service ?: return
        busy = true
        error = null
        scope.launch {
            var dir: File? = null
            runCatching {
                val lib = withContext(Dispatchers.IO) {
                    val d = repository.newSharedLibraryDir().also { dir = it }
                    s.shareItem(item.path, d.absolutePath, name.trim())
                }
                repository.adopt(dir!!, lib)
            }.onSuccess {
                busy = false
                onShared()
            }.onFailure { e ->
                dir?.let { withContext(Dispatchers.IO) { dropIfEmpty(it) } }
                busy = false
                error = collabError(context, e)
            }
        }
    }

    InkAlertDialog(
        onDismissRequest = { if (!busy) onDismiss() },
        title = { Text(stringResource(R.string.collab_share_item_title, isolate(item.name))) },
        text = {
            Column {
                Text(stringResource(R.string.collab_share_item_text), style = MaterialTheme.typography.bodyMedium)
                Spacer(Modifier.height(Spacing.s3))
                NameField(name, { name = it }, tag = "shareItemName")
                error?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = ink.danger) }
            }
        },
        confirmButton = {
            InkButton(
                stringResource(if (busy) R.string.collab_sharing else R.string.collab_share_item_action),
                ::share,
                style = InkButtonStyle.Quiet,
                enabled = !busy && name.isNotBlank() && service != null,
                modifier = Modifier.testTag("shareItemConfirm"),
            )
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet, enabled = !busy) },
        modifier = Modifier.testTag("shareItemDialog"),
    )
}
