// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkIconButton

/**
 * A page pushed inside a Settings group (flow 8 top fix 1): it takes the group's place, with a back arrow and its
 * title, and Back (or the predictive back gesture) returns to the group.
 */
internal sealed interface SettingsPage {
    val title: Int

    data object Shortcuts : SettingsPage { override val title = R.string.settings_keyboard_shortcuts }

    data class Licenses(val parties: List<ThirdParty>, val crates: List<ThirdParty>) : SettingsPage { override val title = R.string.about_licenses }

    data object WhatLeaves : SettingsPage { override val title = R.string.privacy_what_leaves }

    data object CrashReports : SettingsPage { override val title = R.string.privacy_leaves_crash_title }
}

/** Opens a page in the current group; null outside a group page (the dialogs stand in). */
internal val LocalSettingsPages = staticCompositionLocalOf<((SettingsPage) -> Unit)?> { null }

@Composable
internal fun SettingsPageView(page: SettingsPage, onOpenPart: ((WhatLeavesPart) -> Unit)? = null, onBack: () -> Unit) {
    val ink = LocalInkColors.current
    BackHandler(onBack = onBack)
    Column(Modifier.fillMaxSize().testTag("settingsSubPage")) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = Spacing.s1)) {
            InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), onBack, modifier = Modifier.testTag("settingsSubPageBack"), tint = ink.onSurface)
            Text(
                stringResource(page.title),
                style = MaterialTheme.typography.titleLarge,
                color = ink.onSurface,
                modifier = Modifier.padding(start = Spacing.s2).semantics { heading() },
            )
        }
        HorizontalDivider(color = ink.outline)
        when (page) {
            is SettingsPage.Licenses -> LicensesBody(page.parties, page.crates, Modifier.fillMaxSize().widthIn(max = 640.dp).padding(horizontal = Spacing.s4))
            else -> Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Spacing.s4, vertical = Spacing.s3).widthIn(max = 640.dp),
            ) {
                when (page) {
                    SettingsPage.Shortcuts -> ShortcutsBody()
                    SettingsPage.WhatLeaves -> WhatLeavesBody(onOpenPart)
                    SettingsPage.CrashReports -> org.inkstead.app.crash.CrashSettingsSection()
                    else -> Unit
                }
            }
        }
    }
}
