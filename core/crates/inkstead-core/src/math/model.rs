// SPDX-License-Identifier: GPL-3.0-or-later

//! The on-device math model (AUD-18 step 2): handwriting straight to LaTeX.
//!
//! The model is pix2text-mfr 1.5 (MIT licence, by Breezedeus): a DeiT
//! image encoder and a TrOCR text decoder, trained on printed and
//! handwritten formulas, about 120 MB as ONNX. It runs with tract, the
//! pure Rust ONNX runtime the speaker model already uses, so every build
//! has it, the F-Droid one included, and no platform library is needed.
//! See "Math model" in `docs/spec/05-audio-and-recognition.md`.
//!
//! The model is never bundled. It comes from the signed model list as an
//! entry with `"kind": "math"`: one zip file holding `encoder_model.onnx`,
//! `decoder_model.onnx` and `tokenizer.json` (`tools/models/pack-math-model.sh`
//! makes it). It is downloaded into `<app data>/models/math/` under the
//! rules of the speech models (AUD-09). Without it, "Math" reads the
//! strokes through the text recognizer as before.

use std::fs;
use std::io::{ErrorKind, Read};
use std::path::{Path, PathBuf};
use std::sync::Arc;

use tract_onnx::prelude::*;

use super::recognize::{MathCandidate, MathRecognizer};
use crate::error::{Error, IoContext, Result};
use crate::library::Library;
use crate::recognize::{EngineInfo, GrayImage, InputKind};
use crate::speech::models::{
    Installed, ManifestModel, install_into, read_registry, write_registry,
};

/// Folder of the math models inside the app data folder.
pub const MATH_DIR: &str = "models/math";
/// The manifest's `kind` of a math model.
pub const MATH_KIND: &str = "math";
/// The model the settings offer (the only one so far).
pub const DEFAULT_MATH_MODEL: &str = "pix2text-mfr-1.5";
/// The engine id written with a reading.
pub const ENGINE_ID: &str = "inkstead-math";

/// Members of the model's zip.
pub const ENCODER_FILE: &str = "encoder_model.onnx";
pub const DECODER_FILE: &str = "decoder_model.onnx";
pub const TOKENIZER_FILE: &str = "tokenizer.json";

/// The encoder's input is a square picture of this many pixels.
const SIDE: usize = 384;
/// Tokens of the vocabulary that start, end and pad a reading.
const BOS: i64 = 1;
const EOS: i64 = 2;
/// A handwritten formula longer than this is cut off.
const MAX_TOKENS: usize = 200;
/// Up to this many readings: the best one and two alternatives.
const READINGS: usize = 3;

// ------------------------------------------------------------- tokenizer

/// The byte-level BPE vocabulary of `tokenizer.json`: each id's bytes.
#[derive(Clone, Debug)]
pub struct Vocab {
    tokens: Vec<Option<Vec<u8>>>,
}

/// GPT-2's map from the characters a byte-level vocabulary is written in
/// back to the bytes.
fn byte_decoder() -> std::collections::HashMap<char, u8> {
    let mut bs: Vec<u32> = (u32::from('!')..=u32::from('~'))
        .chain(u32::from('¡')..=u32::from('¬'))
        .chain(u32::from('®')..=u32::from('ÿ'))
        .collect();
    let mut cs = bs.clone();
    let mut n = 0;
    for b in 0..256u32 {
        if !bs.contains(&b) {
            bs.push(b);
            cs.push(256 + n);
            n += 1;
        }
    }
    bs.into_iter()
        .zip(cs)
        .filter_map(|(b, c)| Some((char::from_u32(c)?, b as u8)))
        .collect()
}

impl Vocab {
    /// Reads the `model.vocab` and `added_tokens` of a Hugging Face
    /// `tokenizer.json` (byte-level BPE).
    pub fn from_json(json: &[u8]) -> std::result::Result<Self, String> {
        let v: serde_json::Value =
            serde_json::from_slice(json).map_err(|e| format!("tokenizer: {e}"))?;
        let vocab = v["model"]["vocab"]
            .as_object()
            .ok_or("tokenizer: no vocabulary")?;
        let decoder = byte_decoder();
        let mut tokens: Vec<Option<Vec<u8>>> = Vec::new();
        let mut put = |id: usize, bytes: Option<Vec<u8>>| {
            if id >= tokens.len() {
                tokens.resize(id + 1, None);
            }
            tokens[id] = bytes;
        };
        for (text, id) in vocab {
            let Some(id) = id.as_u64().map(|i| i as usize).filter(|i| *i < 1_000_000) else {
                continue;
            };
            let bytes: Option<Vec<u8>> = text.chars().map(|c| decoder.get(&c).copied()).collect();
            put(id, bytes);
        }
        // Special tokens never show in the text.
        for t in v["added_tokens"].as_array().into_iter().flatten() {
            if t["special"].as_bool() == Some(true)
                && let Some(id) = t["id"].as_u64()
            {
                put(id as usize, None);
            }
        }
        if tokens.len() <= EOS as usize {
            return Err("tokenizer: vocabulary too small".into());
        }
        Ok(Vocab { tokens })
    }

    pub fn len(&self) -> usize {
        self.tokens.len()
    }

    pub fn is_empty(&self) -> bool {
        self.tokens.is_empty()
    }

    /// The text of `ids`, special tokens left out.
    pub fn decode(&self, ids: &[i64]) -> String {
        let bytes: Vec<u8> = ids
            .iter()
            .filter_map(|&i| usize::try_from(i).ok())
            .filter_map(|i| self.tokens.get(i).and_then(Option::as_ref))
            .flatten()
            .copied()
            .collect();
        String::from_utf8_lossy(&bytes).into_owned()
    }
}

/// Spaces the model puts between tokens, taken out where LaTeX does not
/// need them: `\frac { 3 } { 4 }` becomes `\frac{3}{4}`. A space stays
/// after a command when a letter follows (`\pi x`).
pub fn tidy_latex(s: &str) -> String {
    let chars: Vec<char> = s
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .collect();
    let mut out = String::with_capacity(chars.len());
    for (i, &c) in chars.iter().enumerate() {
        if c == ' ' {
            let next = chars.get(i + 1).copied().unwrap_or(' ');
            // Keep it only after a command name, before a letter.
            let mut j = out.len();
            let tail: Vec<char> = out
                .chars()
                .rev()
                .take_while(|c| c.is_ascii_alphabetic())
                .collect();
            j -= tail.len();
            let after_command = !tail.is_empty() && out[..j].ends_with('\\');
            if after_command && next.is_ascii_alphabetic() {
                out.push(' ');
            }
            continue;
        }
        out.push(c);
    }
    out
}

/// Whether a reading ends in a loop: a run of 2 to 8 tokens three times
/// over, which a decoder sent down a wrong path tends to produce.
fn runaway(ids: &[i64]) -> bool {
    (2..=8).any(|k| {
        ids.len() >= 3 * k && {
            let tail = &ids[ids.len() - k..];
            ids[ids.len() - 2 * k..ids.len() - k] == *tail
                && ids[ids.len() - 3 * k..ids.len() - 2 * k] == *tail
        }
    })
}

/// Two readings that differ only in spacing commands are one formula.
fn same_formula(a: &str, b: &str) -> bool {
    let bare = |s: &str| {
        ["\\!", "\\,", "\\;", "\\:", "\\quad", "\\ "]
            .iter()
            .fold(s.to_owned(), |t, sp| t.replace(sp, ""))
            .replace(' ', "")
    };
    bare(a) == bare(b)
}

// ----------------------------------------------------------------- image

/// The encoder's input from a black on white picture: the ink is cropped
/// with a small border, scaled to fit [`SIDE`] keeping its shape, centred
/// on white, and normalized to -1..1 on three equal channels (the
/// preprocessing pix2text trains with: DeiT, mean and spread 0.5).
pub fn encoder_input(image: &GrayImage) -> Vec<f32> {
    let (w, h) = (image.width as usize, image.height as usize);
    let px = |x: usize, y: usize| image.pixels.get(y * w + x).copied().unwrap_or(255);
    // Ink bounds.
    let (mut x0, mut y0, mut x1, mut y1) = (w, h, 0, 0);
    for y in 0..h {
        for x in 0..w {
            if px(x, y) < 200 {
                x0 = x0.min(x);
                y0 = y0.min(y);
                x1 = x1.max(x + 1);
                y1 = y1.max(y + 1);
            }
        }
    }
    let mut gray = vec![1.0f32; SIDE * SIDE];
    if x1 > x0 && y1 > y0 {
        let (cw, ch) = ((x1 - x0) as f64, (y1 - y0) as f64);
        // A border of 8% of the longer side, as in the training pictures.
        let border = 0.08 * cw.max(ch);
        let scale = (SIDE as f64 / (cw.max(ch) + 2.0 * border)).min(4.0);
        let (ow, oh) = (cw * scale, ch * scale);
        let (ox, oy) = ((SIDE as f64 - ow) / 2.0, (SIDE as f64 - oh) / 2.0);
        // Each target pixel averages the source pixels it covers (box
        // filter), which also smooths when scaling down a lot.
        for ty in 0..SIDE {
            let sy0 = (ty as f64 - oy) / scale + y0 as f64;
            let sy1 = (ty as f64 + 1.0 - oy) / scale + y0 as f64;
            if sy1 <= y0 as f64 || sy0 >= y1 as f64 {
                continue;
            }
            for tx in 0..SIDE {
                let sx0 = (tx as f64 - ox) / scale + x0 as f64;
                let sx1 = (tx as f64 + 1.0 - ox) / scale + x0 as f64;
                if sx1 <= x0 as f64 || sx0 >= x1 as f64 {
                    continue;
                }
                let (ya, yb) = (
                    sy0.max(0.0).floor() as usize,
                    (sy1.ceil() as usize).min(h).max(1),
                );
                let (xa, xb) = (
                    sx0.max(0.0).floor() as usize,
                    (sx1.ceil() as usize).min(w).max(1),
                );
                let (mut sum, mut n) = (0.0f64, 0.0f64);
                for y in ya..yb {
                    for x in xa..xb {
                        sum += f64::from(px(x, y));
                        n += 1.0;
                    }
                }
                if n > 0.0 {
                    gray[ty * SIDE + tx] = (sum / n / 255.0) as f32;
                }
            }
        }
    }
    let mut out = Vec::with_capacity(3 * SIDE * SIDE);
    for _ in 0..3 {
        out.extend(gray.iter().map(|g| (g - 0.5) / 0.5));
    }
    out
}

// ----------------------------------------------------------------- model

/// A greedy reading: the tokens after BOS, the log probability of each,
/// and the runner-up token with its log probability at each step.
struct Decoded {
    ids: Vec<i64>,
    logp: Vec<f32>,
    second: Vec<(i64, f32)>,
}

/// The loaded model: encoder and decoder planned once.
pub struct MathModel {
    encoder: Arc<TypedRunnableModel>,
    decoder: Arc<TypedRunnableModel>,
    /// Which decoder inputs are the token ids and the encoder's output.
    ids_slot: usize,
    vocab: Vocab,
    version: String,
}

fn load_err(e: impl std::fmt::Display) -> String {
    format!("the math model did not load: {e}")
}

fn member(zip: &mut zip::ZipArchive<fs::File>, name: &str) -> std::result::Result<Vec<u8>, String> {
    let mut f = zip
        .by_name(name)
        .map_err(|e| load_err(format!("{name}: {e}")))?;
    let mut buf = Vec::with_capacity(f.size() as usize);
    f.read_to_end(&mut buf).map_err(load_err)?;
    Ok(buf)
}

impl MathModel {
    /// Opens the model zip of the signed list.
    pub fn open(path: &Path, version: &str) -> std::result::Result<Self, String> {
        let file = fs::File::open(path).map_err(load_err)?;
        let mut zip = zip::ZipArchive::new(file).map_err(load_err)?;
        let encoder = member(&mut zip, ENCODER_FILE)?;
        let decoder = member(&mut zip, DECODER_FILE)?;
        let tokenizer = member(&mut zip, TOKENIZER_FILE)?;
        Self::from_parts(&encoder, &decoder, &tokenizer, version)
    }

    /// The model from its three files' bytes.
    pub fn from_parts(
        encoder: &[u8],
        decoder: &[u8],
        tokenizer: &[u8],
        version: &str,
    ) -> std::result::Result<Self, String> {
        let vocab = Vocab::from_json(tokenizer)?;
        let encoder = tract_onnx::onnx()
            .model_for_read(&mut std::io::Cursor::new(encoder))
            .and_then(|m| m.with_input_fact(0, f32::fact([1, 3, SIDE, SIDE]).into()))
            .and_then(|m| m.into_optimized())
            .map_err(load_err)?;
        let hidden = encoder
            .output_fact(0)
            .map_err(load_err)?
            .shape
            .as_concrete()
            .map(<[usize]>::to_vec)
            .filter(|s| s.len() == 3)
            .ok_or_else(|| load_err("the encoder's output has no fixed shape"))?;
        let encoder = encoder.into_runnable().map_err(load_err)?;

        let mut dec = tract_onnx::onnx()
            .model_for_read(&mut std::io::Cursor::new(decoder))
            .map_err(load_err)?;
        let names: Vec<String> = dec
            .input_outlets()
            .map_err(load_err)?
            .iter()
            .map(|o| dec.node(o.node).name.clone())
            .collect();
        let ids_slot = names
            .iter()
            .position(|n| n.contains("input_ids"))
            .ok_or_else(|| load_err(format!("decoder inputs {names:?}")))?;
        let states_slot = names
            .iter()
            .position(|n| n.contains("encoder_hidden_states"))
            .ok_or_else(|| load_err(format!("decoder inputs {names:?}")))?;
        if names.len() != 2 {
            return Err(load_err(format!("decoder inputs {names:?}")));
        }
        let s = dec.sym("S");
        dec = dec
            .with_input_fact(
                ids_slot,
                InferenceFact::dt_shape(i64::datum_type(), tvec!(1.to_dim(), s.to_dim())),
            )
            .and_then(|m| m.with_input_fact(states_slot, f32::fact(&hidden).into()))
            .map_err(load_err)?;
        // Only the logits are needed.
        let logits = dec.output_outlets().map_err(load_err)?[0];
        dec.select_output_outlets(&[logits]).map_err(load_err)?;
        let decoder = dec
            .into_optimized()
            .and_then(|m| m.into_runnable())
            .map_err(load_err)?;
        Ok(MathModel {
            encoder,
            decoder,
            ids_slot,
            vocab,
            version: version.to_owned(),
        })
    }

    fn encode(&self, image: &GrayImage) -> std::result::Result<TValue, String> {
        let input = tract_ndarray::Array4::from_shape_vec((1, 3, SIDE, SIDE), encoder_input(image))
            .map_err(|e| e.to_string())?;
        let mut out = self
            .encoder
            .run(tvec!(Tensor::from(input).into()))
            .map_err(|e| e.to_string())?;
        Ok(out.remove(0))
    }

    /// Log probabilities of the next token after `ids`.
    fn next(&self, states: &TValue, ids: &[i64]) -> std::result::Result<Vec<f32>, String> {
        let ids = Tensor::from_shape(&[1, ids.len()], ids).map_err(|e| e.to_string())?;
        let mut inputs: TVec<TValue> = tvec!(states.clone(), states.clone());
        inputs[self.ids_slot] = ids.into();
        let out = self.decoder.run(inputs).map_err(|e| e.to_string())?;
        let logits = out[0]
            .to_plain_array_view::<f32>()
            .map_err(|e| e.to_string())?;
        let shape = logits.shape();
        if shape.len() != 3 || shape[1] == 0 {
            return Err(format!("unexpected logits {shape:?}"));
        }
        let last = logits.index_axis(tract_ndarray::Axis(1), shape[1] - 1);
        let row: Vec<f32> = last.iter().copied().collect();
        let max = row.iter().copied().fold(f32::MIN, f32::max);
        let sum: f32 = row.iter().map(|v| (v - max).exp()).sum();
        let log_sum = max + sum.ln();
        Ok(row.into_iter().map(|v| v - log_sum).collect())
    }

    /// Greedy decoding from `prefix`.
    fn greedy(
        &self,
        states: &TValue,
        prefix: &[i64],
        prefix_logp: &[f32],
    ) -> std::result::Result<Decoded, String> {
        let mut ids: Vec<i64> = std::iter::once(BOS).chain(prefix.iter().copied()).collect();
        let mut logp = prefix_logp.to_vec();
        let mut second = vec![(EOS, f32::MIN); prefix.len()];
        while ids.len() <= MAX_TOKENS {
            let lp = self.next(states, &ids)?;
            let mut best = (0usize, f32::MIN);
            let mut runner = (0usize, f32::MIN);
            for (i, &v) in lp.iter().enumerate() {
                if v > best.1 {
                    runner = best;
                    best = (i, v);
                } else if v > runner.1 {
                    runner = (i, v);
                }
            }
            let tok = best.0 as i64;
            if tok == EOS {
                break;
            }
            ids.push(tok);
            logp.push(best.1);
            second.push((runner.0 as i64, runner.1));
        }
        Ok(Decoded {
            ids: ids[1..].to_vec(),
            logp,
            second,
        })
    }

    fn reading(&self, ids: &[i64], logp: &[f32]) -> MathCandidate {
        let mean = if logp.is_empty() {
            0.0
        } else {
            logp.iter().sum::<f32>() / logp.len() as f32
        };
        MathCandidate {
            latex: tidy_latex(&self.vocab.decode(ids)),
            conf: (f64::from(mean.exp()) * 100.0).round() / 100.0,
        }
    }
}

impl MathRecognizer for MathModel {
    fn info(&self) -> EngineInfo {
        EngineInfo {
            id: ENGINE_ID.to_owned(),
            version: self.version.clone(),
            input: InputKind::Image,
        }
    }

    /// The best reading, then up to two alternatives: the greedy reading
    /// with its least certain token swapped for the runner-up, and so on.
    fn recognize(&self, image: &GrayImage) -> std::result::Result<Vec<MathCandidate>, String> {
        let states = self.encode(image)?;
        let Decoded { ids, logp, second } = self.greedy(&states, &[], &[])?;
        let mut out = vec![self.reading(&ids, &logp)];
        // Steps where the runner-up came closest.
        let mut doubts: Vec<usize> = (0..ids.len()).filter(|&i| second[i].1 > f32::MIN).collect();
        doubts.sort_by(|&a, &b| (logp[a] - second[a].1).total_cmp(&(logp[b] - second[b].1)));
        for i in doubts {
            if out.len() >= READINGS {
                break;
            }
            let (tok, lp) = second[i];
            if tok == EOS || lp < logp[i] - 4.0 {
                continue;
            }
            let mut prefix = ids[..i].to_vec();
            prefix.push(tok);
            let mut plp = logp[..i].to_vec();
            plp.push(lp);
            let Decoded {
                ids: alt,
                logp: alt_lp,
                ..
            } = self.greedy(&states, &prefix, &plp)?;
            if runaway(&alt) {
                continue;
            }
            let c = self.reading(&alt, &alt_lp);
            if !c.latex.is_empty() && !out.iter().any(|o| same_formula(&o.latex, &c.latex)) {
                out.push(c);
            }
        }
        out.retain(|c| !c.latex.is_empty());
        Ok(out)
    }
}

// --------------------------------------------------------------- models

/// A math model as the settings screen shows it.
#[derive(Clone, Debug, PartialEq)]
pub struct MathModelState {
    pub id: String,
    /// From the verified manifest; without it the model cannot be
    /// downloaded (an installed model stays usable).
    pub manifest: Option<ManifestModel>,
    pub installed: Option<Installed>,
    /// A newer version in the manifest than the one installed.
    pub newer_version: Option<String>,
}

impl Library {
    pub fn math_models_dir(&self) -> Result<PathBuf> {
        let base = self
            .app_data_dir()
            .ok_or_else(|| Error::NotFound("no app data folder for math models".into()))?;
        let dir = base.join(MATH_DIR);
        fs::create_dir_all(&dir).at(&dir)?;
        Ok(dir)
    }

    /// The math models in the signed list and the ones installed.
    pub fn math_models(&self) -> Vec<MathModelState> {
        let installed = self
            .math_models_dir()
            .map(|d| read_registry(&d).models)
            .unwrap_or_default();
        let mut out: Vec<MathModelState> = self
            .speech_manifest()
            .map(|m| m.models)
            .unwrap_or_default()
            .into_iter()
            .filter(|m| m.kind == MATH_KIND)
            .map(|m| {
                let inst = installed.get(&m.id).cloned();
                MathModelState {
                    id: m.id.clone(),
                    newer_version: inst
                        .as_ref()
                        .filter(|i| i.version != m.version)
                        .map(|_| m.version.clone()),
                    manifest: Some(m),
                    installed: inst,
                }
            })
            .collect();
        for (id, i) in installed {
            if !out.iter().any(|m| m.id == id) {
                out.push(MathModelState {
                    id,
                    manifest: None,
                    installed: Some(i),
                    newer_version: None,
                });
            }
        }
        out
    }

    fn math_entry(&self, id: &str) -> Result<ManifestModel> {
        self.speech_manifest()
            .and_then(|m| {
                m.models
                    .into_iter()
                    .find(|x| x.id == id && x.kind == MATH_KIND)
            })
            .ok_or_else(|| {
                Error::NotFound("the model list is not available; connect and try again".into())
            })
    }

    /// Downloads a math model of the signed list (blocking; progress
    /// through [`Library::speech_model_download`]).
    pub fn download_math_model(&self, id: &str, base_url: Option<&str>) -> Result<Installed> {
        let m = self.math_entry(id)?;
        let installed = self.download_into(&self.math_models_dir()?, &m, base_url)?;
        self.refresh_math_engine();
        Ok(installed)
    }

    /// Checks a file against the signed list and installs it.
    pub fn install_math_model(&self, id: &str, file: &Path) -> Result<Installed> {
        let m = self.math_entry(id)?;
        let installed = install_into(&self.math_models_dir()?, &m, file)?;
        self.refresh_math_engine();
        Ok(installed)
    }

    pub fn delete_math_model(&self, id: &str) -> Result<()> {
        let dir = self.math_models_dir()?;
        let mut r = read_registry(&dir);
        let file = r
            .models
            .remove(id)
            .map(|m| m.file)
            .ok_or_else(|| Error::NotFound(format!("math model {id}")))?;
        for p in [dir.join(&file), dir.join(format!("{file}.part"))] {
            match fs::remove_file(&p) {
                Ok(()) => {}
                Err(e) if e.kind() == ErrorKind::NotFound => {}
                Err(e) => return Err(e).at(&p),
            }
        }
        write_registry(&dir, &r)?;
        self.refresh_math_engine();
        Ok(())
    }

    /// The installed math model file and its version (the first one).
    fn math_model_file(&self) -> Option<(PathBuf, String)> {
        let dir = self.math_models_dir().ok()?;
        read_registry(&dir)
            .models
            .values()
            .map(|i| (dir.join(&i.file), i.version.clone()))
            .find(|(p, _)| p.is_file())
    }

    /// Whether a math model is installed on this device.
    pub fn math_model_installed(&self) -> bool {
        self.math_model_file().is_some()
    }

    /// Tells the core which math model is installed, so "Math" on any
    /// page uses it. Called when the library opens and after an install
    /// or a deletion; the model itself loads on first use.
    pub fn refresh_math_engine(&self) {
        match self.math_model_file() {
            Some(file) => set_installed(Some(file)),
            // Forget a model only when it was this app data folder's.
            None => {
                let dir = self.math_models_dir().ok();
                let mut s = slot();
                if dir.is_some_and(|d| s.file.as_ref().is_some_and(|(p, _)| p.starts_with(&d))) {
                    s.file = None;
                    s.loaded = None;
                }
            }
        }
    }
}

/// The installed model's file and version, and the model once loaded.
#[derive(Default)]
struct Slot {
    file: Option<(PathBuf, String)>,
    loaded: Option<(PathBuf, Arc<MathModel>)>,
}

static SLOT: std::sync::Mutex<Slot> = std::sync::Mutex::new(Slot {
    file: None,
    loaded: None,
});

fn slot() -> std::sync::MutexGuard<'static, Slot> {
    SLOT.lock().unwrap_or_else(|e| e.into_inner())
}

/// Sets the installed model (or none). A different file drops the loaded
/// model.
pub fn set_installed(file: Option<(PathBuf, String)>) {
    let mut s = slot();
    if s.loaded.as_ref().map(|(p, _)| p) != file.as_ref().map(|(p, _)| p) {
        s.loaded = None;
    }
    s.file = file;
}

/// Whether a math model is installed.
pub fn installed() -> bool {
    slot().file.as_ref().is_some_and(|(p, _)| p.is_file())
}

/// The installed model, loaded on first use (which takes a moment).
pub fn installed_engine() -> std::result::Result<Option<Arc<MathModel>>, String> {
    let mut s = slot();
    let Some((path, version)) = s.file.clone().filter(|(p, _)| p.is_file()) else {
        return Ok(None);
    };
    if let Some((p, m)) = s.loaded.as_ref()
        && *p == path
    {
        return Ok(Some(Arc::clone(m)));
    }
    let m = Arc::new(MathModel::open(&path, &version)?);
    s.loaded = Some((path, Arc::clone(&m)));
    Ok(Some(m))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tokenizer() -> Vec<u8> {
        // A tiny byte-level vocabulary: Ġ is the space.
        r#"{"model":{"type":"BPE","vocab":{"<pad>":0,"<s>":1,"</s>":2,"<unk>":3,"\\frac":4,"{":5,"}":6,"3":7,"4":8,"Ġ+":9,"Ġ2":10,"^":11,"Ã©":12}},
            "added_tokens":[{"id":0,"content":"<pad>","special":true},{"id":1,"content":"<s>","special":true},{"id":2,"content":"</s>","special":true}]}"#
            .as_bytes()
            .to_vec()
    }

    #[test]
    fn vocabulary_decodes_byte_level_tokens() {
        let v = Vocab::from_json(&tokenizer()).unwrap();
        assert_eq!(v.len(), 13);
        assert_eq!(
            v.decode(&[1, 4, 5, 7, 6, 5, 8, 6, 9, 10, 11, 5, 7, 6, 2]),
            "\\frac{3}{4} + 2^{3}"
        );
        assert_eq!(v.decode(&[12]), "é");
        assert_eq!(v.decode(&[0, 99, -1]), "");
        assert!(Vocab::from_json(b"{}").is_err());
    }

    #[test]
    fn tidy_takes_out_needless_spaces() {
        assert_eq!(
            tidy_latex(" \\frac { 3 } { 4 } + 2 ^ { 5 } "),
            "\\frac{3}{4}+2^{5}"
        );
        assert_eq!(tidy_latex("\\pi x"), "\\pi x");
        assert_eq!(tidy_latex("\\sin ( x )"), "\\sin(x)");
        assert_eq!(tidy_latex("x = \\sqrt { 2 }"), "x=\\sqrt{2}");
        assert_eq!(
            tidy_latex("\\int _ { 0 } ^ { 1 } x \\, d x"),
            "\\int_{0}^{1}x\\,dx"
        );
    }

    #[test]
    fn loops_and_spacing_variants_are_not_alternatives() {
        assert!(runaway(&[5, 7, 8, 7, 8, 7, 8]));
        assert!(runaway(&[9, 4, 5, 6, 4, 5, 6, 4, 5, 6]));
        assert!(!runaway(&[4, 5, 6, 7, 8, 9]));
        assert!(!runaway(&[7, 7]));
        assert!(same_formula("2x+5=4", "2x\\!+\\!5=4"));
        assert!(same_formula("a\\,b", "a b"));
        assert!(!same_formula("2x+5=4", "2x+5=9"));
    }

    #[test]
    fn encoder_input_centres_the_ink() {
        // A 100 × 20 picture with a black bar in the middle.
        let (w, h) = (100u32, 20u32);
        let mut pixels = vec![255u8; (w * h) as usize];
        for y in 8..12 {
            for x in 10..90 {
                pixels[(y * w + x) as usize] = 0;
            }
        }
        let input = encoder_input(&GrayImage {
            width: w,
            height: h,
            pixels,
        });
        assert_eq!(input.len(), 3 * SIDE * SIDE);
        // White is 1, black -1; the corners are white, the middle black.
        assert_eq!(input[0], 1.0);
        let mid = SIDE / 2 * SIDE + SIDE / 2;
        assert!(input[mid] < -0.9, "{}", input[mid]);
        // The three channels are the same.
        assert_eq!(input[mid], input[SIDE * SIDE + mid]);
        // The bar keeps its shape: rows well above it are white.
        assert_eq!(input[(SIDE / 2 - 40) * SIDE + SIDE / 2], 1.0);
        // An empty picture is all white.
        let empty = encoder_input(&GrayImage {
            width: 4,
            height: 4,
            pixels: vec![255; 16],
        });
        assert!(empty.iter().all(|v| *v == 1.0));
    }

    #[test]
    fn math_models_come_from_the_signed_list_only() {
        let dir = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = Library::open_with(
            dir.path(),
            crate::library::OpenOptions {
                app_data_dir: Some(data.path().to_owned()),
                ..Default::default()
            },
        )
        .unwrap();
        assert!(lib.math_models().is_empty());
        assert!(!lib.math_model_installed());
        lib.refresh_math_engine();
        assert!(!installed());
        assert!(lib.download_math_model(DEFAULT_MATH_MODEL, None).is_err());
        assert!(lib.delete_math_model(DEFAULT_MATH_MODEL).is_err());
    }

    /// The whole path with a signed test list: listed, installed from a
    /// file that matches, refused when it does not, deleted again.
    #[test]
    fn math_model_installs_from_a_signed_test_list() {
        use crate::speech::models::{TEST_KEYS, sign_manifest};
        use sha2::{Digest, Sha256};
        let seed = [42u8; 32];
        let dir = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = Library::open_with(
            dir.path(),
            crate::library::OpenOptions {
                app_data_dir: Some(data.path().to_owned()),
                ..Default::default()
            },
        )
        .unwrap();
        let body = b"not really a model".to_vec();
        let hash = crate::util::hex(&Sha256::digest(&body));
        let json = format!(
            r#"{{"format":"inkstead-model-manifest/1","version":1,"models":[{{"id":"{DEFAULT_MATH_MODEL}","kind":"math","version":"1.5","file":"pix2text-mfr-1.5.zip","size":{},"sha256":"{hash}","license":"MIT","urls":["http://127.0.0.1:9/pix2text-mfr-1.5.zip"]}}]}}"#,
            body.len()
        );
        let (sig, public) = sign_manifest(json.as_bytes(), &seed);
        let key: [u8; 32] = crate::util::b64_decode(&public)
            .unwrap()
            .try_into()
            .unwrap();
        TEST_KEYS.lock().unwrap().push(key);
        lib.set_speech_manifest(json.as_bytes(), &sig).unwrap();
        let listed = lib.math_models();
        assert_eq!(listed.len(), 1);
        assert_eq!(listed[0].id, DEFAULT_MATH_MODEL);
        assert!(listed[0].manifest.is_some() && listed[0].installed.is_none());
        // Math models do not show among the speech models.
        assert!(
            lib.speech_models(0)
                .iter()
                .all(|m| m.entry.id != DEFAULT_MATH_MODEL)
        );

        let wrong = data.path().join("wrong.zip");
        fs::write(&wrong, b"something else").unwrap();
        assert!(lib.install_math_model(DEFAULT_MATH_MODEL, &wrong).is_err());
        assert!(!wrong.exists());
        assert!(!lib.math_model_installed());

        let file = data.path().join("download.zip");
        fs::write(&file, &body).unwrap();
        let inst = lib.install_math_model(DEFAULT_MATH_MODEL, &file).unwrap();
        assert_eq!(inst.version, "1.5");
        assert!(lib.math_model_installed());
        assert!(
            lib.math_models_dir()
                .unwrap()
                .join("pix2text-mfr-1.5.zip")
                .is_file()
        );
        // Not a real model: it does not load, and Math falls back to the text recognizer.
        assert!(
            MathModel::open(
                &lib.math_models_dir().unwrap().join("pix2text-mfr-1.5.zip"),
                "1.5"
            )
            .is_err()
        );

        lib.delete_math_model(DEFAULT_MATH_MODEL).unwrap();
        assert!(!lib.math_model_installed());
        assert!(lib.math_models()[0].installed.is_none());
    }

    /// With the real model: `INKSTEAD_TEST_MATH_MODEL` is the zip that
    /// `tools/models/pack-math-model.sh` makes, or a folder with
    /// `encoder_model.onnx`, `decoder_model.onnx` and `tokenizer.json`.
    #[test]
    #[ignore = "needs the math model (INKSTEAD_TEST_MATH_MODEL)"]
    fn real_model_reads_handwriting() {
        let dir = PathBuf::from(std::env::var("INKSTEAD_TEST_MATH_MODEL").unwrap());
        let t = std::time::Instant::now();
        // The folder of the three files, or the zip of the model list.
        let m = if dir.is_file() {
            MathModel::open(&dir, "1.5").unwrap()
        } else {
            MathModel::from_parts(
                &fs::read(dir.join(ENCODER_FILE)).unwrap(),
                &fs::read(dir.join(DECODER_FILE)).unwrap(),
                &fs::read(dir.join(TOKENIZER_FILE)).unwrap(),
                "1.5",
            )
            .unwrap()
        };
        eprintln!("loaded in {:?}", t.elapsed());
        for (name, strokes) in super::super::tests_ink::samples() {
            let kept: Vec<&crate::ink::Stroke> = strokes.iter().collect();
            let raster = crate::recognize::raster::rasterize(&kept).unwrap();
            let t = std::time::Instant::now();
            let r = m.recognize(&raster.image).unwrap();
            eprintln!("{name}: {r:?} in {:?}", t.elapsed());
            assert!(!r.is_empty());
            assert_eq!(
                r[0].latex,
                super::super::tests_ink::expected(name),
                "{name}"
            );
        }
    }
}
