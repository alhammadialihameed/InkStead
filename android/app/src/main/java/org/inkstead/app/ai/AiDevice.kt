// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import android.content.Context
import android.content.RestrictionsManager
import org.inkstead.app.sync.KeystoreSecrets

/**
 * API keys on this device (AUD-15), under the core's `ai-key-…` names, in [KeystoreSecrets].
 * Keys are never synced and never written by the core.
 */
class AiKeyStore(context: Context) {
    private val secrets = KeystoreSecrets(context, PREFS, ALIAS)

    fun key(id: String): String? = secrets.get(id)

    fun hasKey(id: String): Boolean = !key(id).isNullOrEmpty()

    fun setKey(id: String, key: String?) = secrets.set(id, key)

    private companion object {
        const val PREFS = "ai_keys"
        const val ALIAS = "inkstead.ai.keys"
    }
}

/** The managed setting (AUD-20): a school or company turns off external engines. */
object AiManaged {
    fun externalDisabled(context: Context): Boolean = runCatching {
        val manager = context.getSystemService(Context.RESTRICTIONS_SERVICE) as? RestrictionsManager
        manager?.applicationRestrictions?.getBoolean(KEY, false) ?: false
    }.getOrDefault(false)

    const val KEY = "disableExternalAI"
}
