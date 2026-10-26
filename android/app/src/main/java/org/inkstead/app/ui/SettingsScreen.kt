// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.BuildConfig
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

/** Settings, with the About section that shows the core version. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(coreVersion: CoreBridge.Version, onBack: () -> Unit) {
    val ink = LocalInkColors.current
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.settings), style = MaterialTheme.typography.titleLarge) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(painterResource(R.drawable.ic_back), contentDescription = stringResource(R.string.back))
                    }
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
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier
                .padding(padding)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState()),
        ) {
            Column(
                modifier = Modifier
                    .widthIn(max = 640.dp)
                    .padding(horizontal = Spacing.s4),
            ) {
                Group(title = null) {
                    SettingRow(R.string.settings_sync_and_devices, value = null)
                }
                Group(title = stringResource(R.string.settings_about)) {
                    SettingRow(R.string.about_app_version, BuildConfig.VERSION_NAME)
                    HorizontalDivider(color = ink.outline)
                    val core = if (coreVersion.isNative) {
                        coreVersion.value
                    } else {
                        stringResource(R.string.about_core_stub, coreVersion.value)
                    }
                    SettingRow(R.string.about_core_version, core, Modifier.testTag("coreVersion"))
                    HorizontalDivider(color = ink.outline)
                    SettingRow(R.string.about_license, stringResource(R.string.about_license_value))
                }
            }
        }
    }
}

@Composable
private fun Group(title: String?, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    if (title != null) {
        Text(
            text = title,
            style = MaterialTheme.typography.labelMedium,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s6, bottom = Spacing.s2),
        )
    }
    Surface(
        color = ink.surfaceRaised,
        shape = MaterialTheme.shapes.large,
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = if (title == null) Spacing.s4 else 0.dp),
    ) {
        Column { content() }
    }
}

@Composable
private fun SettingRow(@StringRes label: Int, value: String?, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .semantics(mergeDescendants = true) {}
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3),
    ) {
        Text(
            text = stringResource(label),
            style = MaterialTheme.typography.bodyLarge,
            color = ink.onSurface,
            modifier = Modifier.weight(1f),
        )
        if (value != null) {
            Text(text = value, style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
        }
    }
}
