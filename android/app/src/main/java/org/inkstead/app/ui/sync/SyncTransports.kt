// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import androidx.annotation.DrawableRes
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.LanPeer
import org.inkstead.app.library.SYNC_PLATFORM
import org.inkstead.app.library.SyncChoice
import org.inkstead.app.library.SyncMethod
import org.inkstead.app.library.SyncOffer
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.SyncText
import org.inkstead.app.library.Transport
import org.inkstead.app.library.TransportText
import org.inkstead.app.lumen.sync.LumenSync
import org.inkstead.app.lumen.sync.lumenSyncOn
import org.inkstead.app.sync.CloudConfig
import org.inkstead.app.sync.CloudSignIn
import org.inkstead.app.sync.OAuthRedirects
import org.inkstead.app.ui.ConfirmDialog
import org.inkstead.app.library.isInsecureTransport
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkRadio
import org.inkstead.inkdesign.InkSwitch
import org.inkstead.inkdesign.InkTextField
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.LumenSettingsTile
import org.inkstead.inkdesign.LumenTileHue

/*
 * M2b part 2 on the sync screens (flow 7): "Choose how to sync" with sync off, the transports of
 * a library with sync on (server, own cloud, same Wi-Fi with the devices nearby), joining through
 * the own cloud, and the transport line on the status cards.
 */

private val PROVIDERS = CloudProvider.entries

/** What this build can offer on "Choose how to sync". */
fun syncOffer(): SyncOffer =
    SyncOffer(inkstead = CloudConfig.inksteadSyncUrl != null, providers = CloudProvider.entries.filter { CloudConfig.isConfigured(it) })

/**
 * "Choose how to sync": the four methods as a list to pick from. The panel for the picked one
 * follows under it ([SyncMethodPanel]; the own server form stays in SyncSettingsScreen).
 */
@Composable
fun ChooseHowToSync(selected: SyncMethod, onSelect: (SyncMethod) -> Unit) {
    val ink = LocalInkColors.current
    // Lumen: in line with the section title above and the words on the card under it.
    val lumen = lumenSyncOn()
    Text(
        stringResource(R.string.sync_choose_title),
        style = MaterialTheme.typography.titleMedium,
        color = ink.onSurface,
        modifier = if (lumen) Modifier.padding(start = Spacing.s4) else Modifier,
    )
    Spacer(Modifier.height(Spacing.s3))
    val offer = remember { syncOffer() }
    TransportCard {
        // Lumen lists only the ways this build has; the classic page dims the others.
        val methods = if (lumen) LumenSync.ways(offer) else SyncMethod.entries
        methods.forEachIndexed { i, method ->
            if (i > 0) HorizontalDivider(color = ink.outline)
            val dimmed = SyncChoice.dimmed(method, offer)
            val available = dimmed == null
            MethodRow(
                icon = methodIcon(method),
                hue = LumenSync.wayHue(method),
                title = methodTitle(method),
                detail = methodLine(method, dimmed),
                selected = method == selected,
                enabled = available,
                tag = "syncMethod-${method.name}",
                onClick = { onSelect(method) },
            )
        }
    }
    // flow 7: the promise under the ways to sync.
    Text(
        stringResource(R.string.sync_choose_e2e),
        style = MaterialTheme.typography.bodySmall,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(top = Spacing.s2, start = if (lumen) Spacing.s4 else Spacing.s1),
    )
    Spacer(Modifier.height(Spacing.s4))
}

/** The panel for [method] under the list (not for the own server, which has its own form). */
@Composable
fun SyncMethodPanel(
    method: SyncMethod,
    repository: InkRepository,
    onEnabled: (recoveryCode: String?) -> Unit,
    onFailed: (Throwable) -> Unit,
    /** A provider picked on the first run: its sign-in starts at once, once. */
    signInWith: CloudProvider? = null,
    /** Same Wi-Fi picked on the first run: sync turns on at once, once, with this device's name. */
    turnOnWifi: Boolean = false,
) {
    when (method) {
        SyncMethod.Server -> Unit
        SyncMethod.Inkstead -> CloudConfig.inksteadSyncUrl?.let { url ->
            TurnOnPanel(repository, intro = stringResource(R.string.sync_option_inkstead_detail), server = url, onEnabled = onEnabled, onFailed = onFailed)
        }
        SyncMethod.Wifi -> TurnOnPanel(
            repository,
            intro = stringResource(R.string.wifi_intro),
            server = TransportText.LAN_ONLY_SERVER,
            onEnabled = onEnabled,
            onFailed = onFailed,
            startAtOnce = turnOnWifi,
            // No server keeps a recovery copy, so the code would bring nothing back (as on iOS).
            recovery = false,
        )
        SyncMethod.Cloud -> CloudPanel(repository, onEnabled, onFailed, signInWith)
    }
}

/** A device name and "Turn on sync" for a method without a form of its own. */
@Composable
private fun TurnOnPanel(
    repository: InkRepository,
    intro: String,
    server: String,
    onEnabled: (String?) -> Unit,
    onFailed: (Throwable) -> Unit,
    startAtOnce: Boolean = false,
    /** Whether turning sync on shows the recovery code. */
    recovery: Boolean = true,
) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var name by rememberSaveable { mutableStateOf(repository.defaultDeviceName) }
    var working by remember { mutableStateOf(false) }
    fun turnOn() {
        working = true
        scope.launch {
            val deviceName = name.trim().ifEmpty { repository.defaultDeviceName }
            runCatching {
                repository.io {
                    enableSync(server, deviceName, SYNC_PLATFORM)
                    if (recovery) runCatching { recoveryCode() }.getOrNull() else null
                }
            }.onSuccess { code ->
                repository.refreshSync()
                onEnabled(code)
            }.onFailure(onFailed)
            working = false
        }
    }
    var started by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(startAtOnce) {
        if (startAtOnce && !started) {
            started = true
            turnOn()
        }
    }
    TransportCard {
        Column(Modifier.padding(Spacing.s4)) {
            Text(intro, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s3))
            InkTextField(name, { name = it }, stringResource(R.string.sync_device_name), modifier = Modifier.fillMaxWidth().testTag("syncMethodDeviceName"), hint = stringResource(R.string.sync_device_name_hint), keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done))
            Spacer(Modifier.height(Spacing.s3))
            Row(verticalAlignment = Alignment.CenterVertically) {
                InkButton(stringResource(R.string.sync_turn_on), ::turnOn, enabled = !working, modifier = Modifier.testTag("syncMethodTurnOn"))
                if (working) CircularProgressIndicator(Modifier.padding(start = Spacing.s3).size(20.dp), strokeWidth = 2.dp)
            }
        }
    }
}

/** "Your own cloud": sign in to Google Drive, OneDrive or Dropbox on the first device. */
@Composable
private fun CloudPanel(repository: InkRepository, onEnabled: (String?) -> Unit, onFailed: (Throwable) -> Unit, signInWith: CloudProvider?) {
    val ink = LocalInkColors.current
    // Sync was off, so this turned it on: show the new recovery code, as for a server.
    val signIn = rememberCloudSignIn(repository, onDone = onEnabled, onFailed = onFailed)
    var started by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(signInWith) {
        if (signInWith != null && !started && CloudConfig.isConfigured(signInWith)) {
            started = true
            signIn.start(signInWith, join = false)
        }
    }
    TransportCard {
        Column(Modifier.padding(Spacing.s4)) {
            Text(stringResource(R.string.cloud_intro), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s2))
            Text(stringResource(R.string.cloud_folder_note), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        PROVIDERS.forEach { provider ->
            HorizontalDivider(color = ink.outline)
            ProviderRow(provider, signIn, join = false)
        }
        SignInProgress(signIn)
    }
}

/**
 * On the join page: join a library whose devices sync through the own cloud (SYN-29). After the
 * sign-in, [onSignedIn] gets the provider and the redirect URL; the join page then starts the
 * join and shows the code to compare, as for a QR code.
 */
@Composable
fun JoinThroughCloud(repository: InkRepository, onSignedIn: (CloudProvider, String) -> Unit, onFailed: (Throwable) -> Unit) {
    val ink = LocalInkColors.current
    val signIn = rememberCloudSignIn(repository, onDone = {}, onFailed = onFailed)
    signIn.onJoinRedirect = onSignedIn
    Spacer(Modifier.height(Spacing.s6))
    Text(stringResource(R.string.join_cloud_title), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
    Spacer(Modifier.height(Spacing.s1))
    Text(stringResource(R.string.join_cloud_detail), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
    Spacer(Modifier.height(Spacing.s3))
    TransportCard {
        PROVIDERS.forEachIndexed { i, provider ->
            if (i > 0) HorizontalDivider(color = ink.outline)
            ProviderRow(provider, signIn, join = true)
        }
        SignInProgress(signIn, joining = true)
    }
}

@Composable
private fun ProviderRow(provider: CloudProvider, signIn: CloudSignInState, join: Boolean) {
    val ink = LocalInkColors.current
    val configured = CloudConfig.isConfigured(provider)
    val name = TransportText.providerName(provider)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag("cloud-${provider.name}"),
    ) {
        if (lumenSyncOn()) {
            LumenSettingsTile(painterResource(R.drawable.ic_cloud), if (configured) LumenTileHue.Cobalt else LumenTileHue.Gray)
        } else {
            Icon(painterResource(R.drawable.ic_cloud), contentDescription = null, tint = if (configured) ink.accent else ink.onSurfaceMuted, modifier = Modifier.size(22.dp))
        }
        Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
            Text(name, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            Text(
                if (configured) stringResource(R.string.cloud_sign_in_detail) else stringResource(R.string.sync_not_configured),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
            )
        }
        InkButton(stringResource(if (join) R.string.join_cloud_with else R.string.cloud_sign_in), { signIn.start(provider, join) }, style = InkButtonStyle.Secondary, enabled = configured && !signIn.busy, modifier = Modifier.padding(start = Spacing.s2).testTag("cloudSignIn-${provider.name}"))
    }
}

/** "Finish signing in in your browser", or the spinner while the core connects or joins. */
@Composable
private fun SignInProgress(signIn: CloudSignInState, joining: Boolean = false) {
    val ink = LocalInkColors.current
    val waiting = signIn.waiting
    val working = signIn.working
    if (waiting == null && working == null) return
    HorizontalDivider(color = ink.outline)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s3).testTag("cloudProgress"),
    ) {
        CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
        Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
            if (working != null) {
                val name = TransportText.providerName(working)
                Text(
                    if (joining) stringResource(R.string.join_cloud_waiting) else stringResource(R.string.cloud_working, name),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurface,
                )
                if (joining) {
                    Text(stringResource(R.string.join_cloud_waiting_detail), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
            } else {
                Text(stringResource(R.string.cloud_waiting), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
            }
        }
        if (working == null) {
            InkButton(stringResource(R.string.cancel), { signIn.cancel() }, style = InkButtonStyle.Quiet)
        }
    }
}

/**
 * Signing in to a cloud from one screen: [start] asks the core for the sign-in page and opens it
 * in a Custom Tab; the redirect comes back through [OAuthRedirects] and is handed to the core
 * (`cloudAuthFinish`), or to [onJoinRedirect] when joining. With the stub core there is no
 * page to open, so the redirect is made up at once.
 */
@Stable
class CloudSignInState internal constructor(
    private val repository: InkRepository,
    private val scope: CoroutineScope,
    private val openPage: (String) -> Boolean,
    private val noBrowser: () -> String,
    private val pendingState: androidx.compose.runtime.MutableState<String?>,
) {
    /** Called with the recovery code after connecting (null after joining or without one). */
    internal var onDone: (String?) -> Unit = {}
    internal var onFailed: (Throwable) -> Unit = {}

    /** When joining: gets the provider and the redirect URL, to start the join with. */
    internal var onJoinRedirect: (CloudProvider, String) -> Unit = { _, _ -> }

    /** The provider whose sign-in page is open, waiting for the redirect. */
    val waiting: CloudProvider? get() = pending()?.first

    /** The provider the core is connecting to (or joining through) now. */
    var working by mutableStateOf<CloudProvider?>(null)
        private set

    val busy: Boolean get() = waiting != null || working != null

    private fun pending(): Pair<CloudProvider, Boolean>? {
        val value = pendingState.value ?: return null
        val provider = CloudProvider.entries.firstOrNull { it.name == value.substringAfter(':') } ?: return null
        return provider to value.startsWith("join:")
    }

    fun start(provider: CloudProvider, join: Boolean) {
        if (busy) return
        val clientId = CloudConfig.clientId(provider)
        // A redirect left over from an earlier, abandoned sign-in must not finish this one.
        OAuthRedirects.take()
        pendingState.value = (if (join) "join:" else "connect:") + provider.name
        scope.launch {
            runCatching {
                val request = if (join) repository.cloudAuthStartForJoin(provider, clientId) else repository.cloudAuthStart(provider, clientId)
                if (!repository.core.isNative) {
                    OAuthRedirects.deliver("${TransportText.redirectUri(provider)}?code=stub&state=${request.state}")
                } else if (!openPage(request.url)) {
                    throw IllegalStateException(noBrowser())
                }
            }.onFailure {
                pendingState.value = null
                onFailed(it)
            }
        }
    }

    fun cancel() {
        pendingState.value = null
    }

    /** Hands a waiting redirect to the core, when this screen started the sign-in. */
    internal suspend fun handleRedirect() {
        val (provider, join) = pending() ?: return
        val url = OAuthRedirects.take() ?: return
        pendingState.value = null
        if (join) {
            // The join page takes over: it shows the code and waits for the other device.
            onJoinRedirect(provider, url)
            return
        }
        working = provider
        // onDone runs before this coroutine suspends again: the screen may leave composition
        // as soon as the new status shows.
        runCatching { repository.cloudAuthFinish(url) }.onSuccess { onDone(null) }.onFailure(onFailed)
        working = null
    }
}

@Composable
fun rememberCloudSignIn(repository: InkRepository, onDone: (recoveryCode: String?) -> Unit, onFailed: (Throwable) -> Unit): CloudSignInState {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    // "connect:GoogleDrive" or "join:Dropbox" while the browser is open; survives rotation.
    val pending = rememberSaveable { mutableStateOf<String?>(null) }
    val state = remember(repository) {
        CloudSignInState(
            repository = repository,
            scope = scope,
            openPage = { url -> CloudSignIn.open(context, url) },
            noBrowser = { uiResources.getString(R.string.cloud_no_browser) },
            pendingState = pending,
        )
    }
    state.onDone = onDone
    state.onFailed = onFailed
    val redirect by OAuthRedirects.urls.collectAsState()
    LaunchedEffect(redirect, pending.value) {
        if (redirect != null) state.handleRedirect()
    }
    return state
}

/**
 * With sync on: how this library syncs (server, Google Drive, OneDrive, Dropbox, same Wi-Fi), with
 * connect and disconnect for the clouds, the LAN switch, and the devices found nearby.
 */
@Composable
fun TransportsSection(repository: InkRepository, onFailed: (Throwable) -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val status = repository.syncStatus
    val active = TransportText.active(status)
    val server = TransportText.serverOf(status)
    var disconnect by remember { mutableStateOf<CloudProvider?>(null) }
    var peers by remember { mutableStateOf<List<LanPeer>>(emptyList()) }
    // SYN-19: folder sync over WebDAV or Nextcloud.
    var webDavOpen by remember { mutableStateOf(false) }
    var webDavBusy by remember { mutableStateOf(false) }
    var webDavProblem by remember { mutableStateOf<String?>(null) }
    // #877: the setup was refused for plain http, or the running sync stopped on it.
    var webDavSetupNeedsHttps by remember { mutableStateOf(false) }
    var webDavNeedsHttps by remember { mutableStateOf(false) }
    var webDavAccount by remember { mutableStateOf<Pair<String, String>?>(null) }
    var webDavLine by remember { mutableStateOf<String?>(null) }
    var disconnectWebDav by remember { mutableStateOf(false) }
    // Y4 (Ali 2026-11-27): only the ways in use show; the others wait behind "Add another way".
    var moreWays by remember { mutableStateOf(false) }
    LaunchedEffect(status) {
        webDavAccount = runCatching { repository.webDavAccount() }.getOrNull()
        webDavLine = webDavAccount?.let { (url, user) ->
            org.inkstead.app.backup.BackupText.serverLine(org.inkstead.app.backup.BackupSettings.NONE.copy(url = url, user = user))
        }
        webDavNeedsHttps = webDavAccount != null && runCatching { repository.webDavNeedsHttps() }.getOrDefault(false)
    }
    val signIn = rememberCloudSignIn(repository, onDone = {}, onFailed = onFailed)
    LaunchedEffect(status, repository.lanEnabled) {
        peers = if (repository.lanEnabled) {
            val found = runCatching { repository.io { lanPeers() } }.getOrDefault(emptyList())
            val roster = runCatching { repository.io { devices() } }.getOrNull()
            TransportText.peersNearby(found, roster)
        } else {
            emptyList()
        }
    }

    if (lumenSyncOn()) LumenSectionTitle(stringResource(R.string.lumen_sync_how)) else Text(
        stringResource(R.string.transports_title),
        style = MaterialTheme.typography.labelMedium,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s6, bottom = Spacing.s2),
    )
    TransportCard {
        if (server != null) {
            TransportRow(
                icon = R.drawable.ic_server,
                hue = LumenTileHue.Slate,
                title = "\u2066${hostOf(server)}\u2069",
                detail = stringResource(if (Transport.Server in active) R.string.server_reachable else R.string.server_unreachable),
                tag = "transport-Server",
            )
            HorizontalDivider(color = ink.outline)
        }
        PROVIDERS.forEach { provider ->
            val inUse = TransportText.usesCloud(status, provider)
            if (!inUse && !moreWays) return@forEach
            val configured = CloudConfig.isConfigured(provider)
            val name = TransportText.providerName(provider)
            TransportRow(
                icon = R.drawable.ic_cloud,
                hue = LumenTileHue.Cobalt,
                title = name,
                detail = when {
                    inUse -> stringResource(R.string.cloud_active)
                    configured -> stringResource(R.string.cloud_not_connected)
                    else -> stringResource(R.string.sync_not_configured)
                },
                tag = "transport-${provider.name}",
            ) {
                if (inUse) {
                    InkButton(stringResource(R.string.cloud_disconnect), { disconnect = provider }, style = InkButtonStyle.QuietDanger, modifier = Modifier.testTag("cloudDisconnect-${provider.name}"))
                } else {
                    InkButton(stringResource(R.string.cloud_connect), { signIn.start(provider, join = false) }, style = InkButtonStyle.Quiet, enabled = configured && !signIn.busy, modifier = Modifier.testTag("cloudConnect-${provider.name}"))
                }
            }
            HorizontalDivider(color = ink.outline)
        }
        val webDavInUse = Transport.WebDav in TransportText.ways(status) || webDavLine != null
        if (webDavInUse || moreWays || webDavOpen) TransportRow(
            icon = R.drawable.ic_server,
            hue = LumenTileHue.Slate,
            title = stringResource(R.string.sync_webdav_title),
            detail = if (webDavNeedsHttps) {
                stringResource(R.string.wd_use_https)
            } else {
                webDavLine?.let { "\u2066$it\u2069" } ?: stringResource(R.string.sync_webdav_hint)
            },
            tag = "transport-WebDav",
        ) {
            if (webDavInUse) {
                InkButton(stringResource(R.string.cloud_disconnect), { disconnectWebDav = true }, style = InkButtonStyle.QuietDanger, modifier = Modifier.testTag("webdavDisconnect"))
            }
            InkButton(stringResource(
                        when {
                            webDavOpen -> R.string.cancel
                            webDavNeedsHttps -> R.string.wd_edit_address
                            webDavInUse -> R.string.sync_webdav_sign_in_again
                            else -> R.string.sync_webdav_set_up
                        },
                    ), { webDavOpen = !webDavOpen; webDavSetupNeedsHttps = false }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("webdavSetUp"))
        }
        if (webDavOpen) {
            Column(Modifier.padding(start = Spacing.s4, end = Spacing.s4, bottom = Spacing.s3)) {
                org.inkstead.app.backup.WebDavSignIn(
                    confirmLabel = stringResource(R.string.sync_webdav_turn_on),
                    busy = webDavBusy,
                    problem = webDavProblem,
                    tagPrefix = "syncWebdav",
                    // The running sync stopped on plain http (#877): its address and user name to edit.
                    needsHttps = webDavSetupNeedsHttps || (webDavNeedsHttps && webDavProblem == null),
                    prefill = webDavAccount.takeIf { webDavNeedsHttps },
                ) { c ->
                    webDavBusy = true
                    webDavProblem = null
                    webDavSetupNeedsHttps = false
                    scope.launch {
                        runCatching { repository.connectWebDav(c.url, c.user, c.password) }
                            .onSuccess { webDavOpen = false }
                            .onFailure {
                                webDavSetupNeedsHttps = it.isInsecureTransport()
                                webDavProblem = org.inkstead.app.library.SyncErrors.clean(it.message) ?: it.message
                            }
                        webDavBusy = false
                    }
                }
            }
        }
        if (webDavInUse || moreWays || webDavOpen) HorizontalDivider(color = ink.outline)
        TransportRow(
            icon = R.drawable.ic_wifi,
            hue = LumenTileHue.Teal,
            title = stringResource(R.string.lan_title),
            detail = when {
                !repository.lanEnabled -> stringResource(R.string.lan_detail)
                // The list below is what counts: "no devices" only when it is empty.
                peers.isNotEmpty() -> pluralStringResource(R.plurals.lan_peers_nearby, peers.size, peers.size)
                else -> stringResource(R.string.lan_none)
            },
            tag = "transport-Lan",
        ) {
            InkSwitch(
                checked = repository.lanEnabled,
                onCheckedChange = { repository.setLanSync(it) },
                modifier = Modifier.testTag("lanSwitch"),
            )
        }
        peers.forEach { peer ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = Spacing.s4 + 22.dp + Spacing.s3, end = Spacing.s4, bottom = Spacing.s2)
                    .testTag("lanPeer-${peer.deviceId}"),
            ) {
                Text(peer.name, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.weight(1f))
                Text(
                    stringResource(if (peer.connected) R.string.lan_peer_connected else R.string.lan_peer_found),
                    style = MaterialTheme.typography.bodySmall,
                    color = if (peer.connected) ink.success else ink.onSurfaceMuted,
                )
            }
        }
        val hidden = !moreWays && (PROVIDERS.any { !TransportText.usesCloud(status, it) } || !webDavInUse)
        if (hidden) {
            HorizontalDivider(color = ink.outline)
            org.inkstead.inkdesign.InkSettingsValueRow(
                title = stringResource(R.string.sync_add_another_way),
                value = "",
                onClick = { moreWays = true },
                modifier = Modifier.testTag("transportsMore"),
            )
        }
        SignInProgress(signIn)
    }

    if (disconnectWebDav) {
        ConfirmDialog(
            title = stringResource(R.string.cloud_disconnect_title, "WebDAV"),
            text = stringResource(R.string.cloud_disconnect_text, "WebDAV"),
            confirmLabel = stringResource(R.string.cloud_disconnect),
            onDismiss = { disconnectWebDav = false },
            onConfirm = {
                disconnectWebDav = false
                scope.launch { runCatching { repository.disableWebDavSync() }.onFailure(onFailed) }
            },
        )
    }

    disconnect?.let { provider ->
        val name = TransportText.providerName(provider)
        ConfirmDialog(
            title = stringResource(R.string.cloud_disconnect_title, name),
            text = stringResource(R.string.cloud_disconnect_text, name),
            confirmLabel = stringResource(R.string.cloud_disconnect),
            onDismiss = { disconnect = null },
            onConfirm = {
                disconnect = null
                scope.launch { runCatching { repository.disableCloudSync(provider) }.onFailure(onFailed) }
            },
        )
    }
}

/** "sync.example.org · Same Wi-Fi · Google Drive": the active transports, for status cards. */
@Composable
fun transportsSummary(status: SyncStatus): String {
    val labels = TransportText.active(status).map { transportLabel(it, status) }
    if (labels.isNotEmpty()) return labels.joinToString(" · ")
    // Same Wi-Fi with no other device nearby still syncs that way, not "nothing right now".
    if (SyncText.aloneOnWifi(status)) return stringResource(R.string.lan_title)
    val server = TransportText.serverOf(status)
    return when {
        server != null -> "\u2066${hostOf(server)}\u2069"
        status.state == SyncState.Off -> ""
        else -> stringResource(R.string.transports_none)
    }
}

@Composable
fun transportLabel(transport: Transport, status: SyncStatus): String = when (transport) {
    Transport.Server -> "\u2066${hostOf(TransportText.serverOf(status))}\u2069"
    Transport.Lan -> stringResource(R.string.lan_title)
    Transport.GoogleDrive, Transport.OneDrive, Transport.Dropbox ->
        TransportText.providerName(TransportText.providerOf(transport) ?: CloudProvider.GoogleDrive)
    // A product name, the same in every language.
    Transport.ICloud -> "iCloud"
    Transport.WebDav -> "WebDAV"
}

@DrawableRes
internal fun methodIcon(method: SyncMethod): Int = when (method) {
    SyncMethod.Inkstead -> R.drawable.ic_synced
    SyncMethod.Cloud -> R.drawable.ic_cloud
    SyncMethod.Server -> R.drawable.ic_server
    SyncMethod.Wifi -> R.drawable.ic_wifi
}

/** The speed and price line, or why the way is dimmed in this build. */
@Composable
internal fun methodLine(method: SyncMethod, dimmed: SyncChoice.Dimmed?): String = when (dimmed) {
    null -> methodDetail(method)
    SyncChoice.Dimmed.NotAvailableYet -> stringResource(R.string.sync_option_inkstead_unavailable)
    SyncChoice.Dimmed.NotConfigured -> stringResource(R.string.sync_option_cloud_unavailable)
}

@Composable
internal fun methodTitle(method: SyncMethod): String = when (method) {
    SyncMethod.Inkstead -> stringResource(R.string.sync_option_inkstead)
    SyncMethod.Cloud -> stringResource(R.string.sync_option_cloud)
    SyncMethod.Server -> stringResource(R.string.sync_option_server)
    SyncMethod.Wifi -> stringResource(R.string.sync_option_wifi)
}

@Composable
internal fun methodDetail(method: SyncMethod): String = when (method) {
    SyncMethod.Inkstead -> stringResource(R.string.sync_option_inkstead_detail)
    SyncMethod.Cloud -> stringResource(R.string.sync_option_cloud_detail)
    SyncMethod.Server -> stringResource(R.string.sync_option_server_detail)
    SyncMethod.Wifi -> stringResource(R.string.sync_option_wifi_detail)
}

@Composable
private fun TransportCard(content: @Composable () -> Unit) {
    if (lumenSyncOn()) {
        LumenCard(Modifier.fillMaxWidth()) { content() }
        return
    }
    Surface(color = LocalInkColors.current.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun MethodRow(
    @DrawableRes icon: Int,
    hue: LumenTileHue,
    title: String,
    detail: String,
    selected: Boolean,
    enabled: Boolean,
    tag: String,
    onClick: () -> Unit,
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(enabled = enabled, role = Role.RadioButton, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag(tag),
    ) {
        if (lumenSyncOn()) {
            LumenSettingsTile(painterResource(icon), hue)
        } else {
            Icon(painterResource(icon), contentDescription = null, tint = if (enabled) ink.accent else ink.onSurfaceMuted, modifier = Modifier.size(22.dp))
        }
        Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = if (enabled) ink.onSurface else ink.onSurfaceMuted)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        InkRadio(selected = selected, onClick = null, enabled = enabled)
    }
}

@Composable
private fun TransportRow(
    @DrawableRes icon: Int,
    hue: LumenTileHue,
    title: String,
    detail: String,
    tag: String,
    trailing: @Composable (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
            .testTag(tag),
    ) {
        if (lumenSyncOn()) {
            LumenSettingsTile(painterResource(icon), hue)
        } else {
            Icon(painterResource(icon), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
        }
        Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        trailing?.invoke()
    }
}

/** The transports line in the sidebar card, or null when there is nothing to say. */
@Composable
fun transportsLine(status: SyncStatus): String? =
    if (!status.isOn) null else transportsSummary(status).takeIf { it.isNotEmpty() }
