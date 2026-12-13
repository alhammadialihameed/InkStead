// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.importer

import org.inkstead.app.lumen.extras.TonalAction
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.ui.ImportFlow
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

@Composable
internal fun ImportDestination(flow: ImportFlow) {
    var browsing by remember { mutableStateOf(false) }
    val root = stringResource(R.string.library)
    val button = Modifier.fillMaxWidth().heightIn(min = 48.dp)
    TonalAction(
        stringResource(R.string.lumen_import_into, "\u2068${flow.folder.ifEmpty { root }}\u2069"),
        { browsing = true }, modifier = button.testTag("importDestination"),
    )
    if (!browsing) return
    var path by remember { mutableStateOf(flow.folder) }
    var folders by remember(path) { mutableStateOf<List<LibraryItem>?>(null) }
    var failed by remember(path) { mutableStateOf(false) }
    LaunchedEffect(path) {
        try {
            folders = flow.folders(path)
        } catch (_: Exception) {
            failed = true
        }
    }
    InkAlertDialog(
        onDismissRequest = { browsing = false },
        title = { Text(path.ifEmpty { root }) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                if (path.isNotEmpty()) {
                    InkButton(stringResource(R.string.lumen_import_up), { path = LibraryPaths.parentOf(path) },
                        modifier = button.testTag("importUp"), style = InkButtonStyle.Quiet)
                }
                if (failed) Text(stringResource(R.string.lumen_import_folder_error))
                folders?.forEach { folder ->
                    InkButton(folder.name, { path = folder.path }, modifier = button.testTag("importFolder-${folder.path}"),
                        style = InkButtonStyle.Secondary)
                }
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.lumen_import_here), { flow.folder = path; browsing = false },
                enabled = folders != null, modifier = Modifier.testTag("importHere"))
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), { browsing = false }, style = InkButtonStyle.Quiet) },
    )
}

@Composable
internal fun ImportAvailability(partial: Boolean = false): Boolean {
    val manager = LocalContext.current.getSystemService(ConnectivityManager::class.java)
    fun online() = manager.getNetworkCapabilities(manager.activeNetwork)
        ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true
    var connected by remember(manager) { mutableStateOf(online()) }
    DisposableEffect(manager) {
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                connected = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
            }

            override fun onLost(network: Network) { connected = false }
        }
        manager.registerDefaultNetworkCallback(callback)
        onDispose { manager.unregisterNetworkCallback(callback) }
    }
    if (!connected || partial) {
        Text(
            stringResource(if (partial) R.string.lumen_import_download else R.string.lumen_import_offline),
            Modifier.testTag("importAvailability"), style = MaterialTheme.typography.bodyMedium,
        )
    }
    return connected
}
