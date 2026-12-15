// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import org.inkstead.app.lumen.extras.extrasOn
import org.inkstead.app.lumen.extras.RecoveryTitle
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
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
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.sync.DeviceAuth
import org.inkstead.app.ui.ConfirmDialog
import org.inkstead.app.ui.LockScreen
import java.util.WeakHashMap
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkPasswordField
import org.inkstead.inkdesign.InkSwitch

/** One model per repository for the whole process, shared by the screens and auto-lock. */
object EncryptionModels {
    private val models = WeakHashMap<InkRepository, EncryptionModel>()

    /** Null when this build has no encryption. */
    fun of(repository: InkRepository): EncryptionModel? {
        val support = EncryptionBridge.support ?: return null
        return synchronized(models) {
            models.getOrPut(repository) {
                EncryptionModel(
                    support = support,
                    encryptionRevision = { repository.encryptionRevision },
                    // Not before the library is open: the getter would open it on this thread.
                    service = { if (repository.ready) runCatching { support.service(repository.library) }.getOrNull() else null },
                    onTreeChanged = { repository.changed() },
                    // M9: locked notebooks (PAG-25), when this build has them.
                    locks = {
                        if (repository.ready) runCatching { AppLockBridge.support?.locks(repository.library) }.getOrNull() else null
                    },
                    locksInBuild = AppLockBridge.support != null,
                    itemAt = { path -> if (repository.ready) repository.library.item(path) else null },
                )
            }
        }
    }
}

/**
 * The model and a scope that outlives the item menus: encrypting renames a note to
 * `X.md.age`, so the list row that started it leaves the composition before it is done.
 */
@Stable
class EncryptionActions(val model: EncryptionModel, private val scope: CoroutineScope) {
    fun launch(block: suspend EncryptionModel.() -> Unit) {
        scope.launch { model.block() }
    }

    fun encrypt(item: LibraryItem) = launch { encrypt(item) }

    fun decrypt(item: LibraryItem) = model.decrypt(item)

    /** M9: "Lock notebook" and "Remove lock". */
    fun lock(item: LibraryItem) = launch { lockNotebook(item) }

    fun removeLock(item: LibraryItem) = launch { removeNotebookLock(item) }
}

/** The encryption actions of the app frame; null when this build has no encryption. */
val LocalEncryption = staticCompositionLocalOf<EncryptionActions?> { null }

/** Refreshes on the core's encryption changes and shows the model's toasts. */
@Composable
fun EncryptionEffects(repository: InkRepository, actions: EncryptionActions, snackbar: SnackbarHostState) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val model = actions.model
    LaunchedEffect(model, repository.encryptionRevision, repository.ready, repository.revision) { model.refresh() }
    LaunchedEffect(model.lockSaveFailed) {
        if (model.lockSaveFailed) {
            val result = snackbar.showSnackbar(
                message = uiResources.getString(R.string.enc_lock_save_failed),
                actionLabel = uiResources.getString(R.string.enc_unlock),
                duration = androidx.compose.material3.SnackbarDuration.Indefinite,
            )
            if (result == androidx.compose.material3.SnackbarResult.ActionPerformed) model.startUnlock()
        }
    }
    LaunchedEffect(model.message) {
        val text = when (model.takeMessage() ?: return@LaunchedEffect) {
            EncryptionMessage.Encrypted -> R.string.enc_toast_encrypted
            EncryptionMessage.EncryptionRemoved -> R.string.enc_toast_removed
            EncryptionMessage.Failed -> R.string.toast_action_failed
            EncryptionMessage.NotebookLocked -> R.string.applock_toast_locked
            EncryptionMessage.LockRemoved -> R.string.applock_toast_removed
            EncryptionMessage.LockUnknown -> R.string.applock_toast_unknown
            EncryptionMessage.LockNotCertain -> R.string.applock_toast_not_certain
        }
        snackbar.showSnackbar(uiResources.getString(text))
    }
}

/** The sheets and dialogs of [EncryptionModel.step], over whatever is on screen. */
@Composable
fun EncryptionDialogs(actions: EncryptionActions) {
    val model = actions.model
    when (val step = model.step) {
        null -> Unit
        is EncryptionStep.ConfirmEncryptFolder -> ConfirmDialog(
            title = stringResource(R.string.enc_folder_confirm_title),
            text = stringResource(R.string.enc_folder_confirm_text),
            confirmLabel = stringResource(R.string.enc_encrypt),
            onDismiss = model::dismiss,
            onConfirm = { actions.launch { confirm() } },
            destructive = false,
        )
        is EncryptionStep.ConfirmEncryptNotebook -> ConfirmDialog(
            title = stringResource(R.string.enc_notebook_confirm_title),
            text = stringResource(R.string.enc_notebook_confirm_text),
            confirmLabel = stringResource(R.string.enc_encrypt),
            onDismiss = model::dismiss,
            onConfirm = { actions.launch { confirm() } },
            destructive = false,
        )
        is EncryptionStep.ConfirmRemove -> ConfirmDialog(
            title = stringResource(R.string.enc_remove_title),
            text = stringResource(
                when (step.item.kind) {
                    ItemKind.Folder -> R.string.enc_remove_folder_text
                    ItemKind.Notebook -> R.string.enc_remove_notebook_text
                    else -> R.string.enc_remove_note_text
                },
            ),
            confirmLabel = stringResource(R.string.enc_remove_action),
            onDismiss = model::dismiss,
            onConfirm = { actions.launch { confirm() } },
        )
        EncryptionStep.ConfirmRemoveRecoveryCode -> ConfirmDialog(
            title = stringResource(R.string.enc_remove_code_title),
            text = stringResource(R.string.enc_remove_code_text),
            confirmLabel = stringResource(R.string.enc_remove_code),
            onDismiss = model::dismiss,
            onConfirm = { actions.launch { confirm() } },
        )
        is EncryptionStep.ConfirmLock -> ConfirmDialog(
            title = stringResource(R.string.applock_lock_confirm_title),
            text = stringResource(R.string.applock_lock_confirm_text),
            confirmLabel = stringResource(R.string.applock_lock),
            onDismiss = model::dismiss,
            onConfirm = { actions.launch { confirm() } },
            destructive = false,
        )
        is EncryptionStep.ConfirmRemoveLock -> ConfirmDialog(
            title = stringResource(R.string.applock_remove_confirm_title),
            text = stringResource(R.string.applock_remove_confirm_text),
            confirmLabel = stringResource(R.string.applock_remove_lock),
            onDismiss = model::dismiss,
            onConfirm = { actions.launch { confirm() } },
        )
        is EncryptionStep.SetUp -> SetUpSheet(actions, fromMenu = step.pending != null)
        is EncryptionStep.Unlock -> UnlockSheet(actions)
        is EncryptionStep.RecoveryCode -> RecoveryCodeSheet(step.code) { actions.launch { recoveryCodeDone() } }
        EncryptionStep.ChangePassword -> ChangePasswordSheet(actions)
    }
}

/** A sheet as a centered card, as on the tablets; scrolls when the keyboard leaves little room. */
@Composable
fun EncryptionSheet(onDismiss: () -> Unit, tag: String, lumen: Boolean = false, content: @Composable () -> Unit) {
    InkDialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = LocalInkColors.current.surfaceRaised,
            shape = if (lumen) MaterialTheme.shapes.extraLarge else MaterialTheme.shapes.large,
            modifier = Modifier
                .padding(Spacing.s6)
                .widthIn(max = 480.dp)
                .testTag(tag),
        ) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s6)) { content() }
        }
    }
}

@Composable
private fun SheetTitle(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.titleLarge,
        color = LocalInkColors.current.onSurface,
        modifier = Modifier.semantics { heading() },
    )
}

/** A secure field. */
@Composable
fun SecureField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    tag: String,
    enabled: Boolean = true,
    isError: Boolean = false,
    last: Boolean = false,
    password: Boolean = true,
) {
    if (password) {
        InkPasswordField(
            value,
            onValueChange,
            label,
            stringResource(R.string.password_show), stringResource(R.string.password_hide),
            enabled = enabled,
            isError = isError,
            imeAction = if (last) ImeAction.Done else ImeAction.Next,
            fieldModifier = Modifier.testTag(tag),
        )
    } else {
        org.inkstead.inkdesign.InkTextField(
            value,
            onValueChange,
            label,
            modifier = Modifier.fillMaxWidth().testTag(tag),
            enabled = enabled,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Ascii, imeAction = if (last) ImeAction.Done else ImeAction.Next, autoCorrectEnabled = false),
        )
    }
}

/** The strength bar under a new password, with its label. */
@Composable
fun StrengthBar(password: String, score: Int) {
    val ink = LocalInkColors.current
    val label = EncryptionText.strengthLabel(score)
    val color = when (label) {
        StrengthLabel.VeryWeak, StrengthLabel.Weak -> ink.danger
        StrengthLabel.Fair -> ink.warning
        StrengthLabel.Good, StrengthLabel.Strong -> ink.accent
    }
    val fraction = EncryptionText.strengthFraction(password, score)
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(top = Spacing.s2).testTag("strengthBar")) {
        Box(
            Modifier
                .weight(1f)
                .height(6.dp)
                .background(ink.surfaceSunken, RoundedCornerShape(3.dp)),
        ) {
            if (fraction > 0f) {
                Box(Modifier.fillMaxWidth(fraction).fillMaxHeight().background(color, RoundedCornerShape(3.dp)))
            }
        }
        if (password.isNotEmpty()) {
            Text(
                stringResource(strengthText(label)),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(start = Spacing.s3).testTag("strengthLabel"),
            )
        }
    }
}

private fun strengthText(label: StrengthLabel): Int = when (label) {
    StrengthLabel.VeryWeak -> R.string.enc_strength_very_weak
    StrengthLabel.Weak -> R.string.enc_strength_weak
    StrengthLabel.Fair -> R.string.enc_strength_fair
    StrengthLabel.Good -> R.string.enc_strength_good
    StrengthLabel.Strong -> R.string.enc_strength_strong
}

/**
 * A new password twice, with the strength bar under the first and the hints the rules call
 * for. Used by set-up, recovery and change password.
 */
@Composable
private fun NewPasswordFields(
    model: EncryptionModel,
    password: String,
    onPassword: (String) -> Unit,
    repeat: String,
    onRepeat: (String) -> Unit,
    passwordLabel: String,
    repeatLabel: String,
) {
    val ink = LocalInkColors.current
    val score = remember(password) { model.strength(password) }
    val state = EncryptionText.newPassword(password, repeat, score)
    SecureField(password, { onPassword(it); model.clearProblem() }, passwordLabel, "newPassword", enabled = !model.busy)
    StrengthBar(password, score)
    if (state.showWeakHint || (model.problem as? EncryptionProblem.Failure)?.failure == EncryptionFailure.WeakPassword) {
        Text(
            stringResource(R.string.enc_weak_hint),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(top = Spacing.s1).testTag("weakHint"),
        )
    }
    Spacer(Modifier.height(Spacing.s3))
    SecureField(repeat, { onRepeat(it); model.clearProblem() }, repeatLabel, "repeatPassword", enabled = !model.busy, isError = state.showMismatch, last = true)
    if (state.showMismatch) {
        Text(
            stringResource(R.string.enc_mismatch),
            style = MaterialTheme.typography.bodySmall,
            color = ink.danger,
            modifier = Modifier.padding(top = Spacing.s1).testTag("mismatch"),
        )
    }
}

/** The error of the open sheet, if it is not one the fields already show. */
@Composable
private fun ProblemText(model: EncryptionModel, wrong: Int = R.string.enc_wrong_password) {
    val text = when (val p = model.problem) {
        null -> null
        is EncryptionProblem.Failure -> when (p.failure) {
            EncryptionFailure.WrongPassword -> stringResource(wrong)
            EncryptionFailure.Locked -> stringResource(R.string.enc_lock_title)
            EncryptionFailure.WeakPassword -> null
        }
        is EncryptionProblem.Message -> p.text
        EncryptionProblem.Unknown -> stringResource(R.string.toast_action_failed)
    } ?: return
    Text(
        text,
        style = MaterialTheme.typography.bodySmall,
        color = LocalInkColors.current.danger,
        modifier = Modifier.padding(top = Spacing.s2).testTag("encryptionError"),
    )
}

@Composable
private fun SheetButtons(
    primary: String,
    busyLabel: String,
    enabled: Boolean,
    busy: Boolean,
    onPrimary: () -> Unit,
    onCancel: () -> Unit,
    tag: String,
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.End,
        modifier = Modifier.fillMaxWidth().padding(top = Spacing.s6),
    ) {
        if (busy) CircularProgressIndicator(Modifier.padding(end = Spacing.s3).size(20.dp), strokeWidth = 2.dp)
        InkButton(stringResource(R.string.cancel), onCancel, style = InkButtonStyle.Quiet, enabled = !busy)
        Spacer(Modifier.size(Spacing.s2))
        InkButton(if (busy) busyLabel else primary, onPrimary, enabled = enabled && !busy, modifier = Modifier.testTag(tag))
    }
}

/** "Choose a password" (flow from the item menu or Settings). */
@Composable
private fun SetUpSheet(actions: EncryptionActions, fromMenu: Boolean) {
    val model = actions.model
    val ink = LocalInkColors.current
    // Passwords live in memory only, never in saved state.
    var password by remember { mutableStateOf("") }
    var repeat by remember { mutableStateOf("") }
    var recovery by rememberSaveable { mutableStateOf(false) }
    val canSave = EncryptionText.newPassword(password, repeat, model.strength(password)).canSave

    EncryptionSheet(onDismiss = model::dismiss, tag = "encryptionSetUp") {
        SheetTitle(stringResource(R.string.enc_setup_title))
        Spacer(Modifier.height(Spacing.s2))
        Text(stringResource(R.string.enc_setup_intro), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        Spacer(Modifier.height(Spacing.s4))
        NewPasswordFields(
            model, password, { password = it }, repeat, { repeat = it },
            passwordLabel = stringResource(R.string.enc_password),
            repeatLabel = stringResource(R.string.enc_repeat_password),
        )
        Spacer(Modifier.height(Spacing.s4))
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clickable(enabled = !model.busy, role = Role.Switch) { recovery = !recovery }
                .heightIn(min = Size.hitTarget)
                .testTag("makeRecoveryCode"),
        ) {
            Text(stringResource(R.string.enc_make_recovery), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
            InkSwitch(
                checked = recovery,
                onCheckedChange = null,
            )
        }
        Text(stringResource(R.string.enc_make_recovery_footer), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        Spacer(Modifier.height(Spacing.s4))
        Text(
            stringResource(R.string.enc_warning),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.warning,
            modifier = Modifier.testTag("encryptionWarning"),
        )
        ProblemText(model)
        SheetButtons(
            primary = stringResource(if (fromMenu) R.string.enc_encrypt else R.string.enc_save),
            busyLabel = stringResource(if (fromMenu) R.string.enc_encrypting else R.string.enc_saving),
            enabled = canSave,
            busy = model.busy,
            onPrimary = { actions.launch { if (setUp(password, repeat, recovery)) { password = ""; repeat = "" } } },
            onCancel = model::dismiss,
            tag = "encryptionSave",
        )
    }
}

/** The recovery code, shown once, large and monospaced. */
@Composable
private fun RecoveryCodeSheet(code: String, onDone: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    var copied by remember { mutableStateOf(false) }
    // Only Done leaves: tapping outside must not lose a code that is never shown again.
    InkDialog(onDismissRequest = {}, properties = DialogProperties(usePlatformDefaultWidth = false, dismissOnClickOutside = false)) {
        Surface(
            color = ink.surfaceRaised,
            shape = MaterialTheme.shapes.large,
            modifier = Modifier.padding(Spacing.s6).widthIn(max = 480.dp).testTag("encryptionRecoveryCode"),
        ) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s6)) {
                SheetTitle(stringResource(R.string.enc_code_title))
                Spacer(Modifier.height(Spacing.s6))
                Surface(color = ink.surfaceSunken, shape = MaterialTheme.shapes.medium, modifier = Modifier.fillMaxWidth()) {
                    Text(
                        code,
                        style = MaterialTheme.typography.headlineSmall.copy(fontFamily = FontFamily.Monospace, textDirection = TextDirection.Ltr),
                        color = ink.onSurface,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.padding(Spacing.s4).testTag("recoveryCodeText"),
                    )
                }
                Spacer(Modifier.height(Spacing.s4))
                Text(stringResource(R.string.enc_code_text), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                org.inkstead.app.encryption.HideFromRecentsWhileShown()
                Row(
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().padding(top = Spacing.s6),
                ) {
                    InkButton(stringResource(if (copied) R.string.ai_copied else R.string.enc_copy), {
                            DeviceAuth.copy(context, uiResources.getString(R.string.enc_recovery_code), code, sensitive = true)
                            copied = true
                        }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("recoveryCodeCopy"))
                    Spacer(Modifier.size(Spacing.s2))
                    InkButton(stringResource(R.string.enc_done), onDone, modifier = Modifier.testTag("recoveryCodeDone"))
                }
                if (copied) {
                    // Y1: Android 13 and later say "Copied" themselves; below that the whole line.
                    Text(
                        stringResource(if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) R.string.recovery_clipboard_clears else R.string.recovery_copied_clears),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(top = Spacing.s2).testTag("recoveryClipboardNote"),
                    )
                }
            }
        }
    }
}

/**
 * The lock screen, with "Forgot your password?" when a recovery code exists. With unlock by
 * fingerprint or face on, it asks for one once when it opens and offers a button for another try.
 */
@Composable
private fun UnlockSheet(actions: EncryptionActions) {
    val model = actions.model
    val ink = LocalInkColors.current
    val vault = rememberBiometricVault()
    // Once per lock screen, also across a rotation.
    var askedBiometrics by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(vault) {
        model.refreshBiometrics(vault)
        if (vault != null && !askedBiometrics && BiometricText.offer(model.biometric)) {
            askedBiometrics = true
            // In the frame's scope: unlocking closes this sheet before the pending action is done.
            actions.launch { unlockWithBiometrics(vault) }
        }
    }
    var recovering by rememberSaveable { mutableStateOf(false) }
    var password by remember { mutableStateOf("") }
    var code by remember { mutableStateOf("") }
    var newPassword by remember { mutableStateOf("") }
    var repeat by remember { mutableStateOf("") }

    EncryptionSheet(onDismiss = model::dismiss, tag = "encryptionUnlock", lumen = extrasOn) {
        if (!recovering) {
            val wrong = (model.problem as? EncryptionProblem.Failure)?.failure == EncryptionFailure.WrongPassword
            // A wrong password is cleared, so the next try starts empty.
            LaunchedEffect(wrong) { if (wrong) password = "" }
            LockScreen(
                title = stringResource(R.string.enc_lock_title),
                message = stringResource(R.string.enc_lock_message),
                fieldLabel = stringResource(R.string.enc_password),
                password = password,
                onPasswordChange = {
                    password = it
                    model.clearProblem()
                },
                unlockLabel = stringResource(R.string.enc_unlock),
                busyLabel = stringResource(R.string.enc_unlocking),
                busy = model.busy,
                error = when {
                    wrong -> stringResource(R.string.enc_wrong_password)
                    model.problem is EncryptionProblem.Message -> (model.problem as EncryptionProblem.Message).text
                    model.problem == EncryptionProblem.Unknown -> stringResource(R.string.toast_action_failed)
                    else -> null
                },
                onUnlock = { actions.launch { if (unlock(password)) password = "" } },
            ) {
                if (vault != null && BiometricText.offer(model.biometric)) {
                    InkButton(stringResource(R.string.enc_biometric_use), { actions.launch { unlockWithBiometrics(vault) } }, style = InkButtonStyle.Secondary, enabled = !model.busy, icon = painterResource(R.drawable.ic_fingerprint), modifier = Modifier.padding(top = Spacing.s3).testTag("lockBiometric"))
                }
                if (model.biometricInvalidated) {
                    Text(
                        stringResource(R.string.enc_biometric_invalidated),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().padding(top = Spacing.s3).testTag("biometricInvalidated"),
                    )
                }
                Row(
                    horizontalArrangement = Arrangement.Center,
                    modifier = Modifier.fillMaxWidth().padding(top = Spacing.s3),
                ) {
                    if (model.status.hasRecoveryCode) {
                        InkButton(stringResource(R.string.enc_forgot), {
                                model.clearProblem()
                                recovering = true
                            }, style = InkButtonStyle.Quiet, enabled = !model.busy, modifier = Modifier.testTag("forgotPassword"))
                    }
                    InkButton(stringResource(R.string.cancel), model::dismiss, style = InkButtonStyle.Quiet, enabled = !model.busy, modifier = Modifier.testTag("lockCancel"))
                }
            }
        } else {
            if (extrasOn) RecoveryTitle() else SheetTitle(stringResource(R.string.enc_forgot))
            Spacer(Modifier.height(Spacing.s4))
            SecureField(
                code,
                { code = it; model.clearProblem() },
                stringResource(R.string.enc_recovery_code),
                "recoveryCodeField",
                enabled = !model.busy,
                password = false,
            )
            Spacer(Modifier.height(Spacing.s3))
            NewPasswordFields(
                model, newPassword, { newPassword = it }, repeat, { repeat = it },
                passwordLabel = stringResource(R.string.enc_new_password),
                repeatLabel = stringResource(R.string.enc_repeat_new_password),
            )
            ProblemText(model, wrong = R.string.enc_wrong_code)
            SheetButtons(
                primary = stringResource(R.string.enc_unlock_and_set),
                busyLabel = stringResource(R.string.enc_unlocking),
                enabled = EncryptionText.cleanCode(code).isNotEmpty() &&
                    EncryptionText.newPassword(newPassword, repeat, model.strength(newPassword)).canSave,
                busy = model.busy,
                onPrimary = { actions.launch { if (recover(code, newPassword, repeat)) { code = ""; newPassword = ""; repeat = "" } } },
                onCancel = model::dismiss,
                tag = "recoverUnlock",
            )
        }
    }
}

/** Settings › Change password. */
@Composable
private fun ChangePasswordSheet(actions: EncryptionActions) {
    val model = actions.model
    var current by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var repeat by remember { mutableStateOf("") }
    val canChange = current.isNotEmpty() && EncryptionText.newPassword(password, repeat, model.strength(password)).canSave

    EncryptionSheet(onDismiss = model::dismiss, tag = "encryptionChangePassword") {
        SheetTitle(stringResource(R.string.enc_change_password))
        Spacer(Modifier.height(Spacing.s4))
        SecureField(current, { current = it; model.clearProblem() }, stringResource(R.string.enc_current_password), "currentPassword", enabled = !model.busy)
        Spacer(Modifier.height(Spacing.s3))
        NewPasswordFields(
            model, password, { password = it }, repeat, { repeat = it },
            passwordLabel = stringResource(R.string.enc_new_password),
            repeatLabel = stringResource(R.string.enc_repeat_new_password),
        )
        ProblemText(model)
        SheetButtons(
            primary = stringResource(R.string.enc_change),
            busyLabel = stringResource(R.string.enc_changing),
            enabled = canChange,
            busy = model.busy,
            onPrimary = { actions.launch { changePassword(current, password, repeat) } },
            onCancel = model::dismiss,
            tag = "changePasswordConfirm",
        )
    }
}
