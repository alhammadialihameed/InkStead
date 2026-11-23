// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.prompt.Generation
import com.google.mlkit.genai.prompt.TextPart
import com.google.mlkit.genai.prompt.generateContentRequest
import kotlinx.coroutines.runBlocking
import org.inkstead.app.ai.SystemPrompt
import org.inkstead.core.AiAdapterReply
import org.inkstead.core.AiEngineInfo
import org.inkstead.core.AiMessage
import org.inkstead.core.LanguageModelAdapter

/**
 * The system model of Android for note views and the other AI features (AUD-23, Q-AUD-6): Gemini
 * Nano through ML Kit GenAI, on the device through AICore. Play build only; NativeAi loads it by
 * name. Nothing leaves the device.
 */
object GeminiNano : SystemModelProvider {
    private val model by lazy { Generation.getClient() }

    /** Blocking: Gemini Nano is on this device and ready, or `null`. Never starts a download. */
    override fun adapter(): LanguageModelAdapter? = runCatching {
        val status = runBlocking { model.checkStatus() }
        if (status == FeatureStatus.AVAILABLE) Adapter else null
    }.getOrNull()

    private object Adapter : LanguageModelAdapter {
        override fun info(): AiEngineInfo = AiEngineInfo(
            engine = "system",
            name = "Gemini Nano",
            baseUrl = "",
            model = "gemini-nano",
            external = false,
            contextTokens = SystemPrompt.CONTEXT_TOKENS.toUInt(),
        )

        override fun chat(messages: List<AiMessage>, temperature: Float, maxTokens: UInt): AiAdapterReply = try {
            val prompt = SystemPrompt.of(messages.map { it.role to it.content })
            val response = runBlocking {
                model.generateContent(
                    generateContentRequest(TextPart(prompt)) {
                        this.temperature = temperature
                        this.maxOutputTokens = maxTokens.toInt()
                    },
                )
            }
            AiAdapterReply(text = response.candidates.firstOrNull()?.text.orEmpty(), error = null)
        } catch (e: Exception) {
            AiAdapterReply(text = "", error = e.message ?: "Gemini Nano failed")
        }

        override fun embed(texts: List<String>): List<List<Float>> = emptyList()
    }
}
