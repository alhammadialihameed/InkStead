// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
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
import java.io.RandomAccessFile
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
import org.inkstead.inkdesign.InkCheckboxRow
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

/** Detects whether a PDF open failure or file header indicates password protection. */
object PdfPasswordDetector {
    fun isPasswordError(message: String?): Boolean {
        val text = message.orEmpty().lowercase()
        return "password" in text || "encrypted" in text || "security handler" in text
    }

    /**
     * Checks the tail (and head) of a PDF file for an `/Encrypt` dictionary entry without loading
     * large PDFs into memory.
     */
    fun hasEncryptDictionary(file: File?): Boolean {
        if (file == null || !file.isFile || file.length() < 8L) return false
        return runCatching {
            RandomAccessFile(file, "r").use { raf ->
                val len = raf.length()
                val tailSize = minOf(len, 65_536L).toInt()
                raf.seek(len - tailSize)
                val tail = ByteArray(tailSize)
                raf.readFully(tail)
                val tailStr = String(tail, Charsets.ISO_8859_1)
                if ("/Encrypt" in tailStr) return@use true
                val headSize = minOf(len, 16_384L).toInt()
                raf.seek(0L)
                val head = ByteArray(headSize)
                raf.readFully(head)
                "/Encrypt" in String(head, Charsets.ISO_8859_1)
            }
        }.getOrDefault(false)
    }
}

/**
 * Full-screen password prompt for a password-protected PDF (Flow 4: "Remember on this device").
 * Uses exclusively Ink* design system controls.
 */
@Composable
internal fun PdfPasswordPrompt(
    path: String,
    wrongPassword: Boolean,
    onUnlock: (password: String, rememberOnDevice: Boolean) -> Unit,
    onCancel: () -> Unit,
) {
    val ink = LocalInkColors.current
    var password by remember { mutableStateOf("") }
    var rememberOnDevice by remember { mutableStateOf(false) }

    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s4),
        modifier = Modifier
            .widthIn(max = 420.dp)
            .fillMaxWidth()
            .padding(Spacing.s6)
            .testTag("pdfPasswordPrompt"),
    ) {
        Text(
            stringResource(R.string.pdf_password_title, LibraryPaths.fileName(path)),
            style = MaterialTheme.typography.titleLarge,
            color = ink.onSurface,
            modifier = Modifier.semantics { heading() },
        )
        Text(
            stringResource(R.string.pdf_password_body),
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
            modifier = Modifier.fillMaxWidth().testTag("pdfPasswordField"),
        )
        InkCheckboxRow(
            label = stringResource(R.string.pdf_password_remember),
            checked = rememberOnDevice,
            onCheckedChange = { rememberOnDevice = it },
            modifier = Modifier.fillMaxWidth().testTag("pdfPasswordRemember"),
        )
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.End),
            modifier = Modifier.fillMaxWidth(),
        ) {
            InkButton(
                stringResource(R.string.cancel),
                onClick = onCancel,
                style = InkButtonStyle.Quiet,
                modifier = Modifier.testTag("pdfPasswordCancel"),
            )
            InkButton(
                stringResource(R.string.open),
                onClick = {
                    val entered = password
                    password = ""
                    onUnlock(entered, rememberOnDevice)
                },
                enabled = password.isNotEmpty(),
                modifier = Modifier.testTag("pdfPasswordOpen"),
            )
        }
    }
}
