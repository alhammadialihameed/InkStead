// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.ContextWrapper
import android.os.Build
import android.os.PersistableBundle
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_WEAK
import androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity

/** Platform helpers for the sync screens. */
object DeviceAuth {
    private const val AUTHENTICATORS = BIOMETRIC_WEAK or DEVICE_CREDENTIAL

    /**
     * Asks for the fingerprint, face or screen lock before a step that cannot be undone, such
     * as revoking a device (SYN-08). A device without a screen lock has nothing to ask for, so
     * [onConfirmed] runs right away; the confirmation dialog before this is the safeguard then.
     */
    fun confirm(context: Context, title: String, onConfirmed: () -> Unit) {
        val activity = context.findActivity() as? FragmentActivity
        if (activity == null || BiometricManager.from(activity).canAuthenticate(AUTHENTICATORS) != BiometricManager.BIOMETRIC_SUCCESS) {
            onConfirmed()
            return
        }
        val prompt = BiometricPrompt(
            activity,
            ContextCompat.getMainExecutor(activity),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) = onConfirmed()
            },
        )
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setAllowedAuthenticators(AUTHENTICATORS)
            .build()
        prompt.authenticate(info)
    }

    /** Copies [text]; [sensitive] keeps it out of the clipboard preview (Android 13 and later). */
    fun copy(context: Context, label: String, text: String, sensitive: Boolean = false) {
        val clip = ClipData.newPlainText(label, text)
        if (sensitive && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            clip.description.extras = PersistableBundle().apply { putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true) }
        }
        val clipboard = context.getSystemService(ClipboardManager::class.java) ?: return
        clipboard.setPrimaryClip(clip)
        // Y1 (Ali 2026-11-27): a recovery code leaves the clipboard after a minute, if it is still ours and the app still
        // runs. Android lets an app read the clipboard only while it is in front; if it can't, the code stays.
        if (sensitive) {
            android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                val still = runCatching { clipboard.primaryClip?.getItemAt(0)?.text?.toString() == text }.getOrDefault(false)
                if (still) runCatching { clipboard.clearPrimaryClip() }
            }, CLEAR_AFTER_MS)
        }
    }

    /** How long a recovery code stays in the clipboard (Y1). */
    const val CLEAR_AFTER_MS = 60_000L

    private tailrec fun Context.findActivity(): android.app.Activity? = when (this) {
        is android.app.Activity -> this
        is ContextWrapper -> baseContext.findActivity()
        else -> null
    }
}
