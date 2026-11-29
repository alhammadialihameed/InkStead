// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.selection

import com.google.mlkit.common.model.DownloadConditions
import com.google.mlkit.nl.languageid.LanguageIdentification
import com.google.mlkit.nl.translate.TranslateLanguage
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.nl.translate.TranslatorOptions

/**
 * UI-28 in the Play build: translates a selection on the device with ML Kit. The language of the
 * text is found on the device too. The language models download once, after the person agreed
 * ([allowDownload]); without them the call fails with [DeviceTranslator.NeedsDownload].
 */
object MlKitTranslator : DeviceTranslator {
    /** Translates [text] into [targetTag] (BCP 47); [done] gets the translation or the failure. */
    override fun translate(text: String, targetTag: String, allowDownload: Boolean, done: (Result<DeviceTranslator.Translated>) -> Unit) {
        val target = TranslateLanguage.fromLanguageTag(targetTag)
            ?: return done(Result.failure(DeviceTranslator.Unsupported(targetTag)))
        LanguageIdentification.getClient().identifyLanguage(text)
            .addOnSuccessListener { code ->
                val source = TranslateLanguage.fromLanguageTag(code)
                if (code == "und" || source == null) {
                    done(Result.failure(DeviceTranslator.Unsupported(code)))
                    return@addOnSuccessListener
                }
                if (source == target) {
                    done(Result.success(DeviceTranslator.Translated(text, code)))
                    return@addOnSuccessListener
                }
                val translator = Translation.getClient(
                    TranslatorOptions.Builder().setSourceLanguage(source).setTargetLanguage(target).build(),
                )
                val run = {
                    translator.translate(text)
                        .addOnSuccessListener { done(Result.success(DeviceTranslator.Translated(it, code))) }
                        .addOnFailureListener { done(Result.failure(it)) }
                        .addOnCompleteListener { translator.close() }
                }
                if (allowDownload) {
                    translator.downloadModelIfNeeded(DownloadConditions.Builder().build())
                        .addOnSuccessListener { run() }
                        .addOnFailureListener {
                            translator.close()
                            done(Result.failure(it))
                        }
                } else {
                    // Only when both models are here already.
                    com.google.mlkit.common.model.RemoteModelManager.getInstance()
                        .getDownloadedModels(com.google.mlkit.nl.translate.TranslateRemoteModel::class.java)
                        .addOnSuccessListener { models ->
                            val have = models.map { it.language }.toSet()
                            if (source in have && target in have) {
                                run()
                            } else {
                                translator.close()
                                done(Result.failure(DeviceTranslator.NeedsDownload(source, target)))
                            }
                        }
                        .addOnFailureListener {
                            translator.close()
                            done(Result.failure(it))
                        }
                }
            }
            .addOnFailureListener { done(Result.failure(it)) }
    }
}
