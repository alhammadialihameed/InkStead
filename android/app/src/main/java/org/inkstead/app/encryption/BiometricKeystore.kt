// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import androidx.biometric.BiometricPrompt
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import java.security.KeyStore
import java.security.UnrecoverableKeyException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine
import org.inkstead.app.R

/**
 * One AES-GCM key per library in the Android Keystore. Every use needs a strong biometric
 * (through BiometricPrompt.CryptoObject), and adding a fingerprint or face invalidates it.
 */
object AndroidKeyCiphers : KeyCiphers {
    private const val KEYSTORE = "AndroidKeyStore"
    private const val TRANSFORMATION = "AES/GCM/NoPadding"
    private const val TAG_BITS = 128

    private fun alias(libraryId: String) = "inkstead.encryption.biometric.$libraryId"

    private fun keyStore(): KeyStore = KeyStore.getInstance(KEYSTORE).apply { load(null) }

    private fun key(libraryId: String): SecretKey? =
        try {
            keyStore().getKey(alias(libraryId), null) as? SecretKey
        } catch (e: UnrecoverableKeyException) {
            throw KeyInvalidatedException(e)
        }

    override fun forEncryption(libraryId: String): Cipher {
        val key = key(libraryId) ?: generate(libraryId)
        return Cipher.getInstance(TRANSFORMATION).also { cipher ->
            invalidatedAs { cipher.init(Cipher.ENCRYPT_MODE, key) }
        }
    }

    override fun forDecryption(libraryId: String, iv: ByteArray): Cipher {
        val key = key(libraryId) ?: throw KeyInvalidatedException()
        return Cipher.getInstance(TRANSFORMATION).also { cipher ->
            invalidatedAs { cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, iv)) }
        }
    }

    override fun exists(libraryId: String): Boolean = keyStore().containsAlias(alias(libraryId))

    override fun delete(libraryId: String) {
        val store = keyStore()
        if (store.containsAlias(alias(libraryId))) store.deleteEntry(alias(libraryId))
    }

    private fun generate(libraryId: String): SecretKey {
        val spec = KeyGenParameterSpec.Builder(alias(libraryId), KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)
            .apply {
                // Android 10 asks for a biometric on every use by default; 11 and later say so.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
                }
            }
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE).run {
            init(spec)
            generateKey()
        }
    }

    private inline fun invalidatedAs(block: () -> Unit) {
        try {
            block()
        } catch (e: KeyPermanentlyInvalidatedException) {
            throw KeyInvalidatedException(e)
        }
    }
}

/** The sealed keys in app-private preferences, by library id. Never synced or written by the core. */
class PrefsSealedKeys(private val prefs: SharedPreferences) : SealedKeyStore {
    override fun get(libraryId: String): SealedKey? {
        val ciphertext = prefs.getString("$libraryId.key", null) ?: return null
        val iv = prefs.getString("$libraryId.iv", null) ?: return null
        return runCatching { SealedKey(Base64.decode(ciphertext, Base64.NO_WRAP), Base64.decode(iv, Base64.NO_WRAP)) }.getOrNull()
    }

    override fun put(libraryId: String, key: SealedKey) {
        prefs.edit()
            .putString("$libraryId.key", Base64.encodeToString(key.ciphertext, Base64.NO_WRAP))
            .putString("$libraryId.iv", Base64.encodeToString(key.iv, Base64.NO_WRAP))
            .apply()
    }

    override fun remove(libraryId: String) {
        prefs.edit().remove("$libraryId.key").remove("$libraryId.iv").apply()
    }
}

/** BiometricPrompt with the cipher as its CryptoObject; strong biometrics only, no screen lock. */
class CryptoPrompter(
    private val activity: FragmentActivity,
    private val title: String,
    private val cancel: String,
) : BiometricPrompter {
    override suspend fun authenticate(cipher: Cipher): BiometricResult<Cipher> = suspendCancellableCoroutine { cont ->
        fun finish(result: BiometricResult<Cipher>) {
            if (cont.isActive) cont.resume(result)
        }
        val prompt = BiometricPrompt(
            activity,
            ContextCompat.getMainExecutor(activity),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    finish(result.cryptoObject?.cipher?.let { BiometricResult.Done(it) } ?: BiometricResult.Failed(null))
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    finish(
                        when (errorCode) {
                            BiometricPrompt.ERROR_USER_CANCELED,
                            BiometricPrompt.ERROR_NEGATIVE_BUTTON,
                            BiometricPrompt.ERROR_CANCELED,
                            -> BiometricResult.Cancelled
                            // Every fingerprint and face was removed: the key went with them.
                            BiometricPrompt.ERROR_NO_BIOMETRICS -> BiometricResult.Invalidated
                            else -> BiometricResult.Failed(errString.toString())
                        },
                    )
                }
            },
        )
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setNegativeButtonText(cancel)
            .setAllowedAuthenticators(BIOMETRIC_STRONG)
            .setConfirmationRequired(false)
            .build()
        cont.invokeOnCancellation { prompt.cancelAuthentication() }
        prompt.authenticate(info, BiometricPrompt.CryptoObject(cipher))
    }
}

/** The Keystore vault for the screens. */
object BiometricKeys {
    private const val PREFS = "inkstead-encryption-biometric"

    fun hasBiometrics(context: Context): Boolean =
        BiometricManager.from(context).canAuthenticate(BIOMETRIC_STRONG) == BiometricManager.BIOMETRIC_SUCCESS

    fun vault(activity: FragmentActivity, title: String, cancel: String): BiometricVault = SealedKeyVault(
        store = PrefsSealedKeys(activity.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)),
        ciphers = AndroidKeyCiphers,
        prompter = CryptoPrompter(activity, title, cancel),
        hasBiometrics = { hasBiometrics(activity) },
    )
}

/** The vault of the current activity; null outside a FragmentActivity (previews, tests). */
@Composable
fun rememberBiometricVault(): BiometricVault? {
    val context = LocalContext.current
    val title = stringResource(R.string.enc_biometric_prompt_title)
    val cancel = stringResource(R.string.cancel)
    return remember(context, title, cancel) {
        (context.findActivity() as? FragmentActivity)?.let { BiometricKeys.vault(it, title, cancel) }
    }
}

private tailrec fun Context.findActivity(): android.app.Activity? = when (this) {
    is android.app.Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}
