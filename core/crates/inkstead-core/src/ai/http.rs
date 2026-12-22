// SPDX-License-Identifier: GPL-3.0-or-later

//! Engines behind an HTTP API: the user's own API key or own server
//! (AUD-15). One client reads an [`AdapterSpec`], streams the answer over
//! server-sent events and reads the token counts the server reports.
//!
//! The key is held only for the request it was passed in for. It is never
//! written anywhere, and errors never contain it.

use std::time::Duration;

use serde_json::{Map, Value, json};

use super::adapter::AdapterSpec;
use super::config::{EngineConfig, EngineKind};
use super::model::{
    AiError, Cancel, ChatReply, ChatRequest, Finish, LanguageModel, ModelInfo, Role,
};

/// How long the server may stay silent in the middle of an answer.
const IDLE: Duration = Duration::from_secs(120);
/// The context assumed for an external engine.
pub const EXTERNAL_CONTEXT: u32 = 16_384;

/// Checks a base URL and returns it without a trailing `/`. Plain
/// `http://` is accepted only for this device and the local network (own
/// servers).
pub fn normalize_base_url(url: &str) -> Result<String, AiError> {
    crate::sync::http::normalize_server_url(url).map_err(|e| match e {
        crate::Error::InvalidArgument(m) => AiError::Invalid(m),
        other => AiError::Invalid(other.to_string()),
    })
}

/// A connection to an HTTP engine.
pub struct HttpModel {
    spec: AdapterSpec,
    kind: EngineKind,
    name: String,
    base: String,
    model: String,
    key: Option<String>,
    client: reqwest::Client,
    pictures: bool,
}

impl std::fmt::Debug for HttpModel {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("HttpModel")
            .field("adapter", &self.spec.name)
            .field("base", &self.base)
            .field("model", &self.model)
            .field("key", &self.key.as_ref().map(|_| "…"))
            .finish()
    }
}

impl HttpModel {
    /// A model for `config` through `spec`, with `key` from the device's
    /// secure storage (none for an own server).
    pub fn new(
        config: &EngineConfig,
        spec: AdapterSpec,
        key: Option<String>,
    ) -> Result<Self, AiError> {
        if !config.engine.is_external() {
            return Err(AiError::Invalid(
                "only external engines go through HTTP".into(),
            ));
        }
        config.validate()?;
        let base = normalize_base_url(&config.base_url)?;
        let key = key.map(|k| k.trim().to_owned()).filter(|k| !k.is_empty());
        if config.engine == EngineKind::OpenaiCompatible && key.is_none() {
            return Err(AiError::NotAvailable(
                "enter the API key on this device first".into(),
            ));
        }
        let client = reqwest::Client::builder()
            .connect_timeout(Duration::from_secs(15))
            .user_agent(concat!("inkstead-core/", env!("CARGO_PKG_VERSION")))
            .build()
            .map_err(|e| AiError::Network(format!("cannot start HTTP: {e}")))?;
        Ok(HttpModel {
            spec,
            kind: config.engine,
            name: if config.name.is_empty() {
                config.model.clone()
            } else {
                config.name.clone()
            },
            base,
            model: config.model.clone(),
            key,
            client,
            pictures: config.pictures,
        })
    }

    fn headers(
        &self,
        pairs: &std::collections::BTreeMap<String, String>,
    ) -> Result<reqwest::header::HeaderMap, AiError> {
        use reqwest::header::{HeaderMap, HeaderName, HeaderValue};
        let mut map = HeaderMap::new();
        map.insert("content-type", HeaderValue::from_static("application/json"));
        map.insert(
            "accept",
            HeaderValue::from_static("text/event-stream, application/json"),
        );
        for (k, v) in pairs {
            let value = if v.contains("{key}") {
                match &self.key {
                    Some(key) => v.replace("{key}", key),
                    None => continue,
                }
            } else {
                v.clone()
            };
            let name = HeaderName::from_bytes(k.as_bytes())
                .map_err(|_| AiError::Invalid(format!("adapter: {k:?} is not a header name")))?;
            let mut value = HeaderValue::from_str(&value).map_err(|_| {
                AiError::Invalid(format!("the value of the header {k} is not valid"))
            })?;
            value.set_sensitive(v.contains("{key}"));
            map.insert(name, value);
        }
        Ok(map)
    }

    /// A message with pictures as content parts, in the format of the
    /// adapter.
    fn parts(&self, m: &super::model::ChatMessage) -> Value {
        let mut parts = Vec::new();
        for img in &m.images {
            if self.spec.name == super::adapter::ANTHROPIC {
                parts.push(json!({
                    "type": "image",
                    "source": { "type": "base64", "media_type": img.mime, "data": img.base64() }
                }));
            } else {
                parts.push(json!({
                    "type": "image_url",
                    "image_url": { "url": format!("data:{};base64,{}", img.mime, img.base64()) }
                }));
            }
        }
        parts.push(json!({ "type": "text", "text": m.content }));
        Value::Array(parts)
    }

    /// The JSON body of a chat request.
    pub(crate) fn chat_body(&self, request: &ChatRequest, stream: bool) -> Value {
        let c = &self.spec.chat;
        let mut body: Map<String, Value> = c.extra.clone();
        body.insert(c.model_field.clone(), json!(self.model));
        let mut system = Vec::new();
        let mut messages = Vec::new();
        for m in &request.messages {
            if m.role == Role::System && c.system_field.is_some() {
                system.push(m.content.clone());
            } else if !m.images.is_empty() && self.reads_pictures() {
                messages.push(json!({ "role": m.role.as_str(), "content": self.parts(m) }));
            } else {
                messages.push(json!({ "role": m.role.as_str(), "content": m.content }));
            }
        }
        if let Some(field) = &c.system_field
            && !system.is_empty()
        {
            body.insert(field.clone(), json!(system.join("\n\n")));
        }
        body.insert(c.messages_field.clone(), Value::Array(messages));
        if let Some(field) = &c.temperature_field {
            let t = (f64::from(request.temperature) * 100.0).round() / 100.0;
            body.insert(field.clone(), json!(t));
        }
        if let Some(field) = &c.max_tokens_field {
            body.insert(field.clone(), json!(request.max_tokens));
        }
        if let Some(field) = &c.stream_field {
            body.insert(field.clone(), json!(stream));
        }
        Value::Object(body)
    }

    /// The chat body changed to what the server's error asks for, when the
    /// error is about the token limit or the temperature field: the limit
    /// goes in `max_completion_tokens`, an unsupported temperature is left
    /// out. None when the error is about something else.
    pub(crate) fn without_refused(&self, body: &Value, message: &str) -> Option<Value> {
        const COMPLETION: &str = "max_completion_tokens";
        let c = &self.spec.chat;
        let said = message.to_ascii_lowercase();
        let names = |field: &str| said.contains(&field.to_ascii_lowercase());
        let refused = said.contains("unsupported")
            || said.contains("not supported")
            || said.contains("only the default");
        let mut out = body.as_object()?.clone();
        if let Some(field) = &c.max_tokens_field
            && field != COMPLETION
            && names(field)
            && said.contains(COMPLETION)
            && !out.contains_key(COMPLETION)
            && let Some(limit) = out.remove(field)
        {
            out.insert(COMPLETION.into(), limit);
            return Some(Value::Object(out));
        }
        if let Some(field) = &c.temperature_field
            && refused
            && names(field)
            && out.remove(field).is_some()
        {
            return Some(Value::Object(out));
        }
        None
    }

    fn url(&self, path: &str) -> String {
        format!("{}{path}", self.base)
    }

    fn error_of(&self, status: u16, body: &[u8]) -> AiError {
        let text = String::from_utf8_lossy(body);
        let message = serde_json::from_slice::<Value>(body)
            .ok()
            .and_then(|v| first_string(&v, &self.spec.error_message))
            .unwrap_or_else(|| {
                let t = text.trim();
                if t.is_empty() {
                    "no error message".to_owned()
                } else {
                    t.chars().take(300).collect()
                }
            });
        AiError::Http {
            status,
            message: self.scrub(&message),
        }
    }

    /// Takes the key out of text from the server, in case it echoes it.
    fn scrub(&self, text: &str) -> String {
        match &self.key {
            Some(k) if k.len() >= 4 => text.replace(k.as_str(), "…"),
            _ => text.to_owned(),
        }
    }

    async fn post(
        &self,
        path: &str,
        headers: &std::collections::BTreeMap<String, String>,
        body: &Value,
        cancel: &Cancel,
    ) -> Result<Option<reqwest::Response>, AiError> {
        let req = self
            .client
            .post(self.url(path))
            .headers(self.headers(headers)?)
            .body(body.to_string());
        tokio::select! {
            r = req.send() => r
                .map(Some)
                .map_err(|e| AiError::Network(self.scrub(&describe(&e)))),
            () = cancelled(cancel) => Ok(None),
        }
    }

    async fn chat_async(
        &self,
        request: &ChatRequest,
        on_text: &mut dyn FnMut(&str),
        cancel: &Cancel,
    ) -> Result<ChatReply, AiError> {
        let mut body = self.chat_body(request, true);
        // A model can refuse a field the protocol has always had (newer
        // OpenAI models want `max_completion_tokens` and only their own
        // temperature). The request is sent again without what it refused.
        let mut retries = 2;
        let (status, is_stream, mut resp) = loop {
            let Some(mut resp) = self
                .post(&self.spec.chat.path, &self.spec.chat.headers, &body, cancel)
                .await?
            else {
                return Ok(stopped(String::new(), None));
            };
            let status = resp.status().as_u16();
            let is_stream = resp
                .headers()
                .get("content-type")
                .and_then(|v| v.to_str().ok())
                .is_some_and(|v| v.contains("text/event-stream"));
            if (200..300).contains(&status) {
                break (status, is_stream, resp);
            }
            let bytes = read_all(&mut resp, cancel).await.unwrap_or_default();
            let error = self.error_of(status, &bytes);
            if let AiError::Http { message, .. } = &error
                && retries > 0
                && matches!(status, 400 | 422)
                && let Some(adjusted) = self.without_refused(&body, message)
            {
                retries -= 1;
                body = adjusted;
                continue;
            }
            return Err(error);
        };
        if !is_stream {
            let bytes = read_all(&mut resp, cancel)
                .await
                .map_err(|e| AiError::Network(self.scrub(&e)))?;
            let value: Value = serde_json::from_slice(&bytes)
                .map_err(|_| AiError::BadResponse("the answer is not JSON".into()))?;
            let text = pointer_str(&value, &self.spec.chat.text).ok_or_else(|| {
                AiError::BadResponse(format!("the answer has no text at {}", self.spec.chat.text))
            })?;
            on_text(&text);
            return Ok(ChatReply {
                text,
                tokens_in: first_u32(&value, &self.spec.chat.usage_in),
                tokens_out: first_u32(&value, &self.spec.chat.usage_out),
                finish: Finish::Done,
                status: Some(status),
            });
        }
        let mut sse = SseReader::default();
        let mut text = String::new();
        let mut tokens_in = None;
        let mut tokens_out = None;
        loop {
            let next = tokio::select! {
                r = tokio::time::timeout(IDLE, resp.chunk()) => r,
                () = cancelled(cancel) => {
                    return Ok(stopped(text, Some(status)));
                }
            };
            let (datas, end) = match next {
                Ok(Ok(Some(c))) => (sse.push(&c), false),
                // A last event without the closing blank line still counts.
                Ok(Ok(None)) => (sse.push(b"\n\n"), true),
                Ok(Err(e)) => {
                    return interrupted(text, status, self.scrub(&describe(&e)));
                }
                Err(_) => {
                    return interrupted(text, status, "the server stopped answering".into());
                }
            };
            for data in datas {
                if self.spec.chat.stream_done.as_deref() == Some(data.as_str()) {
                    return Ok(ChatReply {
                        text,
                        tokens_in,
                        tokens_out,
                        finish: Finish::Done,
                        status: Some(status),
                    });
                }
                let Ok(value) = serde_json::from_str::<Value>(&data) else {
                    continue;
                };
                if value.get("error").is_some_and(|e| !e.is_null()) {
                    let message = first_string(&value, &self.spec.error_message)
                        .unwrap_or_else(|| "the server reported an error".into());
                    return Err(AiError::BadResponse(self.scrub(&message)));
                }
                if let Some(piece) = pointer_str(&value, &self.spec.chat.stream_text)
                    && !piece.is_empty()
                {
                    text.push_str(&piece);
                    on_text(&piece);
                }
                if let Some(n) = first_u32(&value, &self.spec.chat.usage_in) {
                    tokens_in = Some(n);
                }
                if let Some(n) = first_u32(&value, &self.spec.chat.usage_out) {
                    tokens_out = Some(n);
                }
            }
            if end {
                break;
            }
        }
        Ok(ChatReply {
            text,
            tokens_in,
            tokens_out,
            finish: Finish::Done,
            status: Some(status),
        })
    }

    async fn embed_async(
        &self,
        texts: &[String],
        cancel: &Cancel,
    ) -> Result<Vec<Vec<f32>>, AiError> {
        let Some(spec) = &self.spec.embeddings else {
            return Err(AiError::NotAvailable(
                "this adapter has no embeddings".into(),
            ));
        };
        let mut body = Map::new();
        body.insert(spec.model_field.clone(), json!(self.model));
        body.insert(spec.input_field.clone(), json!(texts));
        let Some(mut resp) = self
            .post(&spec.path, &spec.headers, &Value::Object(body), cancel)
            .await?
        else {
            return Err(AiError::NotAvailable("stopped".into()));
        };
        let status = resp.status().as_u16();
        let bytes = read_all(&mut resp, cancel)
            .await
            .map_err(|e| AiError::Network(self.scrub(&e)))?;
        if !(200..300).contains(&status) {
            return Err(self.error_of(status, &bytes));
        }
        let value: Value = serde_json::from_slice(&bytes)
            .map_err(|_| AiError::BadResponse("the answer is not JSON".into()))?;
        let list = value
            .pointer(&spec.vectors)
            .and_then(Value::as_array)
            .ok_or_else(|| AiError::BadResponse("the answer has no vectors".into()))?;
        let mut out = Vec::with_capacity(list.len());
        for item in list {
            let v = item
                .pointer(&spec.vector)
                .and_then(Value::as_array)
                .ok_or_else(|| AiError::BadResponse("a vector is missing".into()))?;
            out.push(
                v.iter()
                    .filter_map(Value::as_f64)
                    .map(|x| x as f32)
                    .collect(),
            );
        }
        if out.len() != texts.len() {
            return Err(AiError::BadResponse(format!(
                "asked for {} vectors, got {}",
                texts.len(),
                out.len()
            )));
        }
        Ok(out)
    }
}

impl LanguageModel for HttpModel {
    fn reads_pictures(&self) -> bool {
        self.pictures
            && (self.spec.name == super::adapter::OPENAI
                || self.spec.name == super::adapter::ANTHROPIC)
    }

    fn info(&self) -> ModelInfo {
        ModelInfo {
            engine: if self.spec.name == super::adapter::OPENAI {
                self.kind.as_str().to_owned()
            } else {
                self.spec.name.clone()
            },
            name: self.name.clone(),
            base_url: self.base.clone(),
            model: self.model.clone(),
            external: true,
            context_tokens: EXTERNAL_CONTEXT,
        }
    }

    fn chat(
        &self,
        request: &ChatRequest,
        on_text: &mut dyn FnMut(&str),
        cancel: &Cancel,
    ) -> Result<ChatReply, AiError> {
        crate::sync::runtime().block_on(self.chat_async(request, on_text, cancel))
    }

    fn embed(&self, texts: &[String], cancel: &Cancel) -> Result<Vec<Vec<f32>>, AiError> {
        crate::sync::runtime().block_on(self.embed_async(texts, cancel))
    }
}

fn stopped(text: String, status: Option<u16>) -> ChatReply {
    ChatReply {
        text,
        tokens_in: None,
        tokens_out: None,
        finish: Finish::Stopped,
        status,
    }
}

fn interrupted(text: String, status: u16, detail: String) -> Result<ChatReply, AiError> {
    if text.is_empty() {
        return Err(AiError::Network(detail));
    }
    Ok(ChatReply {
        text,
        tokens_in: None,
        tokens_out: None,
        finish: Finish::Interrupted,
        status: Some(status),
    })
}

/// A request error without the URL's query, in plain words.
fn describe(e: &reqwest::Error) -> String {
    if e.is_connect() {
        "cannot reach the server".into()
    } else if e.is_timeout() {
        "the server did not answer in time".into()
    } else {
        format!("the connection failed: {e}")
    }
}

async fn cancelled(cancel: &Cancel) {
    while !cancel.is_cancelled() {
        tokio::time::sleep(Duration::from_millis(80)).await;
    }
}

async fn read_all(resp: &mut reqwest::Response, cancel: &Cancel) -> Result<Vec<u8>, String> {
    let mut out = Vec::new();
    loop {
        if cancel.is_cancelled() {
            return Err("stopped".into());
        }
        match tokio::time::timeout(IDLE, resp.chunk()).await {
            Ok(Ok(Some(c))) => out.extend_from_slice(&c),
            Ok(Ok(None)) => return Ok(out),
            Ok(Err(e)) => return Err(describe(&e)),
            Err(_) => return Err("the server did not answer in time".into()),
        }
    }
}

fn pointer_str(value: &Value, pointer: &str) -> Option<String> {
    value.pointer(pointer).and_then(|v| match v {
        Value::String(s) => Some(s.clone()),
        _ => None,
    })
}

fn first_string(value: &Value, pointers: &[String]) -> Option<String> {
    pointers.iter().find_map(|p| match value.pointer(p) {
        Some(Value::String(s)) if !s.is_empty() => Some(s.clone()),
        _ => None,
    })
}

fn first_u32(value: &Value, pointers: &[String]) -> Option<u32> {
    pointers.iter().find_map(|p| {
        value
            .pointer(p)
            .and_then(Value::as_u64)
            .map(|n| u32::try_from(n).unwrap_or(u32::MAX))
    })
}

/// Splits a stream of server-sent events into their `data` fields.
#[derive(Default)]
pub(crate) struct SseReader {
    buf: Vec<u8>,
    data: Vec<String>,
}

impl SseReader {
    /// Adds bytes and returns the data of every event they complete.
    pub(crate) fn push(&mut self, bytes: &[u8]) -> Vec<String> {
        self.buf.extend_from_slice(bytes);
        let mut out = Vec::new();
        while let Some(pos) = self.buf.iter().position(|&b| b == b'\n') {
            let line: Vec<u8> = self.buf.drain(..=pos).collect();
            let line = String::from_utf8_lossy(&line);
            let line = line.trim_end_matches(['\n', '\r']);
            if line.is_empty() {
                if !self.data.is_empty() {
                    out.push(self.data.join("\n"));
                    self.data.clear();
                }
            } else if let Some(rest) = line.strip_prefix("data:") {
                self.data
                    .push(rest.strip_prefix(' ').unwrap_or(rest).to_owned());
            }
            // `event:`, `id:`, `retry:` and comments are not needed.
        }
        out
    }
}
