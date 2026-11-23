// SPDX-License-Identifier: GPL-3.0-or-later

// The system model (Apple Foundation Models) as the core's
// `LanguageModelAdapter` (AUD-23). Compiled only when the core is linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

final class FoundationModelsAdapter: LanguageModelAdapter, @unchecked Sendable {
    func info() -> AiEngineInfo {
        AiEngineInfo(
            engine: "system", name: "Apple Intelligence", baseUrl: "", model: "foundation-models",
            external: false, contextTokens: SystemModel.contextTokens)
    }

    func chat(messages: [AiMessage], temperature: Float, maxTokens: UInt32) -> AiAdapterReply {
        let request = SystemModelPrompt(messages: messages.map { (role: $0.role, content: $0.content) })
        switch SystemModel.answer(request, temperature: temperature, maxTokens: maxTokens) {
        case .success(let text): return AiAdapterReply(text: text, error: nil)
        case .failure(let error): return AiAdapterReply(text: "", error: error.localizedDescription)
        }
    }

    func embed(texts: [String]) -> [[Float]] { [] }
}

extension CoreAIService {
    /// Hands the system model to the core when this device has one, so
    /// "System model" can make note views on the device.
    func attachSystemModel() {
        assistant.setSystemModel(adapter: SystemModel.isAvailable ? FoundationModelsAdapter() : nil)
    }
}
#endif
