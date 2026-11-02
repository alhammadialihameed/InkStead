// SPDX-License-Identifier: GPL-3.0-or-later

//! llama.cpp (MIT) as the local language and embedding model (AUD-15,
//! AUD-17), with the `llama` feature. `build.rs` compiles
//! `csrc/llama_shim.c` and links the static llama.cpp libraries that
//! `scripts/build-llama.sh` builds for each target (Metal on iPad, NEON on
//! Android and HarmonyOS).
//!
//! A loaded model keeps one context. It runs one request at a time; the
//! next waits for the lock.

use std::ffi::{CString, c_char, c_void};
use std::path::Path;
use std::sync::Mutex;

use super::model::{
    AiError, Cancel, ChatReply, ChatRequest, Finish, LanguageModel, ModelInfo, Role,
};

type PieceFn = unsafe extern "C" fn(user: *mut c_void, piece: *const c_char, len: i32) -> i32;

unsafe extern "C" {
    fn ink_llama_init();
    fn ink_llama_load(path: *const c_char, gpu_layers: i32) -> *mut c_void;
    fn ink_llama_free_model(model: *mut c_void);
    fn ink_llama_context(
        model: *mut c_void,
        n_ctx: u32,
        threads: i32,
        embeddings: i32,
    ) -> *mut c_void;
    fn ink_llama_free_context(ctx: *mut c_void);
    fn ink_llama_ctx_train(model: *mut c_void) -> i32;
    fn ink_llama_n_ctx(ctx: *mut c_void) -> i32;
    fn ink_llama_dims(model: *mut c_void) -> i32;
    fn ink_llama_format(
        model: *mut c_void,
        roles: *const *const c_char,
        contents: *const *const c_char,
        n: usize,
        buf: *mut c_char,
        len: i32,
    ) -> i32;
    fn ink_llama_generate(
        ctx: *mut c_void,
        prompt: *const c_char,
        temp: f32,
        seed: u32,
        max_tokens: i32,
        on_piece: PieceFn,
        user: *mut c_void,
        n_in: *mut i32,
        n_out: *mut i32,
    ) -> i32;
    fn ink_llama_embed(ctx: *mut c_void, text: *const c_char, out: *mut f32, dims: i32) -> i32;
}

/// A model and its context, freed together.
struct Loaded {
    model: *mut c_void,
    ctx: *mut c_void,
}

// The pointers are only used behind the mutex in `Llama`.
unsafe impl Send for Loaded {}

impl Drop for Loaded {
    fn drop(&mut self) {
        // SAFETY: both came from the shim and are freed once, the context
        // before its model.
        unsafe {
            ink_llama_free_context(self.ctx);
            ink_llama_free_model(self.model);
        }
    }
}

/// What a loaded model is for.
#[derive(Clone, Debug, PartialEq, Eq)]
enum Purpose {
    Chat,
    Embed {
        query_prefix: String,
        passage_prefix: String,
        dims: usize,
    },
}

/// A GGUF model loaded by llama.cpp.
pub struct Llama {
    loaded: Mutex<Loaded>,
    purpose: Purpose,
    info: ModelInfo,
}

fn threads() -> i32 {
    std::thread::available_parallelism()
        .map_or(4, |n| n.get())
        .clamp(1, 8) as i32
}

fn c_string(s: &str) -> CString {
    CString::new(s.replace('\0', " ")).unwrap_or_default()
}

fn open(path: &Path, n_ctx: u32, embeddings: bool) -> Result<(Loaded, u32), AiError> {
    let cpath = c_string(&path.to_string_lossy());
    // SAFETY: plain calls with a valid C string; null results are checked.
    unsafe {
        ink_llama_init();
        let model = ink_llama_load(cpath.as_ptr(), 999);
        if model.is_null() {
            return Err(AiError::NotAvailable(
                "the model could not be loaded; there may not be enough memory, so try a smaller one"
                    .into(),
            ));
        }
        let train = u32::try_from(ink_llama_ctx_train(model)).unwrap_or(0);
        let n_ctx = if train > 0 { n_ctx.min(train) } else { n_ctx };
        let ctx = ink_llama_context(model, n_ctx, threads(), i32::from(embeddings));
        if ctx.is_null() {
            ink_llama_free_model(model);
            return Err(AiError::NotAvailable(
                "there is not enough memory for this model's context; try a smaller one".into(),
            ));
        }
        let n_ctx = u32::try_from(ink_llama_n_ctx(ctx)).unwrap_or(n_ctx);
        Ok((Loaded { model, ctx }, n_ctx))
    }
}

fn local_info(id: &str, model: &str, context_tokens: u32) -> ModelInfo {
    ModelInfo {
        engine: "local".into(),
        name: id.to_owned(),
        base_url: String::new(),
        model: model.to_owned(),
        external: false,
        context_tokens,
    }
}

impl Llama {
    /// Loads a language model for answers with a context of up to
    /// `context_tokens`.
    pub fn open_chat(path: &Path, id: &str, context_tokens: u32) -> Result<Self, AiError> {
        let (loaded, n_ctx) = open(path, context_tokens.max(512), false)?;
        Ok(Llama {
            loaded: Mutex::new(loaded),
            purpose: Purpose::Chat,
            info: local_info(id, id, n_ctx),
        })
    }

    /// Loads an embedding model. `model` names its vectors in the index
    /// (the id and the version), so another model's vectors are never
    /// compared with them.
    pub fn open_embed(
        path: &Path,
        id: &str,
        model: &str,
        query_prefix: &str,
        passage_prefix: &str,
    ) -> Result<Self, AiError> {
        let (loaded, n_ctx) = open(path, 512, true)?;
        // SAFETY: the model pointer is valid while `loaded` lives.
        let dims = usize::try_from(unsafe { ink_llama_dims(loaded.model) }).unwrap_or(0);
        if dims == 0 {
            return Err(AiError::NotAvailable(format!("{id} does not give vectors")));
        }
        Ok(Llama {
            loaded: Mutex::new(loaded),
            purpose: Purpose::Embed {
                query_prefix: query_prefix.to_owned(),
                passage_prefix: passage_prefix.to_owned(),
                dims,
            },
            info: local_info(id, model, n_ctx),
        })
    }

    fn lock(&self) -> std::sync::MutexGuard<'_, Loaded> {
        self.loaded.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// The messages in the model's chat template.
    fn prompt(&self, loaded: &Loaded, request: &ChatRequest) -> Result<CString, AiError> {
        let roles: Vec<CString> = request
            .messages
            .iter()
            .map(|m| {
                c_string(match m.role {
                    Role::System => "system",
                    Role::User => "user",
                    Role::Assistant => "assistant",
                })
            })
            .collect();
        let contents: Vec<CString> = request
            .messages
            .iter()
            .map(|m| c_string(&m.content))
            .collect();
        let role_ptrs: Vec<*const c_char> = roles.iter().map(|c| c.as_ptr()).collect();
        let content_ptrs: Vec<*const c_char> = contents.iter().map(|c| c.as_ptr()).collect();
        let total: usize = request.messages.iter().map(|m| m.content.len()).sum();
        let mut buf = vec![0u8; total * 2 + 1024];
        for _ in 0..2 {
            let len = i32::try_from(buf.len()).unwrap_or(i32::MAX);
            // SAFETY: the pointer arrays hold `n` valid C strings and `buf`
            // has `len` bytes.
            let need = unsafe {
                ink_llama_format(
                    loaded.model,
                    role_ptrs.as_ptr(),
                    content_ptrs.as_ptr(),
                    role_ptrs.len(),
                    buf.as_mut_ptr().cast(),
                    len,
                )
            };
            let Ok(need) = usize::try_from(need) else {
                return Err(AiError::Invalid("the chat could not be formatted".into()));
            };
            if need <= buf.len() {
                buf.truncate(need);
                return Ok(c_string(&String::from_utf8_lossy(&buf)));
            }
            buf = vec![0u8; need + 1];
        }
        Err(AiError::Invalid("the chat could not be formatted".into()))
    }

    fn vector(&self, loaded: &Loaded, text: &str, dims: usize) -> Result<Vec<f32>, AiError> {
        let ctext = c_string(text);
        let mut out = vec![0f32; dims];
        // SAFETY: `out` has `dims` floats and `ctext` is a valid C string.
        let n = unsafe {
            ink_llama_embed(
                loaded.ctx,
                ctext.as_ptr(),
                out.as_mut_ptr(),
                i32::try_from(dims).unwrap_or(i32::MAX),
            )
        };
        if n < 0 {
            // An empty passage has no tokens: no direction at all.
            if n == -1 {
                return Ok(vec![0.0; dims]);
            }
            return Err(AiError::BadResponse("llama.cpp could not embed".into()));
        }
        out.truncate(usize::try_from(n).unwrap_or(0));
        normalize(&mut out);
        Ok(out)
    }

    fn vectors(
        &self,
        texts: &[String],
        prefix: impl Fn(&Purpose) -> &str,
        cancel: &Cancel,
    ) -> Result<Vec<Vec<f32>>, AiError> {
        let Purpose::Embed { dims, .. } = &self.purpose else {
            return Err(AiError::NotAvailable(
                "this engine has no embedding model".into(),
            ));
        };
        let prefix = prefix(&self.purpose);
        let loaded = self.lock();
        let mut out = Vec::with_capacity(texts.len());
        for t in texts {
            if cancel.is_cancelled() {
                return Err(AiError::Invalid("stopped".into()));
            }
            out.push(self.vector(&loaded, &format!("{prefix}{t}"), *dims)?);
        }
        Ok(out)
    }
}

/// Scales `v` to length 1 (cosine then compares directions only).
pub(crate) fn normalize(v: &mut [f32]) {
    let norm = v.iter().map(|x| f64::from(*x).powi(2)).sum::<f64>().sqrt();
    if norm > 0.0 {
        for x in v.iter_mut() {
            *x = (f64::from(*x) / norm) as f32;
        }
    }
}

/// What the streaming callback carries: the app's callback, the "Stop"
/// flag and bytes of a character cut between two pieces.
struct Stream<'a> {
    on_text: &'a mut dyn FnMut(&str),
    cancel: &'a Cancel,
    pending: Vec<u8>,
    text: String,
}

impl Stream<'_> {
    fn push(&mut self, bytes: &[u8]) {
        self.pending.extend_from_slice(bytes);
        let valid = match std::str::from_utf8(&self.pending) {
            Ok(s) => s.len(),
            Err(e) if e.error_len().is_none() => e.valid_up_to(),
            // Bytes that will never be text: let them through as U+FFFD.
            Err(_) => self.pending.len(),
        };
        if valid == 0 {
            return;
        }
        let rest = self.pending.split_off(valid);
        let piece = String::from_utf8_lossy(&self.pending).into_owned();
        self.pending = rest;
        self.text.push_str(&piece);
        (self.on_text)(&piece);
    }
}

unsafe extern "C" fn on_piece(user: *mut c_void, piece: *const c_char, len: i32) -> i32 {
    // SAFETY: `user` is the `Stream` passed to `ink_llama_generate`, alive
    // for the whole call, and `piece` holds `len` bytes.
    let stream = unsafe { &mut *user.cast::<Stream<'_>>() };
    let bytes = unsafe {
        std::slice::from_raw_parts(piece.cast::<u8>(), usize::try_from(len).unwrap_or(0))
    };
    stream.push(bytes);
    i32::from(stream.cancel.is_cancelled())
}

impl LanguageModel for Llama {
    fn info(&self) -> ModelInfo {
        self.info.clone()
    }

    fn chat(
        &self,
        request: &ChatRequest,
        on_text: &mut dyn FnMut(&str),
        cancel: &Cancel,
    ) -> Result<ChatReply, AiError> {
        if self.purpose != Purpose::Chat {
            return Err(AiError::NotAvailable(
                "this is an embedding model; it does not answer".into(),
            ));
        }
        let loaded = self.lock();
        let prompt = self.prompt(&loaded, request)?;
        let mut stream = Stream {
            on_text,
            cancel,
            pending: Vec::new(),
            text: String::new(),
        };
        let (mut n_in, mut n_out) = (0i32, 0i32);
        let seed = (crate::util::now_ms() & 0xffff_ffff) as u32;
        // SAFETY: `prompt` is a valid C string and `stream` outlives the
        // call; the callback only reads what the shim passes.
        let status = unsafe {
            ink_llama_generate(
                loaded.ctx,
                prompt.as_ptr(),
                request.temperature,
                seed,
                i32::try_from(request.max_tokens).unwrap_or(i32::MAX),
                on_piece,
                (&raw mut stream).cast(),
                &mut n_in,
                &mut n_out,
            )
        };
        let finish = match status {
            0 | 2 => Finish::Done,
            1 => Finish::Stopped,
            -2 => {
                return Err(AiError::Invalid(
                    "the text is longer than the model's context; choose a longer context or fewer passages"
                        .into(),
                ));
            }
            _ => return Err(AiError::BadResponse("llama.cpp failed".into())),
        };
        if !stream.pending.is_empty() {
            let rest = String::from_utf8_lossy(&stream.pending).into_owned();
            stream.text.push_str(&rest);
            (stream.on_text)(&rest);
        }
        Ok(ChatReply {
            text: stream.text,
            tokens_in: u32::try_from(n_in).ok(),
            tokens_out: u32::try_from(n_out).ok(),
            finish,
            status: None,
        })
    }

    fn embed(&self, texts: &[String], cancel: &Cancel) -> Result<Vec<Vec<f32>>, AiError> {
        self.vectors(
            texts,
            |p| match p {
                Purpose::Embed { passage_prefix, .. } => passage_prefix,
                Purpose::Chat => "",
            },
            cancel,
        )
    }

    fn embed_query(&self, texts: &[String], cancel: &Cancel) -> Result<Vec<Vec<f32>>, AiError> {
        self.vectors(
            texts,
            |p| match p {
                Purpose::Embed { query_prefix, .. } => query_prefix,
                Purpose::Chat => "",
            },
            cancel,
        )
    }
}
