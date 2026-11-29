// SPDX-License-Identifier: GPL-3.0-or-later

//! Speaker labels (AUD-10), on the device.
//!
//! The speech in a recording is cut into short overlapping windows, each
//! window becomes a voice vector (a speaker embedding model, 3D-Speaker
//! CAM++ in ONNX form, run with tract in pure Rust), and the vectors are
//! clustered: agglomerative clustering on cosine similarity, stopping at
//! a similarity threshold or at the number of speakers the user set. The
//! clusters become speaker turns, which [`Transcript::apply_turns`] turns
//! into labels.
//!
//! The model is never bundled. It comes from the signed model list as an
//! entry with `"kind": "speaker"` and is downloaded into
//! `<app data>/models/speaker/` under the same rules as the speech models
//! (AUD-09). Without it transcripts get no labels. Embeddings are not
//! stored (privacy); labelling again recomputes them.
//!
//! [`Transcript::apply_turns`]: super::transcript::Transcript::apply_turns

use std::f32::consts::PI;
use std::fs;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use tract_onnx::prelude::*;

use super::engine::SpeakerDiarizer;
use super::models::{Installed, ManifestModel, install_into, read_registry, write_registry};
use super::transcript::Turn;
use super::vad::{self, RATE, Region, VadSettings};
use crate::error::{Error, IoContext, Result};
use crate::library::Library;

/// Folder of the speaker models inside the app data folder.
pub const SPEAKER_DIR: &str = "models/speaker";
/// The manifest's `kind` of a speaker model.
pub const SPEAKER_KIND: &str = "speaker";

/// Length of a window that becomes one voice vector.
pub const WINDOW_MS: u64 = 1_500;
/// Step between windows.
pub const HOP_MS: u64 = 750;
/// Speech shorter than this gives no vector.
const MIN_SPEECH_MS: u64 = 500;
/// With "automatic", two groups whose voices are at least this similar
/// (average cosine) are one speaker.
pub const SAME_SPEAKER: f32 = 0.5;
/// Clustering runs on at most this many windows; the others go to the
/// nearest speaker afterwards, so an hour of audio stays fast.
const MAX_CLUSTERED: usize = 600;
/// With "automatic", a speaker heard for less than this joins the most
/// similar other speaker.
const MIN_SPEAKER_MS: u64 = 2_000;
/// The most speakers told apart (AUD-10 settings).
pub const MAX_SPEAKERS: u32 = 10;

// ---------------------------------------------------------------- fbank

const FRAME: usize = 400;
const SHIFT: usize = 160;
const FFT: usize = 512;
const MELS: usize = 80;

/// Kaldi-style log mel filter bank features (25 ms frames every 10 ms,
/// pre-emphasis 0.97, Povey window, 80 mel bins from 20 Hz), the input the
/// 3D-Speaker models were trained on, with the mean over time removed.
pub struct Fbank {
    window: Vec<f32>,
    /// Per mel bin: the first FFT bin and the weights from there.
    banks: Vec<(usize, Vec<f32>)>,
    twiddles: Vec<(f32, f32)>,
}

fn mel(f: f32) -> f32 {
    1127.0 * (1.0 + f / 700.0).ln()
}

impl Default for Fbank {
    fn default() -> Self {
        Self::new()
    }
}

impl Fbank {
    pub fn new() -> Self {
        let window = (0..FRAME)
            .map(|i| (0.5 - 0.5 * (2.0 * PI * i as f32 / (FRAME - 1) as f32).cos()).powf(0.85))
            .collect();
        let bin_hz = RATE as f32 / FFT as f32;
        let (lo, hi) = (mel(20.0), mel(RATE as f32 / 2.0));
        let delta = (hi - lo) / (MELS + 1) as f32;
        let banks = (0..MELS)
            .map(|m| {
                let left = lo + m as f32 * delta;
                let center = left + delta;
                let right = center + delta;
                let mut first = None;
                let mut weights = Vec::new();
                for k in 0..FFT / 2 {
                    let z = mel(k as f32 * bin_hz);
                    let w = if z > left && z < right {
                        if z <= center {
                            (z - left) / (center - left)
                        } else {
                            (right - z) / (right - center)
                        }
                    } else {
                        0.0
                    };
                    if w > 0.0 {
                        first.get_or_insert(k);
                        weights.push(w);
                    } else if first.is_some() {
                        break;
                    }
                }
                (first.unwrap_or(0), weights)
            })
            .collect();
        let twiddles = (0..FFT / 2)
            .map(|k| {
                let a = -2.0 * PI * k as f32 / FFT as f32;
                (a.cos(), a.sin())
            })
            .collect();
        Fbank {
            window,
            banks,
            twiddles,
        }
    }

    /// In-place radix-2 FFT of `FFT` points.
    fn fft(&self, re: &mut [f32], im: &mut [f32]) {
        let n = re.len();
        let mut j = 0;
        for i in 1..n {
            let mut bit = n >> 1;
            while j & bit != 0 {
                j ^= bit;
                bit >>= 1;
            }
            j |= bit;
            if i < j {
                re.swap(i, j);
                im.swap(i, j);
            }
        }
        let mut len = 2;
        while len <= n {
            let step = n / len;
            for start in (0..n).step_by(len) {
                for k in 0..len / 2 {
                    let (c, s) = self.twiddles[k * step];
                    let (a, b) = (start + k, start + k + len / 2);
                    let tr = re[b] * c - im[b] * s;
                    let ti = re[b] * s + im[b] * c;
                    re[b] = re[a] - tr;
                    im[b] = im[a] - ti;
                    re[a] += tr;
                    im[a] += ti;
                }
            }
            len <<= 1;
        }
    }

    /// Frames x 80 features of `samples` (16 kHz, -1 to 1), mean removed.
    pub fn features(&self, samples: &[f32]) -> Vec<[f32; MELS]> {
        if samples.len() < FRAME {
            return Vec::new();
        }
        let frames = 1 + (samples.len() - FRAME) / SHIFT;
        let mut out = Vec::with_capacity(frames);
        let mut re = vec![0.0f32; FFT];
        let mut im = vec![0.0f32; FFT];
        for f in 0..frames {
            let frame = &samples[f * SHIFT..f * SHIFT + FRAME];
            let mean = frame.iter().sum::<f32>() / FRAME as f32;
            re.fill(0.0);
            im.fill(0.0);
            for (i, s) in frame.iter().enumerate() {
                re[i] = (s - mean) * 32768.0;
            }
            for i in (1..FRAME).rev() {
                re[i] -= 0.97 * re[i - 1];
            }
            re[0] -= 0.97 * re[0];
            for (r, w) in re.iter_mut().zip(&self.window) {
                *r *= w;
            }
            self.fft(&mut re, &mut im);
            let mut row = [0.0f32; MELS];
            for (m, (first, weights)) in self.banks.iter().enumerate() {
                let e: f32 = weights
                    .iter()
                    .enumerate()
                    .map(|(i, w)| {
                        let k = first + i;
                        w * (re[k] * re[k] + im[k] * im[k])
                    })
                    .sum();
                row[m] = e.max(f32::EPSILON).ln();
            }
            out.push(row);
        }
        let n = out.len() as f32;
        let mut mean = [0.0f32; MELS];
        for row in &out {
            for (m, v) in row.iter().enumerate() {
                mean[m] += v / n;
            }
        }
        for row in &mut out {
            for (v, m) in row.iter_mut().zip(mean) {
                *v -= m;
            }
        }
        out
    }
}

// ------------------------------------------------------------ embedding

/// Turns a window of speech into a voice vector.
pub trait VoiceEmbedder: Send + Sync {
    /// The vector of `samples` (16 kHz, -1 to 1, [`WINDOW_MS`] long).
    fn embed(&self, samples: &[f32]) -> std::result::Result<Vec<f32>, String>;
}

/// A speaker embedding model in ONNX form (input `[1, frames, 80]`
/// filter bank features, output `[1, dim]`), planned once for windows of
/// [`WINDOW_MS`].
pub struct Embedder {
    plan: Arc<TypedRunnableModel>,
    fbank: Fbank,
    frames: usize,
}

impl Embedder {
    pub fn open(path: &Path) -> std::result::Result<Self, String> {
        let frames = 1 + (window_samples() - FRAME) / SHIFT;
        let plan = tract_onnx::onnx()
            .model_for_path(path)
            .and_then(|m| m.with_input_fact(0, f32::fact([1, frames, MELS]).into()))
            .and_then(|m| m.into_optimized())
            .and_then(|m| m.into_runnable())
            .map_err(|e| format!("the speaker model did not load: {e}"))?;
        Ok(Embedder {
            plan,
            fbank: Fbank::new(),
            frames,
        })
    }
}

impl VoiceEmbedder for Embedder {
    fn embed(&self, samples: &[f32]) -> std::result::Result<Vec<f32>, String> {
        let feats = self.fbank.features(samples);
        if feats.len() < self.frames {
            return Err("window too short".into());
        }
        let flat: Vec<f32> = feats[..self.frames].iter().flatten().copied().collect();
        let input = tract_ndarray::Array3::from_shape_vec((1, self.frames, MELS), flat)
            .map_err(|e| e.to_string())?;
        let out = self
            .plan
            .run(tvec!(Tensor::from(input).into()))
            .map_err(|e| e.to_string())?;
        let v = out[0]
            .to_plain_array_view::<f32>()
            .map_err(|e| e.to_string())?
            .iter()
            .copied()
            .collect();
        Ok(normalized(v))
    }
}

fn window_samples() -> usize {
    (WINDOW_MS * u64::from(RATE) / 1000) as usize
}

fn normalized(mut v: Vec<f32>) -> Vec<f32> {
    let n = v.iter().map(|x| x * x).sum::<f32>().sqrt();
    if n > 0.0 {
        for x in &mut v {
            *x /= n;
        }
    }
    v
}

fn cosine(a: &[f32], b: &[f32]) -> f32 {
    a.iter().zip(b).map(|(x, y)| x * y).sum()
}

// ----------------------------------------------------------- clustering

/// Windows of [`WINDOW_MS`] every [`HOP_MS`] over the speech. Speech
/// shorter than a window but longer than [`MIN_SPEECH_MS`] gives one
/// window, filled up by repeating it.
pub fn windows(regions: &[Region]) -> Vec<Region> {
    let mut out = Vec::new();
    for r in regions {
        let len = r.to_ms.saturating_sub(r.from_ms);
        if len < MIN_SPEECH_MS {
            continue;
        }
        if len <= WINDOW_MS {
            out.push(*r);
            continue;
        }
        let mut at = r.from_ms;
        loop {
            let end = (at + WINDOW_MS).min(r.to_ms);
            out.push(Region {
                from_ms: end.saturating_sub(WINDOW_MS).max(r.from_ms),
                to_ms: end,
            });
            if end >= r.to_ms {
                break;
            }
            at += HOP_MS;
        }
    }
    out
}

/// Groups unit vectors into speakers: average-linkage agglomerative
/// clustering on cosine similarity. With `speakers` 0 groups are joined
/// while they are at least `threshold` similar; otherwise until that many
/// are left. Returns a speaker number per vector, numbered by first
/// appearance.
pub fn cluster(vectors: &[Vec<f32>], speakers: u32, threshold: f32) -> Vec<u32> {
    let n = vectors.len();
    if n == 0 {
        return Vec::new();
    }
    // Cluster a sample when there are many, then give every vector the
    // speaker whose centre is nearest.
    let picked: Vec<usize> = if n > MAX_CLUSTERED {
        (0..MAX_CLUSTERED).map(|i| i * n / MAX_CLUSTERED).collect()
    } else {
        (0..n).collect()
    };
    let m = picked.len();
    let mut sim = vec![0.0f32; m * m];
    for i in 0..m {
        for j in i + 1..m {
            let s = cosine(&vectors[picked[i]], &vectors[picked[j]]);
            sim[i * m + j] = s;
            sim[j * m + i] = s;
        }
    }
    let mut size = vec![1usize; m];
    let mut alive = vec![true; m];
    let mut owner: Vec<usize> = (0..m).collect();
    let mut groups = m;
    let target = if speakers == 0 {
        1
    } else {
        (speakers as usize).min(m)
    };
    while groups > target {
        let mut best = (f32::MIN, 0, 0);
        for i in 0..m {
            if !alive[i] {
                continue;
            }
            for j in i + 1..m {
                if alive[j] && sim[i * m + j] > best.0 {
                    best = (sim[i * m + j], i, j);
                }
            }
        }
        let (s, a, b) = best;
        if speakers == 0 && s < threshold {
            break;
        }
        // Lance-Williams update for average linkage.
        for k in 0..m {
            if alive[k] && k != a && k != b {
                let v = (sim[a * m + k] * size[a] as f32 + sim[b * m + k] * size[b] as f32)
                    / (size[a] + size[b]) as f32;
                sim[a * m + k] = v;
                sim[k * m + a] = v;
            }
        }
        size[a] += size[b];
        alive[b] = false;
        for o in &mut owner {
            if *o == b {
                *o = a;
            }
        }
        groups -= 1;
    }
    let centre = |g: usize| -> Vec<f32> {
        let dim = vectors[0].len();
        let mut c = vec![0.0; dim];
        for (i, o) in owner.iter().enumerate() {
            if *o == g {
                for (x, v) in c.iter_mut().zip(&vectors[picked[i]]) {
                    *x += v;
                }
            }
        }
        normalized(c)
    };
    let roots: Vec<usize> = (0..m).filter(|i| alive[*i]).collect();
    let centres: Vec<Vec<f32>> = roots.iter().map(|g| centre(*g)).collect();
    let group_of: Vec<usize> = if n > MAX_CLUSTERED {
        vectors.iter().map(|v| nearest(&centres, v)).collect()
    } else {
        owner
            .iter()
            .map(|o| roots.iter().position(|r| r == o).unwrap_or(0))
            .collect()
    };
    renumber(&group_of)
}

fn nearest(centres: &[Vec<f32>], v: &[f32]) -> usize {
    let mut best = (f32::MIN, 0);
    for (i, c) in centres.iter().enumerate() {
        let s = cosine(c, v);
        if s > best.0 {
            best = (s, i);
        }
    }
    best.1
}

/// Numbers groups 0, 1, ... in order of first appearance.
fn renumber(groups: &[usize]) -> Vec<u32> {
    let mut order: Vec<usize> = Vec::new();
    groups
        .iter()
        .map(|g| {
            let pos = order.iter().position(|o| o == g).unwrap_or_else(|| {
                order.push(*g);
                order.len() - 1
            });
            pos as u32
        })
        .collect()
}

/// With "automatic": speakers heard for less than [`MIN_SPEAKER_MS`] in
/// all go to the most similar speaker that is heard longer.
fn absorb_short_speakers(windows: &[Region], vectors: &[Vec<f32>], labels: &mut [u32]) {
    let count = labels.iter().max().map_or(0, |m| m + 1) as usize;
    if count < 2 {
        return;
    }
    let mut heard = vec![0u64; count];
    for (w, l) in windows.iter().zip(labels.iter()) {
        heard[*l as usize] += w.to_ms - w.from_ms;
    }
    let long: Vec<usize> = (0..count).filter(|s| heard[*s] >= MIN_SPEAKER_MS).collect();
    if long.is_empty() || long.len() == count {
        return;
    }
    let centres: Vec<Vec<f32>> = long
        .iter()
        .map(|s| {
            let mut c = vec![0.0; vectors[0].len()];
            for (v, l) in vectors.iter().zip(labels.iter()) {
                if *l as usize == *s {
                    for (x, y) in c.iter_mut().zip(v) {
                        *x += y;
                    }
                }
            }
            normalized(c)
        })
        .collect();
    let groups: Vec<usize> = labels
        .iter()
        .zip(vectors)
        .map(|(l, v)| {
            if heard[*l as usize] >= MIN_SPEAKER_MS {
                *l as usize
            } else {
                long[nearest(&centres, v)]
            }
        })
        .collect();
    for (l, n) in labels.iter_mut().zip(renumber(&groups)) {
        *l = n;
    }
}

/// Turns from labelled windows: neighbouring windows of one speaker join;
/// where two overlapping windows disagree the border is the middle of
/// their overlap.
pub fn turns(windows: &[Region], labels: &[u32]) -> Vec<Turn> {
    let mut out: Vec<Turn> = Vec::new();
    for (i, (w, l)) in windows.iter().zip(labels).enumerate() {
        let mut from = w.from_ms;
        if let Some(prev) = i.checked_sub(1).map(|p| windows[p])
            && prev.to_ms > w.from_ms
        {
            from = (w.from_ms + prev.to_ms) / 2;
        }
        let mut to = w.to_ms;
        if let Some(next) = windows.get(i + 1)
            && next.from_ms < w.to_ms
        {
            to = (next.from_ms + w.to_ms) / 2;
        }
        match out.last_mut() {
            Some(t) if t.speaker == *l && t.to_ms >= from => t.to_ms = to,
            _ => out.push(Turn {
                from_ms: from,
                to_ms: to,
                speaker: *l,
            }),
        }
    }
    out
}

/// Speaker diarization with a voice embedder (AUD-10).
pub struct Diarizer<E: VoiceEmbedder + ?Sized> {
    pub embedder: Arc<E>,
    pub threshold: f32,
}

impl<E: VoiceEmbedder + ?Sized> SpeakerDiarizer for Diarizer<E> {
    fn diarize(&self, samples: &[f32], speakers: u32) -> std::result::Result<Vec<Turn>, String> {
        let pcm: Vec<i16> = samples
            .iter()
            .map(|s| (s.clamp(-1.0, 1.0) * 32767.0) as i16)
            .collect();
        let regions = vad::speech_regions(&pcm, VadSettings::default());
        let wins = windows(&regions);
        let len = window_samples();
        let mut vectors = Vec::with_capacity(wins.len());
        let mut buf = Vec::with_capacity(len);
        for w in &wins {
            let a = (w.from_ms * u64::from(RATE) / 1000) as usize;
            let b = ((w.to_ms * u64::from(RATE) / 1000) as usize).min(samples.len());
            let piece = &samples[a.min(b)..b];
            if piece.is_empty() {
                continue;
            }
            buf.clear();
            while buf.len() < len {
                let take = (len - buf.len()).min(piece.len());
                buf.extend_from_slice(&piece[..take]);
            }
            vectors.push(self.embedder.embed(&buf)?);
        }
        if vectors.is_empty() {
            return Ok(Vec::new());
        }
        let wins = &wins[..vectors.len()];
        let speakers = speakers.min(MAX_SPEAKERS);
        let mut labels = cluster(&vectors, speakers, self.threshold);
        if speakers == 0 {
            absorb_short_speakers(wins, &vectors, &mut labels);
        }
        Ok(turns(wins, &labels))
    }
}

// --------------------------------------------------------------- models

/// A speaker model as the settings screen shows it.
#[derive(Clone, Debug, PartialEq)]
pub struct SpeakerModel {
    pub id: String,
    /// From the verified manifest; without it the model cannot be
    /// downloaded (an installed model stays usable).
    pub manifest: Option<ManifestModel>,
    pub installed: Option<Installed>,
    /// A newer version in the manifest than the one installed.
    pub newer_version: Option<String>,
}

impl Library {
    pub fn speaker_models_dir(&self) -> Result<PathBuf> {
        let base = self
            .app_data_dir()
            .ok_or_else(|| Error::NotFound("no app data folder for speaker models".into()))?;
        let dir = base.join(SPEAKER_DIR);
        fs::create_dir_all(&dir).at(&dir)?;
        Ok(dir)
    }

    /// The speaker models in the signed list and the ones installed.
    pub fn speaker_models(&self) -> Vec<SpeakerModel> {
        let installed = self
            .speaker_models_dir()
            .map(|d| read_registry(&d).models)
            .unwrap_or_default();
        let mut out: Vec<SpeakerModel> = self
            .speech_manifest()
            .map(|m| m.models)
            .unwrap_or_default()
            .into_iter()
            .filter(|m| m.kind == SPEAKER_KIND)
            .map(|m| {
                let inst = installed.get(&m.id).cloned();
                SpeakerModel {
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
                out.push(SpeakerModel {
                    id,
                    manifest: None,
                    installed: Some(i),
                    newer_version: None,
                });
            }
        }
        out
    }

    fn speaker_entry(&self, id: &str) -> Result<ManifestModel> {
        self.speech_manifest()
            .and_then(|m| {
                m.models
                    .into_iter()
                    .find(|x| x.id == id && x.kind == SPEAKER_KIND)
            })
            .ok_or_else(|| {
                Error::NotFound("the model list is not available; connect and try again".into())
            })
    }

    /// Downloads a speaker model of the signed list (blocking; progress
    /// through [`Library::speech_model_download`]).
    pub fn download_speaker_model(&self, id: &str, base_url: Option<&str>) -> Result<Installed> {
        let m = self.speaker_entry(id)?;
        self.download_into(&self.speaker_models_dir()?, &m, base_url)
    }

    /// Checks a file against the signed list and installs it.
    pub fn install_speaker_model(&self, id: &str, file: &Path) -> Result<Installed> {
        let m = self.speaker_entry(id)?;
        install_into(&self.speaker_models_dir()?, &m, file)
    }

    pub fn delete_speaker_model(&self, id: &str) -> Result<()> {
        let dir = self.speaker_models_dir()?;
        let mut r = read_registry(&dir);
        let file = r
            .models
            .remove(id)
            .map(|m| m.file)
            .ok_or_else(|| Error::NotFound(format!("speaker model {id}")))?;
        for p in [dir.join(&file), dir.join(format!("{file}.part"))] {
            match fs::remove_file(&p) {
                Ok(()) => {}
                Err(e) if e.kind() == ErrorKind::NotFound => {}
                Err(e) => return Err(e).at(&p),
            }
        }
        let mut slot = self
            .speech
            .speakers
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        if slot.as_ref().is_some_and(|(p, _)| *p == dir.join(&file)) {
            *slot = None;
        }
        write_registry(&dir, &r)
    }

    /// The installed speaker model file (the first one), if any.
    pub fn speaker_model_file(&self) -> Option<PathBuf> {
        let dir = self.speaker_models_dir().ok()?;
        read_registry(&dir)
            .models
            .values()
            .map(|i| dir.join(&i.file))
            .find(|p| p.is_file())
    }

    /// Whether speaker labels can be made on this device.
    pub fn speaker_labels_available(&self) -> bool {
        self.speaker_model_file().is_some()
    }

    /// The core's own diarizer, when a speaker model is installed and
    /// loads.
    pub(crate) fn built_in_diarizer(&self) -> Result<Option<Diarizer<Embedder>>> {
        let Some(path) = self.speaker_model_file() else {
            return Ok(None);
        };
        let mut slot = self
            .speech
            .speakers
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        let embedder = match slot.as_ref() {
            Some((p, e)) if *p == path => Arc::clone(e),
            _ => {
                let e = Arc::new(Embedder::open(&path).map_err(Error::InvalidArgument)?);
                *slot = Some((path, Arc::clone(&e)));
                e
            }
        };
        Ok(Some(Diarizer {
            embedder,
            threshold: SAME_SPEAKER,
        }))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A tiny deterministic random source for fixtures.
    struct Lcg(u64);
    impl Lcg {
        fn next(&mut self) -> f32 {
            self.0 = self
                .0
                .wrapping_mul(6364136223846793005)
                .wrapping_add(1442695040888963407);
            ((self.0 >> 33) as f32 / (1u64 << 31) as f32) - 0.5
        }
    }

    /// `n` vectors around each of the given speaker directions.
    fn voices(speakers: &[usize], noise: f32, seed: u64) -> Vec<Vec<f32>> {
        let mut r = Lcg(seed);
        let dim = 32;
        let bases: Vec<Vec<f32>> = (0..4)
            .map(|_| normalized((0..dim).map(|_| r.next()).collect()))
            .collect();
        speakers
            .iter()
            .map(|s| normalized(bases[*s].iter().map(|x| x + r.next() * noise).collect()))
            .collect()
    }

    #[test]
    fn fbank_matches_kaldi_shapes_and_finds_the_tone() {
        let fb = Fbank::new();
        assert_eq!(fb.banks.len(), MELS);
        assert!(fb.features(&[0.0; 399]).is_empty());
        // 1.5 s gives 148 frames, as the model is planned for.
        let tone: Vec<f32> = (0..window_samples())
            .map(|i| (i as f32 * 1000.0 * 2.0 * PI / RATE as f32).sin() * 0.5)
            .collect();
        let f = fb.features(&tone);
        assert_eq!(f.len(), 148);
        // The mean over time is gone.
        let m: f32 = f.iter().map(|r| r[10]).sum::<f32>() / f.len() as f32;
        assert!(m.abs() < 1e-3);
        // The FFT puts a pure 1 kHz tone into the right bin.
        let mut re: Vec<f32> = (0..FFT)
            .map(|i| (i as f32 * 2.0 * PI * 32.0 / FFT as f32).cos())
            .collect();
        let mut im = vec![0.0; FFT];
        fb.fft(&mut re, &mut im);
        let peak = (0..FFT / 2)
            .max_by(|a, b| (re[*a].hypot(im[*a])).total_cmp(&re[*b].hypot(im[*b])))
            .unwrap();
        assert_eq!(peak, 32);
        assert!((re[32] - FFT as f32 / 2.0).abs() < 1e-2);
    }

    #[test]
    fn windows_cover_speech_with_overlap() {
        let r = |a, b| Region {
            from_ms: a,
            to_ms: b,
        };
        assert!(windows(&[r(0, 400)]).is_empty());
        assert_eq!(windows(&[r(0, 1000)]), vec![r(0, 1000)]);
        let w = windows(&[r(1000, 4000)]);
        assert_eq!(w.first(), Some(&r(1000, 2500)));
        assert_eq!(w.last().unwrap().to_ms, 4000);
        assert!(w.windows(2).all(|p| p[1].from_ms - p[0].from_ms <= HOP_MS));
        assert!(w.iter().all(|x| x.to_ms - x.from_ms == WINDOW_MS));
    }

    #[test]
    fn clusters_two_and_three_speakers_automatically() {
        let two = [0, 0, 1, 1, 0, 1, 1, 0, 0, 1];
        let v = voices(&two, 0.3, 1);
        let labels = cluster(&v, 0, SAME_SPEAKER);
        assert_eq!(labels, two.iter().map(|s| *s as u32).collect::<Vec<_>>());
        let three = [2, 2, 0, 1, 1, 0, 2, 1, 0, 0];
        let v = voices(&three, 0.3, 7);
        let labels = cluster(&v, 0, SAME_SPEAKER);
        // Numbered by first appearance: 2 -> 0, 0 -> 1, 1 -> 2.
        assert_eq!(labels, vec![0, 0, 1, 2, 2, 1, 0, 2, 1, 1]);
    }

    #[test]
    fn one_voice_is_one_speaker_and_a_count_is_respected() {
        let v = voices(&[3; 12], 0.3, 3);
        assert_eq!(cluster(&v, 0, SAME_SPEAKER), vec![0; 12]);
        // Two speakers asked for: two groups, even with one voice.
        let two = cluster(&v, 2, SAME_SPEAKER);
        assert_eq!(two.iter().max(), Some(&1));
        // More asked than there are vectors.
        let few = voices(&[0, 1], 0.1, 5);
        assert_eq!(cluster(&few, 5, SAME_SPEAKER), vec![0, 1]);
        assert!(cluster(&[], 0, SAME_SPEAKER).is_empty());
    }

    #[test]
    fn many_windows_are_clustered_from_a_sample() {
        let pattern: Vec<usize> = (0..1500).map(|i| (i / 50) % 2).collect();
        let v = voices(&pattern, 0.3, 11);
        let labels = cluster(&v, 0, SAME_SPEAKER);
        let want: Vec<u32> = pattern.iter().map(|s| *s as u32).collect();
        let wrong = labels.iter().zip(&want).filter(|(a, b)| a != b).count();
        assert!(wrong < 15, "{wrong} wrong");
    }

    #[test]
    fn short_speakers_join_the_nearest_long_one() {
        let r = |a: u64| Region {
            from_ms: a,
            to_ms: a + WINDOW_MS,
        };
        let wins: Vec<Region> = (0..6).map(|i| r(i * 1000)).collect();
        let v = voices(&[0, 0, 0, 1, 1, 1], 0.1, 2);
        // A stray third label on one window (1.5 s heard).
        let mut labels = vec![0, 0, 2, 1, 1, 1];
        absorb_short_speakers(&wins, &v, &mut labels);
        assert_eq!(labels, vec![0, 0, 0, 1, 1, 1]);
    }

    #[test]
    fn turns_join_and_split_in_overlaps() {
        let r = |a: u64| Region {
            from_ms: a,
            to_ms: a + WINDOW_MS,
        };
        let wins = vec![r(0), r(750), r(1500), r(5000)];
        let t = turns(&wins, &[0, 0, 1, 1]);
        assert_eq!(
            t,
            vec![
                Turn {
                    from_ms: 0,
                    to_ms: 1875,
                    speaker: 0
                },
                Turn {
                    from_ms: 1875,
                    to_ms: 3000,
                    speaker: 1
                },
                Turn {
                    from_ms: 5000,
                    to_ms: 6500,
                    speaker: 1
                },
            ]
        );
    }

    /// An embedder that reads the "voice" from the tone's pitch.
    struct Pitch;
    impl VoiceEmbedder for Pitch {
        fn embed(&self, samples: &[f32]) -> std::result::Result<Vec<f32>, String> {
            let crossings = samples
                .windows(2)
                .filter(|w| w[0] < 0.0 && w[1] >= 0.0)
                .count() as f32;
            Ok(if crossings > 300.0 {
                vec![0.0, 1.0]
            } else {
                vec![1.0, 0.0]
            })
        }
    }

    fn tone(ms: u64, hz: f32) -> Vec<f32> {
        (0..(ms * u64::from(RATE) / 1000))
            .map(|i| (i as f32 * hz * 2.0 * PI / RATE as f32).sin() * 0.3)
            .collect()
    }

    #[test]
    fn diarizes_two_voices_with_a_pause() {
        let mut audio = tone(4_000, 150.0);
        audio.extend(vec![0.0; 16_000]);
        audio.extend(tone(4_000, 400.0));
        audio.extend(vec![0.0; 16_000]);
        audio.extend(tone(3_000, 150.0));
        let d = Diarizer {
            embedder: Arc::new(Pitch),
            threshold: SAME_SPEAKER,
        };
        let turns = d.diarize(&audio, 0).unwrap();
        let speakers: Vec<u32> = turns.iter().map(|t| t.speaker).collect();
        assert_eq!(speakers, vec![0, 1, 0]);
        assert!(
            turns[1].from_ms >= 4_500 && turns[1].from_ms <= 5_200,
            "{turns:?}"
        );
        // Silence only: no turns.
        assert!(d.diarize(&[0.0; 32_000], 0).unwrap().is_empty());
    }

    #[test]
    fn speaker_models_come_from_the_signed_list_only() {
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
        assert!(lib.speaker_models().is_empty());
        assert!(!lib.speaker_labels_available());
        assert!(lib.built_in_diarizer().unwrap().is_none());
        assert!(lib.download_speaker_model("campplus", None).is_err());
        assert!(lib.delete_speaker_model("campplus").is_err());
    }

    /// With a real model: `INKSTEAD_TEST_SPEAKER_MODEL` (CAM++ ONNX) and
    /// `INKSTEAD_TEST_SPEAKER_WAV` (16 kHz mono 16-bit WAV with two or more
    /// voices), `INKSTEAD_TEST_SPEAKERS` the number expected.
    #[test]
    #[ignore = "needs INKSTEAD_TEST_SPEAKER_MODEL and INKSTEAD_TEST_SPEAKER_WAV"]
    fn real_model_tells_voices_apart() {
        let model = std::env::var("INKSTEAD_TEST_SPEAKER_MODEL").unwrap();
        let wav = fs::read(std::env::var("INKSTEAD_TEST_SPEAKER_WAV").unwrap()).unwrap();
        let want: u32 = std::env::var("INKSTEAD_TEST_SPEAKERS")
            .ok()
            .and_then(|s| s.parse().ok())
            .unwrap_or(2);
        let data = wav
            .windows(4)
            .position(|w| w == b"data")
            .map(|p| p + 8)
            .unwrap();
        let samples: Vec<f32> = wav[data..]
            .chunks_exact(2)
            .map(|b| f32::from(i16::from_le_bytes([b[0], b[1]])) / 32768.0)
            .collect();
        let e = Arc::new(Embedder::open(Path::new(&model)).unwrap());
        let d = Diarizer {
            embedder: e,
            threshold: SAME_SPEAKER,
        };
        let t = std::time::Instant::now();
        let turns = d.diarize(&samples, 0).unwrap();
        eprintln!(
            "{:?} for {} s: {turns:?}",
            t.elapsed(),
            samples.len() / 16_000
        );
        let found = turns.iter().map(|t| t.speaker).max().map_or(0, |m| m + 1);
        assert_eq!(found, want, "{turns:?}");
    }
}
