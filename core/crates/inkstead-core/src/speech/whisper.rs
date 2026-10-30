// SPDX-License-Identifier: GPL-3.0-or-later

//! whisper.cpp (MIT) as the core's speech engine, with the `whisper`
//! feature. `build.rs` compiles `csrc/whisper_shim.c` and links the static
//! whisper.cpp libraries that `scripts/build-whisper.sh` builds for each
//! target (Metal on iPad, NEON on Android and HarmonyOS).
//!
//! One model is kept loaded; asking for another model loads that one
//! instead. A whisper.cpp context runs one transcription at a time.

use std::ffi::{CStr, CString, c_char, c_void};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

use super::Speech;
use super::engine::{EngineInfo, EngineSegment, SpeechEngine, SpeechRequest};
use super::transcript::Piece;

unsafe extern "C" {
    fn ink_whisper_open(model_path: *const c_char, use_gpu: i32) -> *mut c_void;
    fn ink_whisper_close(ctx: *mut c_void);
    fn ink_whisper_version() -> *const c_char;
    fn ink_whisper_run(
        ctx: *mut c_void,
        samples: *const f32,
        n: i32,
        lang: *const c_char,
        prompt: *const c_char,
        translate: i32,
        threads: i32,
    ) -> i32;
    fn ink_whisper_segments(ctx: *mut c_void) -> i32;
    fn ink_whisper_segment_t0(ctx: *mut c_void, i: i32) -> i64;
    fn ink_whisper_segment_t1(ctx: *mut c_void, i: i32) -> i64;
    fn ink_whisper_segment_no_speech(ctx: *mut c_void, i: i32) -> f32;
    fn ink_whisper_tokens(ctx: *mut c_void, i: i32) -> i32;
    fn ink_whisper_token(
        ctx: *mut c_void,
        i: i32,
        j: i32,
        text: *mut *const c_char,
        t0: *mut i64,
        t1: *mut i64,
        p: *mut f32,
        plog: *mut f32,
    ) -> i32;
    fn ink_whisper_language(ctx: *mut c_void) -> *const c_char;
}

struct Context(*mut c_void);

// The context is only used behind the mutex in `Whisper`.
unsafe impl Send for Context {}

impl Drop for Context {
    fn drop(&mut self) {
        // SAFETY: the pointer came from `ink_whisper_open` and is freed once.
        unsafe { ink_whisper_close(self.0) };
    }
}

fn text_of(ptr: *const c_char) -> String {
    if ptr.is_null() {
        return String::new();
    }
    // SAFETY: whisper.cpp returns NUL-terminated strings that live until
    // the next run on the context, which the mutex rules out.
    unsafe { CStr::from_ptr(ptr) }
        .to_string_lossy()
        .into_owned()
}

/// A loaded whisper.cpp model.
pub struct Whisper {
    ctx: Mutex<Context>,
    model: PathBuf,
}

impl Whisper {
    /// Loads a ggml model file. `None` when whisper.cpp cannot read it.
    pub fn open(model: &Path) -> Option<Self> {
        let path = CString::new(model.to_string_lossy().as_bytes()).ok()?;
        // SAFETY: `path` is a valid C string for the call.
        let ctx = unsafe { ink_whisper_open(path.as_ptr(), 1) };
        if ctx.is_null() {
            return None;
        }
        Some(Whisper {
            ctx: Mutex::new(Context(ctx)),
            model: model.to_owned(),
        })
    }
}

impl SpeechEngine for Whisper {
    fn info(&self) -> EngineInfo {
        // SAFETY: a static string.
        let version = text_of(unsafe { ink_whisper_version() });
        EngineInfo {
            id: "whisper.cpp".into(),
            version,
        }
    }

    fn transcribe(
        &self,
        samples: &[f32],
        request: &SpeechRequest<'_>,
    ) -> Result<Vec<EngineSegment>, String> {
        if request.model_path != self.model {
            return Err("another model is loaded".into());
        }
        let lang = CString::new(request.lang.unwrap_or("auto")).map_err(|e| e.to_string())?;
        let prompt = CString::new(request.prompt.replace('\0', " ")).map_err(|e| e.to_string())?;
        let ctx = self.ctx.lock().unwrap_or_else(|e| e.into_inner());
        let c = ctx.0;
        let n = i32::try_from(samples.len()).map_err(|_| "piece too long".to_owned())?;
        // SAFETY: `samples` holds `n` floats; the strings outlive the call.
        let status = unsafe {
            ink_whisper_run(
                c,
                samples.as_ptr(),
                n,
                lang.as_ptr(),
                prompt.as_ptr(),
                i32::from(request.translate),
                request.threads.clamp(1, 8) as i32,
            )
        };
        if status != 0 {
            return Err(format!("whisper.cpp failed ({status})"));
        }
        // SAFETY: the context finished a run; the accessors read its result.
        let detected = text_of(unsafe { ink_whisper_language(c) });
        let count = unsafe { ink_whisper_segments(c) };
        let mut out = Vec::with_capacity(count.max(0) as usize);
        for i in 0..count {
            let (t0, t1, no_speech, tokens) = unsafe {
                (
                    ink_whisper_segment_t0(c, i),
                    ink_whisper_segment_t1(c, i),
                    ink_whisper_segment_no_speech(c, i),
                    ink_whisper_tokens(c, i),
                )
            };
            let mut pieces = Vec::new();
            let mut logsum = 0.0f32;
            let mut counted = 0u32;
            for j in 0..tokens {
                let mut text: *const c_char = std::ptr::null();
                let (mut a, mut b, mut p, mut plog) = (0i64, 0i64, 0f32, 0f32);
                let special = unsafe {
                    ink_whisper_token(c, i, j, &mut text, &mut a, &mut b, &mut p, &mut plog)
                };
                if special != 0 {
                    continue;
                }
                logsum += plog;
                counted += 1;
                pieces.push(Piece {
                    text: text_of(text),
                    from_ms: a.max(0) as u64,
                    to_ms: b.max(a).max(0) as u64,
                    p,
                });
            }
            out.push(EngineSegment {
                from_ms: t0.max(0) as u64,
                to_ms: t1.max(t0).max(0) as u64,
                lang: detected.clone(),
                pieces,
                avg_logprob: if counted > 0 {
                    logsum / counted as f32
                } else {
                    0.0
                },
                no_speech,
                approximate: false,
            });
        }
        Ok(out)
    }
}

/// The loaded engine for `model`, loading it (and dropping another one)
/// when needed.
pub(crate) fn shared(speech: &Speech, model: &Path) -> Option<Arc<dyn SpeechEngine>> {
    let mut slot = speech.whisper.lock().unwrap_or_else(|e| e.into_inner());
    if let Some((path, engine)) = slot.as_ref()
        && path == model
    {
        return Some(Arc::clone(engine) as Arc<dyn SpeechEngine>);
    }
    *slot = None;
    let engine = Arc::new(Whisper::open(model)?);
    *slot = Some((model.to_owned(), Arc::clone(&engine)));
    Some(engine)
}
