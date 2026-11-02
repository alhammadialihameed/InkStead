// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import androidx.activity.compose.BackHandler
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
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ui.isolate

/** The value of the Settings row: Off, Locked or Unlocked. */
fun encryptionValue(status: EncryptionStatus): Int = when {
    !status.setUp -> R.string.enc_value_off
    status.unlocked -> R.string.enc_value_unlocked
    else -> R.string.enc_value_locked
}

/** The label of a "Lock after" choice. */
fun autoLockLabel(minutes: Int): Int = when (minutes) {
    0 -> R.string.enc_lock_leave
    1 -> R.string.enc_lock_1
    5 -> R.string.enc_lock_5
    15 -> R.string.enc_lock_15
    else -> R.string.enc_lock_60
}

/**
 * Settings › Encrypted notes (SYN-23): choose a password, or the status with Unlock or Lock now,
 * Lock after, Change password, the recovery code and what is encrypted. The sheets are the
 * app frame's (EncryptionDialogs).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun EncryptionSettingsScreen(actions: EncryptionActions, onBack: () -> Unit) {
    val ink = LocalInkColors.current
    val model = actions.model
    BackHandler(onBack = onBack)
    LaunchedEffect(model) { model.refresh() }
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.enc_settings_title), style = MaterialTheme.typography.titleLarge) },
                navigationIcon = {
                    IconButton(onClick = onBack, modifier = Modifier.testTag("encryptionBack")) {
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
        Box(Modifier.padding(padding).fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(
                Modifier
                    .widthIn(max = 640.dp)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s4)
                    .testTag("encryptionSettings"),
            ) {
                if (model.status.setUp) SetUpPage(actions) else NotSetUpPage(actions)
            }
        }
    }
}

@Composable
private fun NotSetUpPage(actions: EncryptionActions) {
    val ink = LocalInkColors.current
    Card {
        Column(Modifier.padding(Spacing.s4)) {
            Text(stringResource(R.string.enc_settings_intro), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s4))
            Button(
                onClick = { actions.model.startSetUp() },
                colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                modifier = Modifier.testTag("encryptionChoosePassword"),
            ) { Text(stringResource(R.string.enc_setup_title)) }
        }
    }
}

@Composable
private fun SetUpPage(actions: EncryptionActions) {
    val ink = LocalInkColors.current
    val view = androidx.compose.ui.platform.LocalView.current
    val model = actions.model
    val status = model.status

    SectionTitle(stringResource(R.string.enc_status_section), top = false)
    Card {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Size.hitTarget)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s3),
        ) {
            Icon(
                painterResource(if (status.unlocked) R.drawable.ic_cv_unlock else R.drawable.ic_lock),
                contentDescription = null,
                tint = ink.accent,
                modifier = Modifier.size(22.dp),
            )
            Text(
                stringResource(if (status.unlocked) R.string.enc_value_unlocked else R.string.enc_value_locked),
                style = MaterialTheme.typography.bodyLarge,
                color = ink.onSurface,
                modifier = Modifier.weight(1f).padding(start = Spacing.s3).testTag("encryptionStatus"),
            )
            if (status.unlocked) {
                OutlinedButton(
                    onClick = {
                        actions.launch { lockNow() }
                        org.inkstead.app.a11y.Announcer.say(view, view.context.getString(R.string.a11y_encryption_locked))
                    },
                    modifier = Modifier.testTag("encryptionLockNow"),
                ) {
                    Text(stringResource(R.string.enc_lock_now))
                }
            } else {
                Button(
                    onClick = { model.startUnlock() },
                    colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                    modifier = Modifier.testTag("encryptionUnlockButton"),
                ) { Text(stringResource(R.string.enc_unlock)) }
            }
        }
    }

    BiometricSection(actions)

    SectionTitle(stringResource(R.string.enc_lock_after))
    Card {
        EncryptionStatus.AUTO_LOCK_CHOICES.forEachIndexed { i, minutes ->
            if (i > 0) HorizontalDivider(color = ink.outline)
            ChoiceRow(
                label = stringResource(autoLockLabel(minutes)),
                selected = status.autoLockMinutes == minutes,
                onClick = { actions.launch { setAutoLock(minutes) } },
                tag = "autoLock-$minutes",
            )
        }
    }
    Footer(stringResource(R.string.enc_lock_after_footer))

    // M9: locked notebooks show "Locked notebook" until they are opened (PAG-25).
    if (model.locksAvailable) {
        Spacer(Modifier.height(Spacing.s6))
        Card {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .toggleable(
                        value = status.showLockedTitles,
                        role = Role.Switch,
                        onValueChange = { on -> actions.launch { setShowLockedTitles(on) } },
                    )
                    .heightIn(min = Size.hitTarget)
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                    .testTag("showLockedTitles"),
            ) {
                Text(
                    stringResource(R.string.applock_show_titles),
                    style = MaterialTheme.typography.bodyLarge,
                    color = ink.onSurface,
                    modifier = Modifier.weight(1f),
                )
                Switch(
                    checked = status.showLockedTitles,
                    onCheckedChange = null,
                    colors = SwitchDefaults.colors(checkedTrackColor = ink.accent, checkedThumbColor = ink.onAccent),
                )
            }
        }
        Footer(stringResource(R.string.applock_show_titles_footer))
    }

    Spacer(Modifier.height(Spacing.s6))
    Card {
        ActionRow(stringResource(R.string.enc_change_password), "encryptionChangePassword") { model.startChangePassword() }
    }

    SectionTitle(stringResource(R.string.enc_recovery_code))
    Card {
        ValueRow(
            stringResource(R.string.enc_recovery_code),
            stringResource(if (status.hasRecoveryCode) R.string.enc_on else R.string.enc_value_off),
            "recoveryCodeState",
        )
        HorizontalDivider(color = ink.outline)
        ActionRow(stringResource(R.string.enc_new_code), "encryptionNewCode") { actions.launch { makeNewRecoveryCode() } }
        if (status.hasRecoveryCode) {
            HorizontalDivider(color = ink.outline)
            ActionRow(stringResource(R.string.enc_remove_code), "encryptionRemoveCode", color = ink.danger) { model.startRemoveRecoveryCode() }
        }
    }
    Footer(stringResource(R.string.enc_recovery_footer))

    SectionTitle(stringResource(R.string.enc_encrypted_section))
    Card {
        val notes = status.encryptedNotes.size
        ValueRow(pluralStringResource(R.plurals.note_count, notes, notes), null, "encryptedNoteCount")
        EncryptionText.folderNames(status).forEach { name ->
            HorizontalDivider(color = ink.outline)
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = Size.hitTarget)
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s3),
            ) {
                Icon(painterResource(R.drawable.ic_folder), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
                Text(isolate(name), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.padding(start = Spacing.s3))
            }
        }
    }
    Footer(stringResource(R.string.enc_encrypted_footer))
}

/** "Unlock with fingerprint or face", only on a device with a strong biometric set up. */
@Composable
private fun BiometricSection(actions: EncryptionActions) {
    val ink = LocalInkColors.current
    val model = actions.model
    val vault = rememberBiometricVault() ?: return
    LaunchedEffect(vault, model.status.unlocked) { model.refreshBiometrics(vault) }
    val toggle = BiometricText.toggle(model.biometric, model.status.unlocked, model.biometricBusy)
    if (!toggle.shown) return
    Spacer(Modifier.height(Spacing.s6))
    Card {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .toggleable(
                    value = toggle.checked,
                    enabled = toggle.enabled,
                    role = Role.Switch,
                    onValueChange = { on -> actions.launch { setBiometricUnlock(vault, on) } },
                )
                .heightIn(min = Size.hitTarget)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                .testTag("biometricToggle"),
        ) {
            Icon(painterResource(R.drawable.ic_fingerprint), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
            Text(
                stringResource(R.string.enc_biometric_toggle),
                style = MaterialTheme.typography.bodyLarge,
                color = if (toggle.enabled || toggle.checked) ink.onSurface else ink.onSurfaceMuted,
                modifier = Modifier.weight(1f).padding(start = Spacing.s3),
            )
            Switch(
                checked = toggle.checked,
                onCheckedChange = null,
                enabled = toggle.enabled,
                colors = SwitchDefaults.colors(checkedTrackColor = ink.accent, checkedThumbColor = ink.onAccent),
            )
        }
    }
    Footer(
        stringResource(
            when (toggle.footer) {
                BiometricText.Footer.UnlockFirst -> R.string.enc_biometric_unlock_first
                BiometricText.Footer.NewEnrollment -> R.string.enc_biometric_footer
            },
        ),
    )
}

@Composable
internal fun Card(content: @Composable () -> Unit) {
    Surface(color = LocalInkColors.current.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
internal fun SectionTitle(text: String, top: Boolean = true) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = if (top) Spacing.s6 else 0.dp, bottom = Spacing.s2),
    )
}

@Composable
internal fun Footer(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.bodySmall,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s2),
    )
}

@Composable
private fun ValueRow(label: String, value: String?, tag: String) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .semantics(mergeDescendants = true) {}
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag(tag),
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        if (value != null) Text(value, style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
    }
}

@Composable
private fun ActionRow(label: String, tag: String, color: Color = LocalInkColors.current.accent, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag(tag),
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = color)
    }
}

@Composable
internal fun ChoiceRow(label: String, selected: Boolean, onClick: () -> Unit, tag: String) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s1)
            .testTag(tag),
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        RadioButton(
            selected = selected,
            onClick = null,
            colors = RadioButtonDefaults.colors(selectedColor = ink.accent, unselectedColor = ink.outlineStrong),
        )
    }
}
