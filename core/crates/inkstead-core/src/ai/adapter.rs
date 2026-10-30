// SPDX-License-Identifier: GPL-3.0-or-later

//! HTTP adapters (AUD-15). An adapter describes the request and the
//! response of a provider's API, so any provider can be connected without
//! a new app release:
//!
//! ```json
//! {
//!   "format": "inkstead-ai-adapter/1",
//!   "name": "anthropic",
//!   "label": "Anthropic Messages API",
//!   "chat": {
//!     "path": "/messages",
//!     "headers": { "x-api-key": "{key}", "anthropic-version": "2023-06-01" },
//!     "systemField": "system",
//!     "maxTokensField": "max_tokens",
//!     "streamText": "/delta/text",
//!     "text": "/content/0/text",
//!     "usageIn": ["/message/usage/input_tokens", "/usage/input_tokens"],
//!     "usageOut": ["/usage/output_tokens"]
//!   },
//!   "errorMessage": ["/error/message", "/error"]
//! }
//! ```
//!
//! Paths are added to the connection's base URL; `{key}` in a header is
//! replaced by the key (a header whose value needs a key is left out when
//! there is none). `streamText`, `text`, `usageIn`, `usageOut` and
//! `errorMessage` are JSON pointers into the server-sent events and the
//! response. The OpenAI-compatible protocol and the Anthropic Messages API
//! are built in; custom adapters live in the synced setting `ai.adapters`
//! and are mirrored, without secrets, to `.inkstead/ai/adapters/<name>.json`.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use super::{AiError, Assistant};
use crate::library::INKSTEAD_DIR;
use crate::templates::setting_json;

pub const ADAPTER_FORMAT: &str = "inkstead-ai-adapter/1";
pub const ADAPTERS_KEY: &str = "ai.adapters";
/// The built-in adapter used when a connection names none.
pub const OPENAI: &str = "openai-compatible";
pub const ANTHROPIC: &str = "anthropic";

fn messages() -> String {
    "messages".into()
}

fn model() -> String {
    "model".into()
}

fn errors() -> Vec<String> {
    vec!["/error/message".into(), "/error".into(), "/message".into()]
}

fn done() -> Option<String> {
    Some("[DONE]".into())
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ChatSpec {
    pub path: String,
    #[serde(default)]
    pub headers: BTreeMap<String, String>,
    /// A top-level field for the system prompt; without one the system
    /// prompt is the first message with the role `system`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub system_field: Option<String>,
    #[serde(default = "messages")]
    pub messages_field: String,
    #[serde(default = "model")]
    pub model_field: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub temperature_field: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub max_tokens_field: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub stream_field: Option<String>,
    /// Fields added to every request as they are.
    #[serde(default, skip_serializing_if = "Map::is_empty")]
    pub extra: Map<String, Value>,
    /// The text in one server-sent event.
    pub stream_text: String,
    /// The data that ends the stream, when the API sends one.
    #[serde(default = "done", skip_serializing_if = "Option::is_none")]
    pub stream_done: Option<String>,
    /// The text of a response that is not streamed.
    pub text: String,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub usage_in: Vec<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub usage_out: Vec<String>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct EmbedSpec {
    pub path: String,
    #[serde(default)]
    pub headers: BTreeMap<String, String>,
    #[serde(default = "input")]
    pub input_field: String,
    #[serde(default = "model")]
    pub model_field: String,
    /// The list of results.
    pub vectors: String,
    /// The vector inside one result.
    pub vector: String,
}

fn input() -> String {
    "input".into()
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AdapterSpec {
    pub format: String,
    pub name: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub label: String,
    pub chat: ChatSpec,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub embeddings: Option<EmbedSpec>,
    /// Where the readable error is in an error response, tried in order.
    #[serde(default = "errors")]
    pub error_message: Vec<String>,
}

fn headers(pairs: &[(&str, &str)]) -> BTreeMap<String, String> {
    pairs
        .iter()
        .map(|(k, v)| ((*k).to_owned(), (*v).to_owned()))
        .collect()
}

/// `POST {baseUrl}/chat/completions` with server-sent events, and
/// `POST {baseUrl}/embeddings`. Works with OpenAI, Mistral, Groq,
/// OpenRouter, Ollama, LM Studio and the llama.cpp server.
pub fn openai_compatible() -> AdapterSpec {
    AdapterSpec {
        format: ADAPTER_FORMAT.into(),
        name: OPENAI.into(),
        label: "OpenAI-compatible".into(),
        chat: ChatSpec {
            path: "/chat/completions".into(),
            headers: headers(&[("Authorization", "Bearer {key}")]),
            system_field: None,
            messages_field: messages(),
            model_field: model(),
            temperature_field: Some("temperature".into()),
            max_tokens_field: Some("max_tokens".into()),
            stream_field: Some("stream".into()),
            extra: Map::new(),
            stream_text: "/choices/0/delta/content".into(),
            stream_done: done(),
            text: "/choices/0/message/content".into(),
            usage_in: vec!["/usage/prompt_tokens".into()],
            usage_out: vec!["/usage/completion_tokens".into()],
        },
        embeddings: Some(EmbedSpec {
            path: "/embeddings".into(),
            headers: headers(&[("Authorization", "Bearer {key}")]),
            input_field: input(),
            model_field: model(),
            vectors: "/data".into(),
            vector: "/embedding".into(),
        }),
        error_message: errors(),
    }
}

/// The Anthropic Messages API, `POST {baseUrl}/messages`.
pub fn anthropic() -> AdapterSpec {
    AdapterSpec {
        format: ADAPTER_FORMAT.into(),
        name: ANTHROPIC.into(),
        label: "Anthropic Messages API".into(),
        chat: ChatSpec {
            path: "/messages".into(),
            headers: headers(&[("x-api-key", "{key}"), ("anthropic-version", "2023-06-01")]),
            system_field: Some("system".into()),
            messages_field: messages(),
            model_field: model(),
            temperature_field: Some("temperature".into()),
            max_tokens_field: Some("max_tokens".into()),
            stream_field: Some("stream".into()),
            extra: Map::new(),
            stream_text: "/delta/text".into(),
            stream_done: None,
            text: "/content/0/text".into(),
            usage_in: vec![
                "/message/usage/input_tokens".into(),
                "/usage/input_tokens".into(),
            ],
            usage_out: vec!["/usage/output_tokens".into()],
        },
        embeddings: None,
        error_message: errors(),
    }
}

/// Names a custom adapter may have: letters, digits, `-` and `_`.
fn valid_name(name: &str) -> bool {
    !name.is_empty()
        && name.len() <= 64
        && name
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
        && name != OPENAI
        && name != ANTHROPIC
}

fn valid_pointer(p: &str) -> bool {
    p.is_empty() || p.starts_with('/')
}

/// Reads and checks a custom adapter.
pub fn parse_adapter(json: &str) -> Result<AdapterSpec, AiError> {
    let spec: AdapterSpec =
        serde_json::from_str(json.trim()).map_err(|e| AiError::Invalid(format!("adapter: {e}")))?;
    if spec.format != ADAPTER_FORMAT {
        return Err(AiError::Invalid(format!(
            "adapter: format must be {ADAPTER_FORMAT}"
        )));
    }
    if !valid_name(&spec.name) {
        return Err(AiError::Invalid(
            "adapter: the name may only have letters, digits, - and _".into(),
        ));
    }
    if !spec.chat.path.starts_with('/') {
        return Err(AiError::Invalid(
            "adapter: chat.path must start with /".into(),
        ));
    }
    let c = &spec.chat;
    let pointers = [c.stream_text.as_str(), c.text.as_str()]
        .into_iter()
        .chain(c.usage_in.iter().map(String::as_str))
        .chain(c.usage_out.iter().map(String::as_str))
        .chain(spec.error_message.iter().map(String::as_str));
    for p in pointers {
        if !valid_pointer(p) {
            return Err(AiError::Invalid(format!(
                "adapter: {p:?} is not a JSON pointer"
            )));
        }
    }
    // Secrets never go into a synced file: only `{key}` may stand for one.
    let all_headers = c
        .headers
        .values()
        .chain(spec.embeddings.iter().flat_map(|e| e.headers.values()));
    for v in all_headers {
        if looks_secret(v) {
            return Err(AiError::Invalid(
                "adapter: a header looks like it holds a key; use {key}".into(),
            ));
        }
    }
    Ok(spec)
}

/// A long token without `{key}`, such as `Bearer sk-…`.
fn looks_secret(value: &str) -> bool {
    if value.contains("{key}") {
        return false;
    }
    let token = value.trim().strip_prefix("Bearer ").unwrap_or(value.trim());
    token.len() >= 20
        && token
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.'))
}

impl Assistant {
    /// The adapters to choose from: the built-in ones, then the custom
    /// ones from the synced settings and from `.inkstead/ai/adapters/`.
    pub fn adapters(&self) -> Vec<AdapterSpec> {
        let mut out = vec![openai_compatible(), anthropic()];
        let mut custom: Vec<AdapterSpec> = match setting_json(&self.lib, ADAPTERS_KEY) {
            Some(Value::Array(items)) => items
                .iter()
                .filter_map(|v| parse_adapter(&v.to_string()).ok())
                .collect(),
            _ => Vec::new(),
        };
        // Files put there by hand count too.
        let dir = self.adapters_dir();
        if let Ok(entries) = std::fs::read_dir(&dir) {
            let mut files: Vec<_> = entries.filter_map(|e| e.ok()).map(|e| e.path()).collect();
            files.sort();
            for path in files {
                if path.extension().is_some_and(|e| e == "json")
                    && let Ok(text) = std::fs::read_to_string(&path)
                    && let Ok(spec) = parse_adapter(&text)
                    && !custom.iter().any(|c| c.name == spec.name)
                {
                    custom.push(spec);
                }
            }
        }
        out.extend(custom);
        out
    }

    /// The adapter called `name` (`""` is the OpenAI-compatible one).
    pub fn adapter(&self, name: &str) -> Result<AdapterSpec, AiError> {
        let name = if name.is_empty() { OPENAI } else { name };
        self.adapters()
            .into_iter()
            .find(|a| a.name == name)
            .ok_or_else(|| AiError::NotAvailable(format!("there is no adapter called {name:?}")))
    }

    /// Adds or replaces a custom adapter (a JSON file in the format above).
    pub fn set_custom_adapter(&self, json: &str) -> Result<AdapterSpec, AiError> {
        let spec = parse_adapter(json)?;
        let mut list = self.custom_adapters();
        list.retain(|a| a.name != spec.name);
        list.push(spec.clone());
        self.store_adapters(&list)?;
        Ok(spec)
    }

    pub fn remove_custom_adapter(&self, name: &str) -> Result<(), AiError> {
        let mut list = self.custom_adapters();
        list.retain(|a| a.name != name);
        self.store_adapters(&list)?;
        if valid_name(name) {
            let _ = std::fs::remove_file(self.adapters_dir().join(format!("{name}.json")));
        }
        Ok(())
    }

    fn custom_adapters(&self) -> Vec<AdapterSpec> {
        match setting_json(&self.lib, ADAPTERS_KEY) {
            Some(Value::Array(items)) => items
                .iter()
                .filter_map(|v| parse_adapter(&v.to_string()).ok())
                .collect(),
            _ => Vec::new(),
        }
    }

    fn adapters_dir(&self) -> std::path::PathBuf {
        self.lib
            .root()
            .join(INKSTEAD_DIR)
            .join("ai")
            .join("adapters")
    }

    fn store_adapters(&self, list: &[AdapterSpec]) -> Result<(), AiError> {
        let value = serde_json::to_value(list).map_err(|e| AiError::Invalid(e.to_string()))?;
        self.lib.set_setting(ADAPTERS_KEY, &value.to_string())?;
        let dir = self.adapters_dir();
        let _ = std::fs::create_dir_all(&dir);
        for spec in list {
            if let Ok(v) = serde_json::to_value(spec) {
                let text = crate::util::to_pretty_json(&v);
                let _ = crate::util::write_if_changed(
                    &dir.join(format!("{}.json", spec.name)),
                    text.as_bytes(),
                );
            }
        }
        Ok(())
    }
}
