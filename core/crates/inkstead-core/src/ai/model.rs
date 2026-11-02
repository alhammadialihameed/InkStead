// SPDX-License-Identifier: GPL-3.0-or-later

//! The language model interface (AUD-15).

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

/// Who wrote a message.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Role {
    System,
    User,
    Assistant,
}

impl Role {
    pub fn as_str(self) -> &'static str {
        match self {
            Role::System => "system",
            Role::User => "user",
            Role::Assistant => "assistant",
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ChatMessage {
    pub role: Role,
    pub content: String,
}

impl ChatMessage {
    pub fn system(content: impl Into<String>) -> Self {
        ChatMessage {
            role: Role::System,
            content: content.into(),
        }
    }

    pub fn user(content: impl Into<String>) -> Self {
        ChatMessage {
            role: Role::User,
            content: content.into(),
        }
    }

    pub fn assistant(content: impl Into<String>) -> Self {
        ChatMessage {
            role: Role::Assistant,
            content: content.into(),
        }
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct ChatRequest {
    pub messages: Vec<ChatMessage>,
    /// 0.3 for summaries and questions.
    pub temperature: f32,
    /// The longest answer wanted, in tokens.
    pub max_tokens: u32,
}

/// How an answer ended.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Finish {
    Done,
    /// The user pressed "Stop".
    Stopped,
    /// Local generation stopped because the app went to the background
    /// (AUD-15), or the connection dropped: the partial answer is kept and
    /// marked.
    Interrupted,
}

#[derive(Clone, Debug, PartialEq)]
pub struct ChatReply {
    pub text: String,
    /// What the engine reported, when it did.
    pub tokens_in: Option<u32>,
    pub tokens_out: Option<u32>,
    pub finish: Finish,
    /// The HTTP status, for external engines.
    pub status: Option<u16>,
}

/// What an engine is, for the consent sheet and the log.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ModelInfo {
    /// `local`, `system`, `openai-compatible`, `own-server` or the custom
    /// adapter's name.
    pub engine: String,
    /// The connection name the user gave, or the model's name.
    pub name: String,
    /// Empty for engines on this device.
    pub base_url: String,
    pub model: String,
    /// True when text leaves the device (own API key, own server).
    pub external: bool,
    /// The context the engine takes, in tokens.
    pub context_tokens: u32,
}

/// Errors of the AI features. The apps show `detail`.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum AiError {
    /// The engine cannot run here: "Off", no model, no key, the managed
    /// setting.
    #[error("{0}")]
    NotAvailable(String),
    /// The engine answered with an error: the HTTP status and the error
    /// field of the response.
    #[error("HTTP {status}: {message}")]
    Http { status: u16, message: String },
    /// The engine could not be reached, or the connection dropped.
    #[error("{0}")]
    Network(String),
    /// Text from a private or encrypted note, or a managed setting, keeps
    /// the request on the device.
    #[error("{0}")]
    Blocked(String),
    /// An external request without the user's consent.
    #[error("the request needs your consent first")]
    NoConsent,
    /// Nothing to summarize or to ask about.
    #[error("{0}")]
    NoText(String),
    /// The engine answered something the core cannot read.
    #[error("{0}")]
    BadResponse(String),
    #[error("{0}")]
    Invalid(String),
    /// Reading or writing the library failed.
    #[error("{0}")]
    Library(String),
}

impl From<crate::Error> for AiError {
    fn from(e: crate::Error) -> Self {
        AiError::Library(e.to_string())
    }
}

/// The "Stop" button: set from any thread, read by the engine between
/// tokens.
#[derive(Clone, Debug, Default)]
pub struct Cancel(Arc<AtomicBool>);

impl Cancel {
    pub fn new() -> Self {
        Cancel::default()
    }

    pub fn cancel(&self) {
        self.0.store(true, Ordering::SeqCst);
    }

    pub fn is_cancelled(&self) -> bool {
        self.0.load(Ordering::SeqCst)
    }
}

/// A language model. Implemented by the HTTP adapters in the core and by
/// the engines the apps provide (system model, local runtime). Called off
/// the main thread; `chat` blocks until the answer is complete.
pub trait LanguageModel: Send + Sync {
    fn info(&self) -> ModelInfo;

    /// Answers `request`, passing each piece of text to `on_text` as it
    /// arrives. Returns the whole answer. When `cancel` is set it stops
    /// and returns what it has with [`Finish::Stopped`].
    fn chat(
        &self,
        request: &ChatRequest,
        on_text: &mut dyn FnMut(&str),
        cancel: &Cancel,
    ) -> Result<ChatReply, AiError>;

    /// Vectors for `texts`, for engines with an embedding model.
    fn embed(&self, texts: &[String], cancel: &Cancel) -> Result<Vec<Vec<f32>>, AiError> {
        let _ = (texts, cancel);
        Err(AiError::NotAvailable(
            "this engine has no embedding model".into(),
        ))
    }

    /// Vectors for questions. Some embedding models want a question
    /// marked differently from a passage; the others use [`Self::embed`].
    fn embed_query(&self, texts: &[String], cancel: &Cancel) -> Result<Vec<Vec<f32>>, AiError> {
        self.embed(texts, cancel)
    }
}
