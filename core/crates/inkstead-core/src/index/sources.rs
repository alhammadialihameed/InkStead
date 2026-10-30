// SPDX-License-Identifier: GPL-3.0-or-later

//! What search finds besides typed text (AUD-14; ORG-08 in M5): handwriting
//! from `p-<ULID>.text.json`, scans and photos from `<file>.ocr.json`, the
//! text layer of PDFs, and spoken words from WebVTT transcripts.
//!
//! Everything here is read from those files, so the index can always be
//! rebuilt from them without recognizing or transcribing again. Where they
//! live:
//!
//! | Source | Files | Hit opens |
//! |---|---|---|
//! | Handwriting | `Name.ink/p-<ULID>.text.json`; on a PDF, `File.pdf.ink/p-doc-…-NNNNN.text.json` | the page, word boxes |
//! | Scan | `File.pdf.ocr.json`, `photo.jpg.ocr.json`, `Name.ink/assets/<file>.ocr.json` | the page or image, word boxes |
//! | PDF | the PDF's own text (PDFium builds) | the page, word boxes |
//! | Transcript | `Name.ink/audio/r_<ULID>.vtt` (AUD-08); `<stem>.vtt` next to an audio file (voice notes, AUD-07) | the recording at the word |
//!
//! Transcripts are written by the transcription work (AUD-08 to AUD-11).
//! After it writes or edits a `.vtt` it calls
//! [`crate::Library::refresh_search_sources`] with the file's path; a
//! reindex finds the change too.

use std::fs;
use std::path::Path;

use serde::{Deserialize, Serialize};

use crate::book::BookFile;
use crate::doc::notebook::BOOK_FILE;
use crate::ids::PageId;
use crate::ink::inkj::InkjFile;
use crate::recognize::files::{self as rf, OCR_SUFFIX, TEXT_SUFFIX, Word};
use crate::tree::ItemKind;
use crate::util::mtime_ms;

/// Where a search hit was found.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum HitSource {
    /// An item's name.
    Title,
    /// Typed text in a note.
    Text,
    Handwriting,
    /// Recognized text of a scan, a photo or a scanned PDF page.
    Scan,
    /// A PDF's own text.
    Pdf,
    /// Spoken words in a transcript.
    Transcript,
}

impl HitSource {
    pub const ALL: [HitSource; 6] = [
        HitSource::Title,
        HitSource::Text,
        HitSource::Handwriting,
        HitSource::Scan,
        HitSource::Pdf,
        HitSource::Transcript,
    ];

    /// The name stored in the index and used by the apps.
    pub fn as_str(self) -> &'static str {
        match self {
            HitSource::Title => "title",
            HitSource::Text => "text",
            HitSource::Handwriting => "handwriting",
            HitSource::Scan => "scan",
            HitSource::Pdf => "pdf",
            HitSource::Transcript => "transcript",
        }
    }

    pub fn from_name(name: &str) -> Option<HitSource> {
        HitSource::ALL.into_iter().find(|s| s.as_str() == name)
    }

    /// The value of `in:` (ORG-10), with the Dutch and Arabic words.
    pub(crate) fn from_filter(word: &str) -> Option<HitSource> {
        Some(match word.to_lowercase().as_str() {
            "title" | "name" | "titel" | "naam" | "عنوان" => HitSource::Title,
            "text" | "typed" | "note" | "md" | "tekst" | "getypt" | "نص" => HitSource::Text,
            "handwriting" | "hand" | "ink" | "pen" | "handschrift" | "inkt" | "خط" => {
                HitSource::Handwriting
            }
            "scan" | "scans" | "ocr" | "photo" | "foto" | "مسح" => HitSource::Scan,
            "pdf" => HitSource::Pdf,
            "audio" | "transcript" | "transcripts" | "spoken" | "voice" | "spraak"
            | "transcriptie" | "صوت" => HitSource::Transcript,
            _ => return None,
        })
    }

    /// Ranking weight, after ORG-08: PDF 0.8, OCR and transcripts 0.7,
    /// handwriting as typed text.
    pub(crate) fn weight(self) -> f64 {
        match self {
            HitSource::Title => 10.0,
            HitSource::Text | HitSource::Handwriting => 1.0,
            HitSource::Pdf => 0.8,
            HitSource::Scan | HitSource::Transcript => 0.7,
        }
    }
}

/// A word in a chunk, as stored for finding the hit's place.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub(crate) struct ChunkWord {
    #[serde(rename = "t")]
    pub text: String,
    #[serde(rename = "a", default, skip_serializing_if = "Vec::is_empty")]
    pub alt: Vec<String>,
    /// `[min_x, min_y, max_x, max_y]` on the page (pt, px for an image).
    #[serde(rename = "b", default, skip_serializing_if = "Option::is_none")]
    pub bbox: Option<[f64; 4]>,
    /// When it was said, ms into the recording.
    #[serde(rename = "m", default, skip_serializing_if = "Option::is_none")]
    pub at_ms: Option<i64>,
}

/// One searchable piece of an item: a page of handwriting, a scanned
/// page, a PDF page or a transcript cue.
#[derive(Clone, Debug, PartialEq)]
pub(crate) struct Chunk {
    pub source: HitSource,
    /// Page from 0: the notebook page in order, the PDF page.
    pub page: Option<u32>,
    /// The notebook page id.
    pub page_id: Option<String>,
    /// An image in a notebook (`assets/x.png`), or a recording id.
    pub target: Option<String>,
    pub start_ms: Option<i64>,
    pub end_ms: Option<i64>,
    pub speaker: Option<String>,
    pub words: Vec<ChunkWord>,
}

impl Chunk {
    fn new(source: HitSource) -> Chunk {
        Chunk {
            source,
            page: None,
            page_id: None,
            target: None,
            start_ms: None,
            end_ms: None,
            speaker: None,
            words: Vec::new(),
        }
    }

    /// The words joined, for full-text search.
    pub fn text(&self) -> String {
        let words: Vec<&str> = self.words.iter().map(|w| w.text.as_str()).collect();
        words.join(" ")
    }

    /// The engine alternatives joined (searched at a lower weight).
    pub fn alt(&self) -> String {
        let alts: Vec<&str> = self
            .words
            .iter()
            .flat_map(|w| w.alt.iter().map(String::as_str))
            .collect();
        alts.join(" ")
    }
}

/// The sources of one item.
#[derive(Clone, Debug, Default, PartialEq)]
pub(crate) struct Sources {
    pub chunks: Vec<Chunk>,
    /// Notebook pages with ink but no current recognized text.
    pub pending: u32,
    /// See [`stamp`].
    pub stamp: String,
}

/// Bumped when what is read here changes, so every item is read again.
const VERSION: &str = "s1";
/// Pages of a PDF whose text is indexed.
const MAX_PDF_PAGES: u32 = 5000;
/// Characters of PDF text indexed per file.
const MAX_PDF_CHARS: usize = 10_000_000;
/// File extensions of audio a transcript can sit next to.
const AUDIO_EXTS: &[&str] = &["m4a", "aac", "mp3", "wav", "ogg", "opus", "flac", "caf"];

fn ext_of(name: &str) -> String {
    name.rsplit_once('.')
        .map(|(_, e)| e.to_ascii_lowercase())
        .unwrap_or_default()
}

fn stem_of(name: &str) -> &str {
    name.rsplit_once('.').map_or(name, |(s, _)| s)
}

fn is_audio(name: &str) -> bool {
    AUDIO_EXTS.contains(&ext_of(name).as_str())
}

/// `File.pdf` → `File.pdf.ink`.
fn companion_dir(abs: &Path) -> std::path::PathBuf {
    let mut name = abs.file_name().unwrap_or_default().to_os_string();
    name.push(".ink");
    abs.with_file_name(name)
}

/// The audio file a transcript `x.vtt` belongs to, if it is there.
fn audio_beside(vtt: &Path) -> Option<std::path::PathBuf> {
    let stem = vtt.file_stem()?.to_str()?;
    AUDIO_EXTS
        .iter()
        .map(|e| vtt.with_file_name(format!("{stem}.{e}")))
        .find(|p| p.is_file())
}

fn entry_of(list: &mut Vec<String>, label: &str, path: &Path) {
    if let Ok(meta) = fs::metadata(path) {
        list.push(format!("{label}\0{}\0{}", meta.len(), mtime_ms(&meta)));
    }
}

fn dir_entries(list: &mut Vec<String>, prefix: &str, dir: &Path, keep: &dyn Fn(&str) -> bool) {
    let Ok(rd) = fs::read_dir(dir) else {
        return;
    };
    for e in rd.filter_map(|e| e.ok()) {
        let name = e.file_name().to_string_lossy().into_owned();
        if keep(&name) {
            entry_of(list, &format!("{prefix}{name}"), &e.path());
        }
    }
}

fn notebook_entries(list: &mut Vec<String>, prefix: &str, dir: &Path) {
    dir_entries(list, prefix, dir, &|n| {
        n.ends_with(TEXT_SUFFIX) || n.ends_with(".inkj") || n == BOOK_FILE
    });
    dir_entries(
        list,
        &format!("{prefix}assets/"),
        &dir.join("assets"),
        &|n| n.ends_with(OCR_SUFFIX),
    );
    dir_entries(list, &format!("{prefix}audio/"), &dir.join("audio"), &|n| {
        n.ends_with(".vtt")
    });
}

/// A short hash of the names, sizes and times of the files an item's
/// sources come from, so a reindex sees a page recognized or a transcript
/// written inside a notebook, where the item's own time does not change.
/// Empty for items without sources (notes).
pub(crate) fn stamp(abs: &Path, kind: ItemKind) -> String {
    let mut list: Vec<String> = Vec::new();
    match kind {
        ItemKind::Notebook => notebook_entries(&mut list, "", abs),
        ItemKind::File => {
            let name = abs
                .file_name()
                .map(|n| n.to_string_lossy().into_owned())
                .unwrap_or_default();
            entry_of(&mut list, "ocr", &rf::ocr_path(abs));
            let ext = ext_of(&name);
            if ext == "pdf" || ext == "epub" {
                notebook_entries(&mut list, "ink/", &companion_dir(abs));
            }
            if is_audio(&name) {
                entry_of(&mut list, "vtt", &abs.with_extension("vtt"));
            }
            if ext == "vtt" && audio_beside(abs).is_some() {
                list.push("audio".into());
            }
            if ext != "pdf" && list.is_empty() && ext != "vtt" {
                return String::new();
            }
        }
        _ => return String::new(),
    }
    list.sort();
    let mut h = blake3::Hasher::new();
    for e in &list {
        h.update(e.as_bytes());
        h.update(b"\n");
    }
    let hex = h.finalize().to_hex();
    format!("{VERSION}:{}", &hex[..16])
}

/// Reads the sources of the item at `abs`.
pub(crate) fn read(abs: &Path, kind: ItemKind) -> Sources {
    let mut out = Sources {
        stamp: stamp(abs, kind),
        ..Sources::default()
    };
    if out.stamp.is_empty() {
        return out;
    }
    match kind {
        ItemKind::Notebook => notebook(abs, &mut out, false),
        ItemKind::File => file(abs, &mut out),
        _ => {}
    }
    out
}

fn words_of(words: &[Word]) -> Vec<ChunkWord> {
    words
        .iter()
        .filter(|w| !w.text.trim().is_empty())
        .map(|w| ChunkWord {
            text: w.text.clone(),
            alt: w.alt.clone(),
            bbox: Some(w.bbox),
            at_ms: None,
        })
        .collect()
}

/// The PDF page (from 0) of a PDF companion page id, `p-doc-<ULID>-NNNNN`.
fn doc_page(id: &str) -> Option<u32> {
    if !id.starts_with("p-doc-") {
        return None;
    }
    id.rsplit('-').next()?.parse::<u32>().ok()?.checked_sub(1)
}

/// Whether the page still needs recognizing: it has ink and no stored
/// result, or the stored result no longer matches the ink.
fn page_pending(inkj: &Path, text: Option<&rf::TextFile>, text_path: &Path) -> bool {
    let Ok(ink_meta) = fs::metadata(inkj) else {
        return false;
    };
    if text.is_some()
        && let Ok(t) = fs::metadata(text_path)
        && mtime_ms(&t) >= mtime_ms(&ink_meta)
    {
        return false;
    }
    let Ok(bytes) = fs::read(inkj) else {
        return false;
    };
    let Ok(page) = InkjFile::parse(&bytes, inkj) else {
        return false;
    };
    match text {
        Some(t) => !rf::is_current(t, &page.strokes, true),
        None => page
            .strokes
            .iter()
            .any(|s| crate::recognize::recognizable(s, true)),
    }
}

/// Handwriting, pictures and recordings of a notebook. For a PDF's
/// companion (`on_pdf`), pages are numbered as the PDF's.
fn notebook(dir: &Path, out: &mut Sources, on_pdf: bool) {
    let book_path = dir.join(BOOK_FILE);
    let Some(book) = fs::read(&book_path)
        .ok()
        .and_then(|b| BookFile::parse(&b, &book_path).ok())
    else {
        return;
    };
    let mut pages: Vec<&crate::book::PageEntry> = book
        .pages
        .iter()
        .filter(|p| p.deleted_at.is_none())
        .collect();
    pages.sort_by(|a, b| {
        a.order
            .cmp(&b.order)
            .then_with(|| a.id.as_str().cmp(b.id.as_str()))
    });
    for (n, entry) in pages.iter().enumerate() {
        let id: &PageId = &entry.id;
        let text_path = rf::text_path(dir, id);
        let text = rf::read_text(&text_path).ok().flatten();
        let inkj = dir.join(format!("{id}.inkj"));
        if page_pending(&inkj, text.as_ref(), &text_path) {
            out.pending += 1;
        }
        let Some(text) = text else { continue };
        let words = words_of(&text.words);
        if words.is_empty() {
            continue;
        }
        let page = if on_pdf {
            doc_page(id.as_str()).unwrap_or(n as u32)
        } else {
            n as u32
        };
        out.chunks.push(Chunk {
            page: Some(page),
            page_id: Some(id.as_str().to_owned()),
            words,
            ..Chunk::new(HitSource::Handwriting)
        });
    }
    if on_pdf {
        return;
    }
    if let Ok(rd) = fs::read_dir(dir.join("assets")) {
        let mut names: Vec<String> = rd
            .filter_map(|e| e.ok())
            .map(|e| e.file_name().to_string_lossy().into_owned())
            .filter(|n| n.ends_with(OCR_SUFFIX))
            .collect();
        names.sort();
        for name in names {
            let image = name.trim_end_matches(OCR_SUFFIX);
            let path = dir.join("assets").join(&name);
            let Some(ocr) = rf::read_ocr(&path).ok().flatten() else {
                continue;
            };
            for p in &ocr.pages {
                let words = words_of(&p.words);
                if !words.is_empty() {
                    out.chunks.push(Chunk {
                        target: Some(format!("assets/{image}")),
                        words,
                        ..Chunk::new(HitSource::Scan)
                    });
                }
            }
        }
    }
    if let Ok(rd) = fs::read_dir(dir.join("audio")) {
        let mut names: Vec<String> = rd
            .filter_map(|e| e.ok())
            .map(|e| e.file_name().to_string_lossy().into_owned())
            .filter(|n| n.ends_with(".vtt"))
            .collect();
        names.sort();
        for name in names {
            let path = dir.join("audio").join(&name);
            if let Ok(text) = fs::read_to_string(&path) {
                transcript(&text, Some(stem_of(&name)), out);
            }
        }
    }
}

fn transcript(text: &str, target: Option<&str>, out: &mut Sources) {
    for cue in parse_vtt(text) {
        if cue.words.is_empty() {
            continue;
        }
        out.chunks.push(Chunk {
            target: target.map(str::to_owned),
            start_ms: Some(cue.start_ms),
            end_ms: Some(cue.end_ms),
            speaker: cue.speaker,
            words: cue
                .words
                .into_iter()
                .map(|(text, at)| ChunkWord {
                    text,
                    alt: Vec::new(),
                    bbox: None,
                    at_ms: Some(at),
                })
                .collect(),
            ..Chunk::new(HitSource::Transcript)
        });
    }
}

fn file(abs: &Path, out: &mut Sources) {
    let name = abs
        .file_name()
        .map(|n| n.to_string_lossy().into_owned())
        .unwrap_or_default();
    let ext = ext_of(&name);
    let is_pdf = ext == "pdf";
    let mut ocr_pages: Vec<u32> = Vec::new();
    if let Some(ocr) = rf::read_ocr(&rf::ocr_path(abs)).ok().flatten() {
        for p in &ocr.pages {
            let words = words_of(&p.words);
            if words.is_empty() {
                continue;
            }
            ocr_pages.push(p.page);
            out.chunks.push(Chunk {
                page: is_pdf.then_some(p.page),
                words,
                ..Chunk::new(HitSource::Scan)
            });
        }
    }
    if is_pdf {
        pdf_text(abs, &ocr_pages, out);
    }
    if is_pdf || ext == "epub" {
        let ink = companion_dir(abs);
        if ink.join(BOOK_FILE).is_file() {
            notebook(&ink, out, true);
        }
    }
    if is_audio(&name) {
        if let Ok(text) = fs::read_to_string(abs.with_extension("vtt")) {
            transcript(&text, None, out);
        }
    } else if ext == "vtt"
        && audio_beside(abs).is_none()
        && let Ok(text) = fs::read_to_string(abs)
    {
        // A transcript without its audio is searchable by itself.
        transcript(&text, None, out);
    }
}

/// The PDF's own text, one chunk per page, words with boxes. Pages with
/// OCR are skipped (they have no text of their own). Nothing without
/// PDFium.
fn pdf_text(abs: &Path, skip: &[u32], out: &mut Sources) {
    let Ok(pdf) = crate::pdf::PdfFile::open(abs) else {
        return;
    };
    let mut chars = 0usize;
    for page in 0..pdf.page_count().min(MAX_PDF_PAGES) {
        if skip.contains(&page) {
            continue;
        }
        let Ok(lines) = pdf.lines(page) else {
            break;
        };
        let mut words: Vec<ChunkWord> = Vec::new();
        for line in &lines {
            let mut word = String::new();
            let mut bbox: Option<[f64; 4]> = None;
            let mut flush = |word: &mut String, bbox: &mut Option<[f64; 4]>| {
                if !word.is_empty() {
                    words.push(ChunkWord {
                        text: std::mem::take(word),
                        alt: Vec::new(),
                        bbox: bbox.take().map(|b| b.map(|v| (v * 10.0).round() / 10.0)),
                        at_ms: None,
                    });
                }
                *bbox = None;
            };
            for (c, b) in line.text.chars().zip(line.boxes.iter()) {
                if c.is_whitespace() {
                    flush(&mut word, &mut bbox);
                    continue;
                }
                word.push(c);
                // Generated characters (no ink) have an empty box.
                if b[2] > b[0] {
                    bbox = Some(match bbox {
                        Some(o) => [
                            o[0].min(b[0]),
                            o[1].min(b[1]),
                            o[2].max(b[2]),
                            o[3].max(b[3]),
                        ],
                        None => *b,
                    });
                }
            }
            flush(&mut word, &mut bbox);
        }
        chars += words.iter().map(|w| w.text.len()).sum::<usize>();
        if !words.is_empty() {
            out.chunks.push(Chunk {
                page: Some(page),
                words,
                ..Chunk::new(HitSource::Pdf)
            });
        }
        if chars > MAX_PDF_CHARS {
            break;
        }
    }
}

/// A cue of a WebVTT transcript.
#[derive(Clone, Debug, PartialEq)]
pub(crate) struct Cue {
    pub start_ms: i64,
    pub end_ms: i64,
    pub speaker: Option<String>,
    /// Words with the time they start, from the inline timestamps (the
    /// cue start before the first one).
    pub words: Vec<(String, i64)>,
}

/// `hh:mm:ss.ttt` or `mm:ss.ttt` (a comma works too, as in SRT).
fn timestamp(s: &str) -> Option<i64> {
    let s = s.trim();
    let (main, frac) = s.split_once(['.', ',']).unwrap_or((s, "0"));
    let parts: Vec<&str> = main.split(':').collect();
    let nums: Vec<i64> = parts
        .iter()
        .map(|p| p.parse::<i64>().ok())
        .collect::<Option<_>>()?;
    let secs = match nums.as_slice() {
        [h, m, s] => h * 3600 + m * 60 + s,
        [m, s] => m * 60 + s,
        _ => return None,
    };
    let frac: String = frac.chars().take(3).collect();
    let ms = format!("{frac:0<3}").parse::<i64>().ok()?;
    Some(secs * 1000 + ms)
}

fn entities(s: &str) -> String {
    if !s.contains('&') {
        return s.to_owned();
    }
    s.replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&nbsp;", " ")
        .replace("&lrm;", "")
        .replace("&rlm;", "")
        .replace("&quot;", "\"")
        .replace("&#39;", "'")
        .replace("&amp;", "&")
}

fn cue_words(payload: &str, start: i64, speaker: &mut Option<String>) -> Vec<(String, i64)> {
    let mut out: Vec<(String, i64)> = Vec::new();
    let mut t = start;
    let mut word = String::new();
    let mut word_t = start;
    let mut rest = payload;
    let flush = |word: &mut String, at: i64, out: &mut Vec<(String, i64)>| {
        let w = entities(word);
        let w = w.trim();
        if !w.is_empty() {
            out.push((w.to_owned(), at));
        }
        word.clear();
    };
    while let Some(c) = rest.chars().next() {
        if c == '<'
            && let Some(end) = rest.find('>')
        {
            let tag = &rest[1..end];
            if let Some(name) = tag.strip_prefix('v').filter(|n| n.starts_with([' ', '.'])) {
                // <v Speaker 1> or <v.loud Speaker 1>.
                let name = name.split_once(' ').map_or("", |(_, n)| n).trim();
                if !name.is_empty() {
                    *speaker = Some(entities(name));
                }
            } else if tag.starts_with(|c: char| c.is_ascii_digit())
                && let Some(at) = timestamp(tag)
            {
                flush(&mut word, word_t, &mut out);
                t = at;
                word_t = at;
            }
            rest = &rest[end + 1..];
            continue;
        }
        if c.is_whitespace() {
            flush(&mut word, word_t, &mut out);
            word_t = t;
        } else {
            if word.is_empty() {
                word_t = t;
            }
            word.push(c);
        }
        rest = &rest[c.len_utf8()..];
    }
    flush(&mut word, word_t, &mut out);
    out
}

/// The cues of a WebVTT file (header, `NOTE`, `STYLE` and `REGION` blocks
/// skipped).
pub(crate) fn parse_vtt(text: &str) -> Vec<Cue> {
    let text = text
        .strip_prefix('\u{FEFF}')
        .unwrap_or(text)
        .replace("\r\n", "\n");
    let mut out = Vec::new();
    for block in text.split("\n\n") {
        let lines: Vec<&str> = block.lines().filter(|l| !l.trim().is_empty()).collect();
        let Some(first) = lines.first() else {
            continue;
        };
        if ["WEBVTT", "NOTE", "STYLE", "REGION"]
            .iter()
            .any(|k| first.starts_with(k))
        {
            continue;
        }
        let Some(ti) = lines.iter().position(|l| l.contains("-->")) else {
            continue;
        };
        let (a, b) = lines[ti].split_once("-->").unwrap_or(("", ""));
        let (Some(start), Some(end)) = (
            timestamp(a),
            timestamp(b.split_whitespace().next().unwrap_or("")),
        ) else {
            continue;
        };
        let mut speaker = None;
        let mut words = Vec::new();
        for line in &lines[ti + 1..] {
            words.extend(cue_words(line, start, &mut speaker));
        }
        out.push(Cue {
            start_ms: start,
            end_ms: end,
            speaker,
            words,
        });
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_webvtt() {
        let vtt = "WEBVTT\n\nNOTE inkstead engine=local model=small-q5_1 lang=auto\n\n00:12:34.120 --> 00:12:38.900\n<v Speaker 1><00:12:34.120>The <00:12:34.300>nucleus <00:12:34.910>contains <00:12:35.200>the <00:12:35.350>DNA.\n\ncue-2\n12:40.000 --> 12:41.500 align:start\nPlain &amp; <b>simple</b>\n";
        let cues = parse_vtt(vtt);
        assert_eq!(cues.len(), 2);
        assert_eq!(cues[0].start_ms, 754_120);
        assert_eq!(cues[0].end_ms, 758_900);
        assert_eq!(cues[0].speaker.as_deref(), Some("Speaker 1"));
        assert_eq!(
            cues[0].words,
            [
                ("The".to_owned(), 754_120),
                ("nucleus".to_owned(), 754_300),
                ("contains".to_owned(), 754_910),
                ("the".to_owned(), 755_200),
                ("DNA.".to_owned(), 755_350),
            ]
        );
        assert_eq!(cues[1].start_ms, 760_000);
        assert_eq!(cues[1].speaker, None);
        let words: Vec<&str> = cues[1].words.iter().map(|w| w.0.as_str()).collect();
        assert_eq!(words, ["Plain", "&", "simple"]);
        assert!(cues[1].words.iter().all(|w| w.1 == 760_000));
        assert_eq!(timestamp("01:02:03,5"), Some(3_723_500));
        assert_eq!(timestamp("nope"), None);
    }

    #[test]
    fn filters_and_names() {
        assert_eq!(
            HitSource::from_filter("Handwriting"),
            Some(HitSource::Handwriting)
        );
        assert_eq!(HitSource::from_filter("audio"), Some(HitSource::Transcript));
        assert_eq!(HitSource::from_filter("bron"), None);
        for s in HitSource::ALL {
            assert_eq!(HitSource::from_name(s.as_str()), Some(s));
        }
        assert_eq!(doc_page("p-doc-01JBX4Q8RW3KZ5V7N2M4C6T8E0-00003"), Some(2));
        assert_eq!(doc_page("p-01JBX4Q8RW3KZ5V7N2M4C6T8E0"), None);
    }
}
