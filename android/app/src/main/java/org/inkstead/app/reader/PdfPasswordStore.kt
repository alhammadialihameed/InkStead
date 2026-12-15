// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import java.io.File
import java.security.MessageDigest
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.sync.DeviceSecretStore
import org.inkstead.app.sync.DeviceSecrets
import org.inkstead.app.sync.KeystoreSeal
import org.inkstead.app.sync.SealedFiles
import org.inkstead.app.sync.SecretRead
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkPasswordField

/**
 * Device-local Keystore-backed storage for remembered PDF passwords (ADR 0002, Flow 4:
 * "Password-protected PDF: Remember on this device"). Strictly backed by [DeviceSecretStore]
 * (Android Keystore + `noBackupFilesDir`) — never SharedPreferences, never logs, never plaintext.
 */
class PdfPasswordVault(private val store: DeviceSecretStore) {
    /** Reads the remembered password for [path], or null if none is stored or unreadable. */
    fun get(path: String): String? = when (val read = store.get(keyFor(path))) {
        is SecretRead.Found -> String(read.value, Charsets.UTF_8).takeIf { it.isNotEmpty() }
        SecretRead.NotFound, SecretRead.Unavailable -> null
    }

    /** Stores [password] sealed in the device Keystore for [path]. Blank passwords remove any saved entry. */
    fun set(path: String, password: String): Boolean {
        if (password.isEmpty()) {
            remove(path)
            return true
        }
        return store.set(keyFor(path), password.toByteArray(Charsets.UTF_8))
    }

    /** Clears any remembered password for [path] (e.g., on wrong password or user revoke). */
    fun remove(path: String) {
        store.remove(keyFor(path))
    }

    fun hasSaved(path: String): Boolean = get(path) != null

    companion object {
        private const val PREFIX = "pdf-password/"

        /** Stable, collision-resistant key name bound to the PDF's library path. */
        fun keyFor(path: String): String {
            val digest = MessageDigest.getInstance("SHA-256").digest(path.toByteArray(Charsets.UTF_8))
            val hex = digest.joinToString("") { "%02x".format(it) }
            return PREFIX + hex
        }

        /** Production Keystore-backed vault stored strictly in app-private `noBackupFilesDir`. */
        fun forApp(context: Context): PdfPasswordVault {
            val dir = File(context.applicationContext.noBackupFilesDir, DeviceSecrets.DIR)
            return PdfPasswordVault(SealedFiles(dir, KeystoreSeal(DeviceSecrets.ALIAS)))
        }
    }
}

/** Passwords live only in this prompt and the current native open call. */
@Composable
internal fun PdfPasswordPrompt(
    path: String,
    wrongPassword: Boolean,
    onUnlock: (password: String) -> Unit,
    onCancel: () -> Unit,
) {
    val ink = LocalInkColors.current
    var password by remember { mutableStateOf("") }

    val focus = remember { FocusRequester() }
    LaunchedEffect(wrongPassword) { if (wrongPassword) focus.requestFocus() }
    fun submit() {
        val entered = password
        if (entered.isEmpty()) return
        password = ""
        onUnlock(entered)
    }

    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .widthIn(max = 420.dp)
            .fillMaxWidth()
            .imePadding()
            .verticalScroll(rememberScrollState())
            .padding(vertical = 24.dp)
            .testTag("pdfPasswordPrompt"),
    ) {
        Icon(
            painterResource(R.drawable.ic_lock),
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onPrimaryContainer,
            modifier = Modifier.size(72.dp)
                .background(MaterialTheme.colorScheme.primaryContainer, RoundedCornerShape(24.dp))
                .padding(20.dp),
        )
        Text(
            stringResource(R.string.pdf_password_title, LibraryPaths.fileName(path)),
            textAlign = TextAlign.Center,
            style = MaterialTheme.typography.titleLarge,
            color = ink.onSurface,
            modifier = Modifier.semantics { heading() },
        )
        Text(
            stringResource(R.string.pdf_password_body),
            textAlign = TextAlign.Center,
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
        )
        InkPasswordField(
            value = password,
            onValueChange = { password = it },
            label = stringResource(R.string.pdf_password_label),
            showLabel = stringResource(R.string.pdf_password_show),
            hideLabel = stringResource(R.string.pdf_password_hide),
            error = if (wrongPassword) stringResource(R.string.pdf_password_wrong) else null,
            keyboardActions = KeyboardActions(onDone = { submit() }),
            fieldModifier = Modifier.focusRequester(focus).testTag("pdfPasswordField"),
            modifier = Modifier.widthIn(max = 260.dp).semantics {
                if (wrongPassword) liveRegion = LiveRegionMode.Polite
            },
        )
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.CenterHorizontally),
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth(),
        ) {
            InkButton(
                stringResource(R.string.open),
                onClick = ::submit,
                enabled = password.isNotEmpty(),
                modifier = Modifier.testTag("pdfPasswordOpen"),
            )
            InkButton(
                stringResource(R.string.cancel),
                onClick = onCancel,
                style = InkButtonStyle.Quiet,
                modifier = Modifier.testTag("pdfPasswordCancel"),
            )
        }
    }
}
