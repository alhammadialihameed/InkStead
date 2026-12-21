// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import org.inkstead.app.lumen.extras.LumenPage
import android.Manifest
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.DrawableRes
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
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
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.library.SYNC_PLATFORM
import org.inkstead.app.library.SyncChoice
import org.inkstead.app.library.SyncMethod
import org.inkstead.app.library.SyncPick
import org.inkstead.app.library.SyncText
import org.inkstead.app.library.SyncWays
import org.inkstead.app.library.TransportText
import org.inkstead.app.lumen.sync.LumenSyncDeviceRow
import org.inkstead.app.lumen.sync.LumenSyncKeyMissingCard
import org.inkstead.app.lumen.sync.LumenSyncOffCard
import org.inkstead.app.lumen.sync.LumenSyncRow
import org.inkstead.app.lumen.sync.LumenSyncStatusCard
import org.inkstead.app.lumen.sync.lumenSyncOn
import org.inkstead.app.lumen.sync.syncWord
import org.inkstead.app.sync.CloudConfig
import org.inkstead.app.sync.DeviceAuth
import org.inkstead.app.ui.ConfirmDialog
import org.inkstead.app.ui.isolate
import org.inkstead.inkdesign.CameraControlsTokens
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkTextField
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.LumenTileHue
import org.inkstead.inkdesign.QrPairingTokens
import org.inkstead.app.library.isInsecureTransport

/** The pages of Settings › Sync and devices. */
enum class SyncPage { Main, Join, Recover }

/**
 * Settings › Sync and devices (flow 7, design/sync.md). With sync off: turn it on with an own server,
 * join a library from another device, or restore with the recovery code. With sync on: the
 * status, the devices with revoke, add a device, the recovery code, diagnostics, and turning
 * sync off on this device. [onLibraryChanged] runs after a join or restore opened another library.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SyncSettingsScreen(
    repository: InkRepository,
    coreVersion: String,
    onBack: () -> Unit,
    onLibraryChanged: () -> Unit,
    startPage: SyncPage = SyncPage.Main,
    openAddDevice: Boolean = false,
    /** M8: opens the share sheet of this library; null when this build has no sharing. */
    onShareLibrary: (() -> Unit)? = null,
    /** Flow 7: the way picked on the first run's "Choose how to sync", opened ready to finish. */
    startPick: SyncPick? = null,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val snackbar = remember { SnackbarHostState() }
    val lumen = lumenSyncOn()
    // The Lumen cards are white, so they stand on the grouped canvas (as Lumen Settings).
    val canvas = if (lumen) ink.surfaceGrouped else ink.surface
    val scope = rememberCoroutineScope()
    var page by rememberSaveable { mutableStateOf(startPage) }
    var recovery by remember { mutableStateOf<String?>(null) }
    var addDevice by remember { mutableStateOf(openAddDevice) }
    var diagnostics by rememberSaveable { mutableStateOf(false) }
    val status = repository.syncStatus
    // The first run's pick is spent once sync is on: turning sync off later on this page must not
    // turn it on again or start a sign-in by itself.
    var pickSpent by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(status.isOn) { if (status.isOn) pickSpent = true }

    fun back() {
        if (lumen && diagnostics) diagnostics = false else if (page != SyncPage.Main) page = SyncPage.Main else onBack()
    }
    BackHandler { back() }

    fun failed(e: Throwable) {
        scope.launch {
            snackbar.showSnackbar(
                org.inkstead.app.library.SyncErrors.clean(e.message)?.let { uiResources.getString(R.string.sync_failed, it) }
                    ?: uiResources.getString(R.string.sync_failed_unknown),
            )
        }
    }

    val mainPage = lumen && page == SyncPage.Main && !diagnostics
    val body: @Composable (androidx.compose.foundation.layout.PaddingValues) -> Unit = { padding ->
        Box(Modifier.padding(padding).fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            if (lumen && diagnostics) {
                LumenCard(Modifier.widthIn(max = 640.dp).fillMaxWidth().padding(Spacing.s4).testTag("lumenDiagnostics")) {
                    Column(Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s4)) {
                        DiagnosticsContent(repository, coreVersion, onDismiss = ::back, lumen = true)
                    }
                }
            } else Column(
                Modifier
                    .then(if (mainPage) Modifier else Modifier.widthIn(
                        max = if ((page == SyncPage.Main && status.isOn) || page == SyncPage.Join) 960.dp else 640.dp,
                    ))
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = if (mainPage && androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp >= 600) 32.dp else Spacing.s4, vertical = Spacing.s4),
            ) {
                when (page) {
                    // ADR 0002: this device's keys are gone from the Keystore. With a server the recovery code brings
                    // it back in; without one (SYN-08) there is nothing to restore from, so sync is turned off here
                    // and set up again from another device.
                    SyncPage.Main -> if (status.secretsMissing) {
                        val withCode = TransportText.serverOf(status) != null
                        var confirmsOff by remember { mutableStateOf(false) }
                        val wayBack: () -> Unit = if (withCode) { { page = SyncPage.Recover } } else { { confirmsOff = true } }
                        if (lumen) LumenSyncKeyMissingCard(withCode, wayBack) else KeysMissing(withCode, wayBack)
                        if (confirmsOff) {
                            ConfirmDialog(
                                title = stringResource(R.string.sync_turn_off),
                                text = stringResource(R.string.sync_turn_off_text),
                                confirmLabel = stringResource(R.string.sync_turn_off_confirm),
                                onDismiss = { confirmsOff = false },
                                onConfirm = {
                                    confirmsOff = false
                                    scope.launch {
                                        runCatching { repository.io { disableSync() } }.onFailure(::failed)
                                        repository.refreshSync()
                                    }
                                },
                            )
                        }
                    } else if (status.isOn) {
                        SyncOn(
                            repository = repository,
                            onAddDevice = { addDevice = true },
                            // SYN-08: showing the recovery code asks for the fingerprint, face or screen lock first.
                            onRecovery = {
                                DeviceAuth.confirm(context, uiResources.getString(R.string.sync_recovery_auth)) {
                                    scope.launch {
                                        runCatching { repository.io { recoveryCode() } }.onSuccess { recovery = it }.onFailure(::failed)
                                    }
                                }
                            },
                            onDiagnostics = { diagnostics = true },
                            onJoin = { page = SyncPage.Join },
                            onRevoked = { name -> scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.sync_revoked, isolate(name))) } },
                            onFailed = ::failed,
                            onShareLibrary = onShareLibrary,
                        )
                    } else {
                        SyncOff(
                            repository = repository,
                            startPick = startPick.takeUnless { pickSpent },
                            onEnabled = { code -> recovery = code },
                            onJoin = { page = SyncPage.Join },
                            onRecover = { page = SyncPage.Recover },
                            onFailed = ::failed,
                        )
                    }
                    SyncPage.Join -> JoinPage(
                        repository = repository,
                        onJoined = {
                            page = SyncPage.Main
                            onLibraryChanged()
                        },
                        onFailed = ::failed,
                    )
                    SyncPage.Recover -> RecoverPage(
                        repository = repository,
                        onRecovered = {
                            page = SyncPage.Main
                            scope.launch { snackbar.showSnackbar(uiResources.getString(R.string.recover_after)) }
                            onLibraryChanged()
                        },
                        onFailed = ::failed,
                    )
                }
            }
        }
    }
    if (mainPage) {
        LumenPage(
            stringResource(R.string.settings_sync_and_devices), ::back, "syncBack", snackbar = snackbar,
        ) { body(androidx.compose.foundation.layout.PaddingValues()) }
    } else Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        stringResource(
                            if (lumen && diagnostics) R.string.diag_title else when (page) {
                                SyncPage.Main -> R.string.settings_sync_and_devices
                                SyncPage.Join -> R.string.sync_join_title
                                SyncPage.Recover -> R.string.recover_title
                            },
                        ),
                        style = MaterialTheme.typography.titleLarge,
                    )
                },
                navigationIcon = {
                    InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), ::back, modifier = Modifier.testTag("syncBack"))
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
        content = body,
    )
    recovery?.let { RecoveryCodeDialog(it, onSaved = { recovery = null }) }
    // Also when a shortcut such as the library's ready card asks for it: without readable keys there is nothing to pair with.
    if (addDevice && TransportText.canAddDevice(status)) AddDeviceDialog(repository, onDismiss = { addDevice = false })
    if (!lumen && diagnostics) DiagnosticsDialog(repository, coreVersion, onDismiss = { diagnostics = false })
}

@Composable
private fun SyncOff(
    repository: InkRepository,
    startPick: SyncPick?,
    onEnabled: (recoveryCode: String?) -> Unit,
    onJoin: () -> Unit,
    onRecover: () -> Unit,
    onFailed: (Throwable) -> Unit,
) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var server by rememberSaveable { mutableStateOf("") }
    var name by rememberSaveable { mutableStateOf(repository.defaultDeviceName) }
    var working by remember { mutableStateOf(false) }
    var tried by remember { mutableStateOf(false) }
    val url = SyncText.normalizeServer(server)
    var method by rememberSaveable { mutableStateOf(startPick?.method ?: SyncMethod.Server) }

    // design/sync.md: "Sync is off", the ways to sync for a first device, then the other device.
    if (lumenSyncOn()) LumenSyncOffCard() else Card {
        Row(Modifier.padding(Spacing.s4).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.Top) {
            Icon(painterResource(R.drawable.ic_device), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(22.dp))
            Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
                Text(stringResource(R.string.sync_off_title), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                Text(stringResource(R.string.sync_off_detail), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            }
        }
    }
    SectionTitle(stringResource(R.string.sync_first_device))
    ChooseHowToSync(method, onSelect = { method = it })
    SyncMethodPanel(
        method,
        repository,
        onEnabled,
        onFailed,
        signInWith = startPick?.provider,
        turnOnWifi = startPick != null && startPick.method == SyncMethod.Wifi && SyncChoice.startsAtOnce(startPick),
    )
    if (method == SyncMethod.Server) Card {
        Column(Modifier.padding(Spacing.s4)) {
            Text(stringResource(R.string.sync_turn_on), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
            Spacer(Modifier.height(Spacing.s1))
            Text(stringResource(R.string.sync_off_intro), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s4))
            val invalid = tried && url == null
            InkTextField(
                server,
                { server = it },
                stringResource(R.string.sync_server_label),
                modifier = Modifier.testTag("syncServer"),
                placeholder = stringResource(R.string.sync_server_placeholder),
                hint = if (invalid) null else stringResource(R.string.sync_server_hint),
                error = if (invalid) stringResource(R.string.sync_server_invalid) else null,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Next, autoCorrectEnabled = false),
            )
            Spacer(Modifier.height(Spacing.s2))
            DeviceNameField(name, { name = it }, "syncDeviceName")
            Spacer(Modifier.height(Spacing.s3))
            Row(verticalAlignment = Alignment.CenterVertically) {
                InkButton(stringResource(R.string.sync_turn_on), {
                        tried = true
                        val target = url ?: return@InkButton
                        working = true
                        scope.launch {
                            val deviceName = name.trim().ifEmpty { repository.defaultDeviceName }
                            runCatching {
                                repository.io {
                                    enableSync(target, deviceName, SYNC_PLATFORM)
                                    runCatching { recoveryCode() }.getOrNull()
                                }
                            }.onSuccess { code ->
                                repository.refreshSync()
                                onEnabled(code)
                            }.onFailure(onFailed)
                            working = false
                        }
                    }, enabled = !working && server.isNotBlank(), modifier = Modifier.testTag("syncTurnOn"))
                if (working) {
                    CircularProgressIndicator(Modifier.padding(start = Spacing.s3).size(20.dp), strokeWidth = 2.dp)
                    Text(
                        stringResource(R.string.sync_turning_on),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(start = Spacing.s2),
                    )
                }
            }
        }
    }
    SectionTitle(stringResource(R.string.sync_other_device))
    Card {
        NavRow(R.drawable.ic_device, stringResource(R.string.sync_join_title), stringResource(R.string.sync_join_detail), onJoin, "syncJoin", LumenTileHue.Blue)
        HorizontalDivider(color = ink.outline)
        NavRow(R.drawable.ic_lock, stringResource(R.string.sync_recover_title), stringResource(R.string.sync_recover_detail), onRecover, "syncRecover", LumenTileHue.Navy)
    }
}

@Composable
private fun SyncOn(
    repository: InkRepository,
    onAddDevice: () -> Unit,
    onRecovery: () -> Unit,
    onDiagnostics: () -> Unit,
    onJoin: () -> Unit,
    onRevoked: (String) -> Unit,
    onFailed: (Throwable) -> Unit,
    onShareLibrary: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    val status = repository.syncStatus
    val now = rememberNow()
    var devices by remember { mutableStateOf<List<DeviceInfo>>(emptyList()) }
    var selectedDevice by remember { mutableStateOf<DeviceInfo?>(null) }
    var revoke by remember { mutableStateOf<DeviceInfo?>(null) }
    var moveServer by remember { mutableStateOf(false) }
    var turnOff by remember { mutableStateOf(false) }
    var reload by remember { mutableStateOf(0) }
    val appLocked = org.inkstead.app.design.LocalAppLocked.current
    var askPairing by remember { mutableStateOf(false) }
    if (askPairing && !appLocked) PairingRequestDialog(repository) { askPairing = false }
    // "Last seen" changes with every contact, over the server or the same Wi-Fi, and not every
    // contact announces a status change: read the list again on each status and every little while.
    LaunchedEffect(status, reload) {
        while (true) {
            devices = runCatching { repository.io { devices() } }.getOrDefault(emptyList())
            delay(DEVICES_REFRESH_MS)
            // A new status restarts this effect, which reads the devices again.
            repository.reloadStatus()
        }
    }

    val settings = org.inkstead.app.ui.LocalAppSettings.current
    val lumen = lumenSyncOn()
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val wide = maxWidth >= 720.dp
        Column {
            // The status card (flow 7, the status board): state, last sync, devices in step, the way, the diagram.
            if (lumen) {
                LumenSyncStatusCard(status, devices, now, wide, onSyncNow = { repository.syncNow() }, onAddDevice = onAddDevice)
            } else {
                SyncStatusHero(status, devices, now, wide)
            }

            val ordered = SyncWays.ordered(devices)
            val devicesPart: @Composable (Modifier) -> Unit = { m ->
                Column(m) {
                    SectionTitle(stringResource(R.string.sync_devices) + if (lumen) " · " + maxOf(status.deviceCount, ordered.size) else "")
                    Card {
                        // A device that asked to join and still waits comes first; it opens the same question.
                        if (!appLocked) {
                            repository.pairingRequest?.let { request ->
                                WaitingDeviceRow(request.deviceName) { askPairing = true }
                                HorizontalDivider(color = ink.outline)
                            }
                        }
                        ordered.forEachIndexed { i, device ->
                            if (i > 0) HorizontalDivider(color = ink.outline)
                            if (lumen) {
                                // Revoke is in the details a tap opens, so a long name keeps its room on a phone.
                                LumenSyncDeviceRow(device, now, onClick = { selectedDevice = device })
                            } else {
                                DeviceListRow(device, now, onClick = { selectedDevice = device }) {
                                    if (!device.thisDevice) {
                                        InkButton(stringResource(R.string.sync_revoke), { revoke = device }, style = InkButtonStyle.QuietDanger, modifier = Modifier.testTag("revoke-${device.id}"))
                                    }
                                }
                            }
                        }
                        if (!lumen && TransportText.canAddDevice(status)) {
                            if (ordered.isNotEmpty()) HorizontalDivider(color = ink.outline)
                            NavRow(R.drawable.ic_plus, stringResource(R.string.sync_add_device), null, onAddDevice, "syncAddDeviceRow")
                        }
                    }
                    if (org.inkstead.app.library.AddDeviceWay.onlyThisDevice(devices)) {
                        Text(
                            stringResource(onlyThisLine()),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2).testTag("syncOnlyThis"),
                        )
                    }
                }
            }
            val optionsPart: @Composable (Modifier) -> Unit = { m ->
                Column(m) {
                    SectionTitle(stringResource(R.string.sync_options))
                    Card {
                        if (settings != null) {
                            OptionSwitchRow(
                                title = stringResource(R.string.sync_option_stop_alert),
                                detail = stringResource(R.string.sync_option_stop_alert_detail),
                                checked = settings.syncStopAlert,
                                tag = "syncStopAlert",
                                onChange = settings::updateSyncStopAlert,
                            )
                            HorizontalDivider(color = ink.outline)
                        }
                        // Without a server no copy is kept to recover from, so there is no recovery code to show.
                        if (TransportText.offersRecoveryCode(status)) {
                            NavRow(R.drawable.ic_lock, stringResource(R.string.sync_show_recovery), stringResource(R.string.sync_show_recovery_detail), onRecovery, "syncShowRecovery", LumenTileHue.Navy)
                            HorizontalDivider(color = ink.outline)
                        }
                        // A device that started its own library first still joins the one on the other device; the
                        // library it has now stays on this device (InkRepository.finishJoin).
                        NavRow(R.drawable.ic_device, stringResource(R.string.sync_join_title), stringResource(R.string.sync_join_switch_detail), onJoin, "syncJoin", LumenTileHue.Blue)
                        HorizontalDivider(color = ink.outline)
                        // Without a server, the same dialog adds one.
                        val addsServer = TransportText.serverOf(status) == null
                        NavRow(
                            R.drawable.ic_server,
                            stringResource(if (addsServer) R.string.sync_add_server else R.string.sync_move_server),
                            stringResource(if (addsServer) R.string.sync_add_server_detail else R.string.sync_move_server_detail),
                            { moveServer = true },
                            "syncMoveServer",
                            LumenTileHue.Slate,
                        )
                        HorizontalDivider(color = ink.outline)
                        NavRow(R.drawable.ic_info, stringResource(R.string.diag_title), stringResource(R.string.sync_diagnostics_detail), onDiagnostics, "syncDiagnostics", LumenTileHue.Gray)
                    }
                }
            }
            if (lumen) {
                devicesPart(Modifier.fillMaxWidth())
                TransportsSection(repository, onFailed)
                if (settings?.syncStopAlert == true) org.inkstead.app.lumen.sync.BatteryNotice()
                optionsPart(Modifier.fillMaxWidth())
            } else if (wide) {
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                    devicesPart(Modifier.weight(1f))
                    optionsPart(Modifier.weight(1f))
                }
            } else {
                devicesPart(Modifier.fillMaxWidth())
                optionsPart(Modifier.fillMaxWidth())
            }
        }
    }

    if (!lumen) TransportsSection(repository, onFailed)

    // M8: other people in this library (SYN-24).
    if (onShareLibrary != null) {
        Spacer(Modifier.height(Spacing.s4))
        Card {
            NavRow(
                icon = R.drawable.ic_share,
                title = stringResource(R.string.collab_share_library),
                detail = stringResource(R.string.collab_share_library_detail),
                onClick = onShareLibrary,
                tag = "syncShareLibrary",
                hue = LumenTileHue.Cobalt,
            )
        }
    }

    Spacer(Modifier.height(Spacing.s4))
    Card {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clickable(role = Role.Button) { turnOff = true }
                .heightIn(min = Size.hitTarget)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                .testTag("syncTurnOff"),
        ) {
            Text(stringResource(R.string.sync_turn_off), style = MaterialTheme.typography.bodyLarge, color = ink.danger)
        }
    }

    selectedDevice?.let { device ->
        DeviceDetailsDialog(
            repository = repository,
            device = device,
            now = now,
            onDismiss = { selectedDevice = null },
            onRevoke = if (!device.thisDevice) { target -> revoke = target } else null,
        )
    }
    if (moveServer && !appLocked) {
        MoveSyncServerDialog(
            repository = repository,
            onDismiss = {
                moveServer = false
                reload++
            },
        )
    }
    revoke?.let { device ->
        ConfirmDialog(
            title = stringResource(R.string.sync_revoke_title, isolate(device.name)),
            // Y7 (Ali 2026-11-27): say the screen lock is asked only when the device has one.
            text = stringResource(R.string.sync_revoke_text, isolate(device.name)) + "\n\n" + stringResource(
                if (org.inkstead.app.encryption.DeviceAuth.available(context)) R.string.sync_revoke_asks_lock else R.string.sync_revoke_set_lock,
            ),
            confirmLabel = stringResource(R.string.sync_revoke),
            onDismiss = { revoke = null },
            onConfirm = {
                revoke = null
                DeviceAuth.confirm(context, uiResources.getString(R.string.sync_revoke_auth)) {
                    scope.launch {
                        runCatching { repository.io { revokeDevice(device.id) } }
                            .onSuccess {
                                onRevoked(device.name)
                                repository.refreshSync()
                                reload++
                            }
                            .onFailure(onFailed)
                    }
                }
            },
        )
    }
    if (turnOff) {
        ConfirmDialog(
            title = stringResource(R.string.sync_turn_off),
            text = stringResource(R.string.sync_turn_off_text),
            confirmLabel = stringResource(R.string.sync_turn_off_confirm),
            onDismiss = { turnOff = false },
            onConfirm = {
                turnOff = false
                scope.launch {
                    runCatching { repository.io { disableSync() } }.onFailure(onFailed)
                    repository.refreshSync()
                }
            },
        )
    }
}

/**
 * "I use Inkstead on another device" (SYN-06): scan the QR code the other device shows, or
 * type its code and the server address on a device without a camera. Then both screens show
 * the same 6-digit code, and the library comes over once the other device tapped Add.
 */
@Composable
private fun JoinPage(repository: InkRepository, onJoined: () -> Unit, onFailed: (Throwable) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val camera = remember { hasCamera(context) }
    var typing by rememberSaveable { mutableStateOf(!camera) }
    var permitted by remember { mutableStateOf(hasCameraPermission(context)) }
    var denied by remember { mutableStateOf(false) }
    // The six words, typed into numbered fields (SYN-06 step 10).
    var words by rememberSaveable { mutableStateOf(List(6) { "" }) }
    var server by rememberSaveable { mutableStateOf("") }
    var name by rememberSaveable { mutableStateOf(repository.defaultDeviceName) }
    // startJoin is running: this device's keys go over.
    var connecting by remember { mutableStateOf(false) }
    // Waiting for the other device: both show joining.confirmCode.
    var joining by remember { mutableStateOf<InkRepository.Joining?>(null) }
    // The other device added this one; the library opens.
    var added by remember { mutableStateOf(false) }
    var job by remember { mutableStateOf<Job?>(null) }
    // A new scanner after a failed attempt, so the same code can be read again.
    var scanRound by remember { mutableStateOf(0) }
    // Why the last attempt failed. It stays on the form (a snackbar was gone before people saw
    // it) until the next attempt.
    var joinError by remember { mutableStateOf<Throwable?>(null) }
    val request = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        permitted = granted
        denied = !granted
    }

    // A join that is left (Cancel, a failure, or leaving the page) is given up, so the other
    // device does not keep waiting. After a join that got through this does nothing.
    DisposableEffect(joining) {
        val pending = joining
        onDispose { if (pending != null) repository.cancelJoin(pending) }
    }

    /** Starts a join with [start] (given the device name), then waits for the other device. */
    fun begin(start: suspend (deviceName: String) -> InkRepository.Joining) {
        if (connecting || joining != null) return
        connecting = true
        joinError = null
        val deviceName = name.trim().ifEmpty { repository.defaultDeviceName }
        job = scope.launch {
            val started = runCatching { start(deviceName) }
                .onFailure { if (isActive) joinError = it }
                .getOrNull()
            connecting = false
            if (started == null) {
                scanRound++
                return@launch
            }
            joining = started
            runCatching { repository.finishJoin(started, onAdded = { added = true }) }
                .onSuccess {
                    // The joined library syncs at once, not after a retry or a restart.
                    org.inkstead.app.sync.AppSync.libraryOpened(repository)
                    onJoined()
                }
                .onFailure {
                    // After Cancel the join is over already; only report what the user did not ask for.
                    if (isActive) {
                        joining = null
                        added = false
                        scanRound++
                        joinError = it
                    }
                }
        }
    }

    fun join(offer: String, serverUrl: String?) = begin { deviceName -> repository.startJoin(offer, serverUrl, deviceName) }

    /** After signing in to the cloud the other devices sync through (SYN-29). */
    fun joinThroughCloud(provider: CloudProvider, redirectUrl: String) = begin { deviceName ->
        repository.startJoinFromCloud(provider, CloudConfig.clientId(provider), redirectUrl, deviceName)
    }

    /** Through the WebDAV server or Nextcloud the other devices sync with (SYN-19). */
    fun joinThroughWebDav(c: org.inkstead.app.backup.WebDavCredentials) = begin { deviceName ->
        repository.startJoinFromWebDav(c.url, c.user, c.password, deviceName)
    }

    fun cancel() {
        job?.cancel()
        job = null
        joining = null
        added = false
        scanRound++
    }

    LaunchedEffect(typing, permitted) {
        if (!typing && !permitted && !denied) request.launch(Manifest.permission.CAMERA)
    }

    val waiting = joining
    val failure = joinError
    // Flow 7, the join board: the camera (or where the join stands) beside the steps, which
    // tick as they happen.
    val left: @Composable (Modifier) -> Unit = { m ->
        Column(m) {
            // #877: a plain-http WebDAV address shows under its form, with "Edit address".
            if (failure != null && !failure.isInsecureTransport() && !connecting && !added && waiting == null) {
                val text = when (org.inkstead.app.library.SyncErrors.kind(failure.message)) {
                    org.inkstead.app.library.SyncErrors.Kind.CodeExpired -> stringResource(R.string.join_code_expired)
                    org.inkstead.app.library.SyncErrors.Kind.WrongWords -> syncWord(R.string.join_words_wrong)
                    org.inkstead.app.library.SyncErrors.Kind.NoSuchWords -> syncWord(R.string.join_words_none)
                    org.inkstead.app.library.SyncErrors.Kind.Other ->
                        org.inkstead.app.library.SyncErrors.clean(failure.message)?.let { stringResource(R.string.sync_failed, it) }
                            ?: stringResource(R.string.sync_failed_unknown)
                }
                Text(
                    text,
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.danger,
                    modifier = Modifier.padding(bottom = Spacing.s3).testTag("joinError"),
                )
            }
            when {
                connecting || added -> Card {
                    Column(Modifier.fillMaxWidth().padding(Spacing.s6), horizontalAlignment = Alignment.CenterHorizontally) {
                        CircularProgressIndicator()
                        Spacer(Modifier.height(Spacing.s3))
                        if (added) {
                            Text(stringResource(R.string.join_working), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                            Text(stringResource(R.string.join_working_detail), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                        } else {
                            Text(stringResource(R.string.join_connecting), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                        }
                    }
                }
                waiting != null -> Card {
                    Column(Modifier.fillMaxWidth().padding(Spacing.s6).testTag("joinCheck"), horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(stringResource(R.string.join_check_title), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                        Spacer(Modifier.height(Spacing.s4))
                        DigitBoxes(waiting.confirmCode)
                        Spacer(Modifier.height(Spacing.s4))
                        Text(
                            stringResource(R.string.join_check_detail),
                            style = MaterialTheme.typography.bodyMedium,
                            color = ink.onSurfaceMuted,
                            textAlign = TextAlign.Center,
                        )
                        Spacer(Modifier.height(Spacing.s4))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
                            Text(
                                stringResource(R.string.pair_waiting),
                                style = MaterialTheme.typography.bodySmall,
                                color = ink.onSurfaceMuted,
                                modifier = Modifier.padding(start = Spacing.s2),
                            )
                        }
                        Spacer(Modifier.height(Spacing.s3))
                        InkButton(stringResource(R.string.cancel), ::cancel, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("joinCancel"))
                    }
                }
                !typing -> {
                    Surface(
                        color = JOIN_CAMERA_BACKGROUND,
                        shape = MaterialTheme.shapes.large,
                        modifier = Modifier.fillMaxWidth().aspectRatio(4f / 3f).clip(MaterialTheme.shapes.large).testTag("joinFinder"),
                    ) {
                        if (permitted) {
                            Box {
                                key(scanRound) {
                                    QrScanner(
                                        onCode = { text ->
                                            val offer = SyncText.normalizeCode(text)
                                            if (SyncText.isQrPayload(offer)) join(offer, null)
                                        },
                                        modifier = Modifier.fillMaxSize(),
                                    )
                                }
                                Text(
                                    syncWord(R.string.join_point_at),
                                    style = MaterialTheme.typography.titleSmall,
                                    color = CameraControlsTokens.label(JoinDark),
                                    textAlign = TextAlign.Center,
                                    modifier = Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(Spacing.s4),
                                )
                            }
                        } else {
                            Column(Modifier.padding(Spacing.s6), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                                Icon(painterResource(R.drawable.ic_camera), contentDescription = null, tint = CameraControlsTokens.label(JoinDark))
                                Spacer(Modifier.height(Spacing.s2))
                                Text(stringResource(R.string.join_camera_denied), color = CameraControlsTokens.label(JoinDark), style = MaterialTheme.typography.bodyMedium, textAlign = TextAlign.Center)
                                InkButton(stringResource(R.string.join_allow_camera), { request.launch(Manifest.permission.CAMERA) }, style = InkButtonStyle.Quiet)
                            }
                        }
                    }
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.Center,
                        modifier = Modifier.fillMaxWidth().padding(top = Spacing.s2).semantics(mergeDescendants = true) {},
                    ) {
                        Icon(painterResource(R.drawable.ic_camera), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(14.dp))
                        Text(
                            stringResource(R.string.join_camera_only),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                            modifier = Modifier.padding(start = Spacing.s1),
                        )
                    }
                }
                else -> Card {
                    Column(Modifier.padding(Spacing.s4)) {
                        val url = SyncText.normalizeServer(server)
                        val valid = words.map { repository.isPairingWord(it) }
                        Text(syncWord(R.string.join_words_hint), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                        Spacer(Modifier.height(Spacing.s3))
                        // Numbered in two columns, left to right as the other device shows them.
                        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                                for (column in 0 until 2) {
                                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                                        for (row in 0 until 3) {
                                            val index = column * 3 + row
                                            InkTextField(
                                                value = words[index],
                                                onValueChange = { typed -> words = SyncText.typeWord(words, index, typed) },
                                                label = stringResource(R.string.join_word_label, index + 1),
                                                invalid = words[index].isNotBlank() && !valid[index],
                                                keyboardOptions = KeyboardOptions(
                                                    capitalization = KeyboardCapitalization.None,
                                                    autoCorrectEnabled = false,
                                                    imeAction = ImeAction.Next,
                                                ),
                                                modifier = Modifier.fillMaxWidth().testTag("joinWord${index + 1}"),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        Spacer(Modifier.height(Spacing.s2))
                        InkTextField(server, { server = it }, stringResource(R.string.sync_server_label), modifier = Modifier.fillMaxWidth().testTag("joinServer"), placeholder = stringResource(R.string.sync_server_placeholder), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, autoCorrectEnabled = false))
                        Spacer(Modifier.height(Spacing.s3))
                        InkButton(stringResource(R.string.join_button), { join(SyncText.joinedWords(words), url) }, enabled = valid.all { it } && url != null, modifier = Modifier.testTag("joinPair"))
                    }
                }
            }
        }
    }
    val right: @Composable (Modifier) -> Unit = { m ->
        Column(m) {
            Text(syncWord(R.string.join_eyebrow), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s2))
            Text(
                syncWord(R.string.join_title),
                style = MaterialTheme.typography.headlineSmall,
                color = ink.onSurface,
                modifier = Modifier.semantics { heading() },
            )
            Spacer(Modifier.height(Spacing.s1))
            Text(stringResource(R.string.join_detail), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s4))
            val read = connecting || waiting != null || added
            TickStep(1, syncWord(R.string.join_step1), stringResource(R.string.join_step1_detail), done = true)
            if (typing) {
                TickStep(2, syncWord(R.string.join_step2_words), stringResource(R.string.join_step2_words_detail), done = read)
            } else {
                TickStep(2, stringResource(R.string.join_step2), syncWord(R.string.join_step2_detail), done = read)
            }
            TickStep(3, stringResource(R.string.join_step3), syncWord(R.string.join_step3_detail), done = added)
            Spacer(Modifier.height(Spacing.s3))
            DeviceNameField(name, { name = it }, "joinDeviceName")
            if (!typing) {
                InkButton(stringResource(R.string.join_type_instead), { typing = true }, style = InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_kb_keyboard), modifier = Modifier.testTag("joinType"))
            } else if (camera) {
                InkButton(stringResource(R.string.join_scan_instead), { typing = false }, style = InkButtonStyle.Quiet)
            }
        }
    }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        if (maxWidth >= 600.dp) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s6), verticalAlignment = Alignment.Top) {
                left(Modifier.weight(1f))
                right(Modifier.weight(1f))
            }
        } else {
            Column {
                right(Modifier.fillMaxWidth())
                Spacer(Modifier.height(Spacing.s4))
                left(Modifier.fillMaxWidth())
            }
        }
    }
    if (connecting || added || waiting != null) return
    Text(
        stringResource(R.string.join_existing),
        style = MaterialTheme.typography.bodySmall,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(top = Spacing.s3),
    )
    JoinThroughCloud(repository, onSignedIn = ::joinThroughCloud, onFailed = onFailed)
    JoinThroughWebDav(needsHttps = failure?.isInsecureTransport() == true, onSignedIn = ::joinThroughWebDav)
}

/**
 * The sync keys are gone from the Keystore (ADR 0002): the notes stay. [withCode] (a server): the recovery code syncs
 * the library again. Without a server: turn sync off here and set it up again from another device.
 */
@Composable
private fun KeysMissing(withCode: Boolean, onAction: () -> Unit) {
    org.inkstead.inkdesign.InkBanner(
        title = stringResource(R.string.sync_keys_missing_title),
        kind = org.inkstead.inkdesign.InkBannerKind.Warning,
        message = stringResource(if (withCode) R.string.sync_keys_missing_body else R.string.sync_keys_missing_no_server_body),
        actionLabel = stringResource(if (withCode) R.string.sync_recover_title else R.string.sync_turn_off),
        onAction = onAction,
        modifier = Modifier.fillMaxWidth().testTag("syncKeysMissing"),
    )
}

/** "Continue with WebDAV or Nextcloud" on the join page (SYN-19). */
@Composable
private fun JoinThroughWebDav(needsHttps: Boolean, onSignedIn: (org.inkstead.app.backup.WebDavCredentials) -> Unit) {
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    // Refused for plain http (#877): the form opens again, with "Edit address".
    LaunchedEffect(needsHttps) { if (needsHttps) open = true }
    Column(Modifier.fillMaxWidth().padding(top = Spacing.s3)) {
        InkButton(stringResource(R.string.join_webdav_button), { open = !open }, style = InkButtonStyle.Secondary, modifier = Modifier.fillMaxWidth().testTag("joinWebdav"))
        if (open) {
            Text(
                stringResource(R.string.join_webdav_body),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(vertical = Spacing.s2),
            )
            org.inkstead.app.backup.WebDavSignIn(
                confirmLabel = stringResource(R.string.join_webdav_confirm),
                busy = false,
                problem = null,
                tagPrefix = "joinWebdav",
                needsHttps = needsHttps,
                onSignedIn = onSignedIn,
            )
        }
    }
}

/** A numbered step that turns into a tick once it has happened (the join board). */
@Composable
private fun TickStep(number: Int, title: String, detail: String, done: Boolean) {
    val ink = LocalInkColors.current
    Row(Modifier.padding(vertical = Spacing.s1).semantics(mergeDescendants = true) {}) {
        Surface(
            color = if (done) ink.accent else ink.accentContainer,
            contentColor = if (done) ink.onAccent else ink.onAccentContainer,
            shape = MaterialTheme.shapes.extraLarge,
            modifier = Modifier.size(24.dp),
        ) {
            Box(contentAlignment = Alignment.Center) {
                if (done) {
                    Icon(painterResource(R.drawable.ic_check), contentDescription = stringResource(R.string.join_step_done), modifier = Modifier.size(14.dp))
                } else {
                    Text(number.toString(), style = MaterialTheme.typography.labelMedium)
                }
            }
        }
        Column(Modifier.padding(start = Spacing.s3)) {
            Text(title, style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

/** The dark frame behind the camera, as on the board, in both themes. */
/** The camera finder is always dark (qr-pairing.json's camera): the dark set's colors, whatever the theme. */
private val JoinDark = InkTokens.Theme.DARK.colors
private val JOIN_CAMERA_BACKGROUND = QrPairingTokens.camera(JoinDark)

/** The name other devices show for this one, as in the Turn on sync form. */
@Composable
private fun DeviceNameField(value: String, onValueChange: (String) -> Unit, tag: String) {
    InkTextField(value, onValueChange, stringResource(R.string.sync_device_name), modifier = Modifier.fillMaxWidth().testTag(tag), hint = stringResource(R.string.sync_device_name_hint), keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done))
}

/** "I lost my other devices" (SYN-08): the recovery code and the server. */
@Composable
private fun RecoverPage(repository: InkRepository, onRecovered: () -> Unit, onFailed: (Throwable) -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var code by rememberSaveable { mutableStateOf("") }
    var server by rememberSaveable { mutableStateOf("") }
    var working by remember { mutableStateOf(false) }
    val url = SyncText.normalizeServer(server)
    val normalized = SyncText.normalizeCode(code)

    Text(stringResource(R.string.recover_detail), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
    Spacer(Modifier.height(Spacing.s4))
    Card {
        Column(Modifier.padding(Spacing.s4)) {
            InkTextField(code, { code = it }, stringResource(R.string.recover_code_label), modifier = Modifier.fillMaxWidth().testTag("recoverCode"), lines = 2, keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false))
            Spacer(Modifier.height(Spacing.s2))
            InkTextField(server, { server = it }, stringResource(R.string.sync_server_label), modifier = Modifier.fillMaxWidth().testTag("recoverServer"), placeholder = stringResource(R.string.sync_server_placeholder), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, autoCorrectEnabled = false))
            Spacer(Modifier.height(Spacing.s3))
            Row(verticalAlignment = Alignment.CenterVertically) {
                InkButton(stringResource(R.string.recover_button), {
                        val target = url ?: return@InkButton
                        working = true
                        scope.launch {
                            runCatching { repository.recover(normalized, target, repository.defaultDeviceName) }
                                .onSuccess {
                                    org.inkstead.app.sync.AppSync.libraryOpened(repository)
                                    onRecovered()
                                }
                                .onFailure(onFailed)
                            working = false
                        }
                    }, enabled = !working && normalized.isNotEmpty() && url != null, modifier = Modifier.testTag("recoverButton"))
                if (working) {
                    CircularProgressIndicator(Modifier.padding(start = Spacing.s3).size(20.dp), strokeWidth = 2.dp)
                    Text(
                        stringResource(R.string.recover_working),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(start = Spacing.s2),
                    )
                }
            }
        }
    }
}

@Composable
private fun Card(content: @Composable () -> Unit) {
    if (lumenSyncOn()) {
        LumenCard(Modifier.fillMaxWidth()) { content() }
        return
    }
    Surface(color = LocalInkColors.current.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun SectionTitle(text: String) {
    if (lumenSyncOn()) {
        LumenSectionTitle(text)
        return
    }
    Text(
        text = text,
        style = MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s6, bottom = Spacing.s2),
    )
}

@Composable
private fun NavRow(@DrawableRes icon: Int, title: String, detail: String?, onClick: () -> Unit, tag: String, hue: LumenTileHue = LumenTileHue.Blue) {
    val ink = LocalInkColors.current
    if (lumenSyncOn()) {
        LumenSyncRow(icon, hue, onClick, Modifier.testTag(tag)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            if (detail != null) Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        return
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
        Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            if (detail != null) Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
    }
}

/** "Waiting for you" over "<name> wants to join" (design/sync.md, provisional): first under Devices, a tap answers it. */
@Composable
private fun WaitingDeviceRow(name: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag("syncWaitingDevice"),
    ) {
        Icon(painterResource(R.drawable.ic_device), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
        Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
            Text(stringResource(R.string.sync_waiting_for_you), style = MaterialTheme.typography.labelMedium, color = ink.accent)
            Text(
                stringResource(R.string.sync_wants_to_join, "\u2068$name\u2069"),
                style = MaterialTheme.typography.bodyLarge,
                color = ink.onSurface,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
    }
}

/** "Only this phone (tablet, computer) so far…": a Chromebook or desktop window is a computer. */
@Composable
private fun onlyThisLine(): Int {
    return when (org.inkstead.app.library.deviceForm()) {
        org.inkstead.app.library.AddDeviceWay.Form.Phone -> R.string.sync_only_this_phone
        org.inkstead.app.library.AddDeviceWay.Form.Tablet -> R.string.sync_only_this_tablet
        org.inkstead.app.library.AddDeviceWay.Form.Computer -> R.string.sync_only_this_computer
    }
}

/** How often the device list is read again while sync settings are open. */
private const val DEVICES_REFRESH_MS = 20_000L

@Composable
internal fun LumenSectionTitle(text: String) {
    Text(
        text, Modifier.padding(top = Spacing.s6, bottom = Spacing.s3).semantics { heading() },
        style = MaterialTheme.typography.titleLarge, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
        color = LocalInkColors.current.onSurface,
    )
}
