// SPDX-License-Identifier: GPL-3.0-or-later

//! A transcript (AUD-08, AUD-10, AUD-11): cues with word timings and
//! speakers, read from and written to WebVTT, edited without losing the
//! timings, exported as Markdown, plain text, WebVTT or SRT.
//!
//! Only `std` is used here, so the logic can be checked on its own. The
//! JSON next to the `.vtt` (confidence per word, language per cue, the
//! speaker names) is in `sidecar.rs`.

use std::collections::BTreeMap;
use std::fmt::Write as _;

/// A word with the moment it starts in the recording.
#[derive(Clone, Debug, PartialEq)]
pub struct Word {
    pub text: String,
    pub at_ms: u64,
    /// 0 to 1; 1 when unknown (a `.vtt` without its JSON) or corrected by
    /// hand.
    pub conf: f32,
}

/// One cue: a stretch of speech by one speaker.
#[derive(Clone, Debug, PartialEq)]
pub struct Cue {
    pub start_ms: u64,
    pub end_ms: u64,
    /// Speaker key (`S1`, `S2`, ...), named in [`Transcript::speakers`].
    pub speaker: Option<String>,
    /// Language the engine detected for this stretch (`nl`, `ar`, ...).
    pub lang: Option<String>,
    /// The word times are spread evenly over the cue, not measured.
    pub approximate: bool,
    pub words: Vec<Word>,
}

impl Cue {
    /// The words joined by spaces.
    pub fn text(&self) -> String {
        let mut out = String::new();
        for (i, w) in self.words.iter().enumerate() {
            if i > 0 {
                out.push(' ');
            }
            out.push_str(&w.text);
        }
        out
    }
}

/// The `NOTE inkstead ...` line.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Meta {
    /// `local`, or `api:<connection name>`.
    pub engine: String,
    pub model: String,
    /// The language asked for: `auto` or a Whisper language code.
    pub lang: String,
    /// RFC 3339 UTC.
    pub created: String,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Transcript {
    pub meta: Meta,
    pub cues: Vec<Cue>,
    /// Speaker key to the name the user gave. Keys without a name show as
    /// "Speaker <n>".
    pub speakers: BTreeMap<String, String>,
}

/// A piece of text from an engine: a whole word, or the part of one a
/// token holds. A piece that starts with white space begins a new word.
#[derive(Clone, Debug, PartialEq)]
pub struct Piece {
    pub text: String,
    pub from_ms: u64,
    pub to_ms: u64,
    /// Probability of the piece, 0 to 1.
    pub p: f32,
}

/// Joins an engine's pieces into words. Control tokens (`[_BEG_]`,
/// `<|en|>`) and empty pieces are skipped. A word starts at its first
/// piece and its confidence is the mean of its pieces.
pub fn words_from_pieces(pieces: &[Piece]) -> Vec<Word> {
    let mut out: Vec<Word> = Vec::new();
    let mut probs: Vec<(f32, u32)> = Vec::new();
    for p in pieces {
        let t = p.text.as_str();
        let trimmed = t.trim();
        if trimmed.is_empty() || is_control(trimmed) {
            continue;
        }
        let starts_word = t.starts_with(char::is_whitespace) || out.is_empty();
        if starts_word {
            out.push(Word {
                text: trimmed.to_owned(),
                at_ms: p.from_ms,
                conf: 0.0,
            });
            probs.push((p.p.clamp(0.0, 1.0), 1));
        } else if let (Some(w), Some(pr)) = (out.last_mut(), probs.last_mut()) {
            w.text.push_str(t.trim_end());
            pr.0 += p.p.clamp(0.0, 1.0);
            pr.1 += 1;
        }
    }
    for (w, (sum, n)) in out.iter_mut().zip(probs) {
        w.conf = round2(sum / n as f32);
    }
    out
}

fn is_control(t: &str) -> bool {
    (t.starts_with("[_") && t.ends_with(']')) || (t.starts_with("<|") && t.ends_with("|>"))
}

fn round2(v: f32) -> f32 {
    (v * 100.0).round() / 100.0
}

/// `00:12:34.120`.
pub fn vtt_time(ms: u64) -> String {
    format!(
        "{:02}:{:02}:{:02}.{:03}",
        ms / 3_600_000,
        ms / 60_000 % 60,
        ms / 1000 % 60,
        ms % 1000
    )
}

/// `00:12:34,120`.
fn srt_time(ms: u64) -> String {
    vtt_time(ms).replace('.', ",")
}

/// `12:34`, or `1:02:03` from an hour on (as in time links).
pub fn clock(ms: u64) -> String {
    let s = ms / 1000;
    if s >= 3600 {
        format!("{}:{:02}:{:02}", s / 3600, s / 60 % 60, s % 60)
    } else {
        format!("{}:{:02}", s / 60, s % 60)
    }
}

/// Reads `hh:mm:ss.mmm` or `mm:ss.mmm`.
pub fn parse_vtt_time(text: &str) -> Option<u64> {
    let (whole, frac) = text.trim().split_once('.')?;
    if frac.len() != 3 || !frac.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    let parts: Vec<&str> = whole.split(':').collect();
    if !(2..=3).contains(&parts.len()) {
        return None;
    }
    let mut seconds: u64 = 0;
    for (i, part) in parts.iter().enumerate() {
        if part.is_empty() || !part.bytes().all(|b| b.is_ascii_digit()) {
            return None;
        }
        let n: u64 = part.parse().ok()?;
        if i > 0 && n >= 60 {
            return None;
        }
        seconds = seconds.checked_mul(60)?.checked_add(n)?;
    }
    seconds.checked_mul(1000)?.checked_add(frac.parse().ok()?)
}

fn escape(text: &str) -> String {
    text.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
}

fn unescape(text: &str) -> String {
    text.replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&nbsp;", "\u{a0}")
        .replace("&lrm;", "\u{200e}")
        .replace("&rlm;", "\u{200f}")
        .replace("&amp;", "&")
}

/// A `NOTE` value: as it is, or in double quotes when it holds white
/// space or quotes.
fn note_value(v: &str) -> String {
    if v.is_empty() || v.contains(|c: char| c.is_whitespace() || c == '"' || c == '=') {
        format!("\"{}\"", v.replace('\\', "\\\\").replace('"', "\\\""))
    } else {
        v.to_owned()
    }
}

/// `key=value` pairs of a `NOTE inkstead` line.
fn parse_note(text: &str) -> BTreeMap<String, String> {
    let mut out = BTreeMap::new();
    let mut chars = text.chars().peekable();
    loop {
        while chars.peek().is_some_and(|c| c.is_whitespace()) {
            chars.next();
        }
        let mut key = String::new();
        while let Some(&c) = chars.peek() {
            if c == '=' || c.is_whitespace() {
                break;
            }
            key.push(c);
            chars.next();
        }
        if key.is_empty() {
            break;
        }
        if chars.peek() != Some(&'=') {
            continue;
        }
        chars.next();
        let mut value = String::new();
        if chars.peek() == Some(&'"') {
            chars.next();
            while let Some(c) = chars.next() {
                match c {
                    '\\' => {
                        if let Some(n) = chars.next() {
                            value.push(n);
                        }
                    }
                    '"' => break,
                    _ => value.push(c),
                }
            }
        } else {
            while let Some(&c) = chars.peek() {
                if c.is_whitespace() {
                    break;
                }
                value.push(c);
                chars.next();
            }
        }
        out.insert(key, value);
    }
    out
}

/// What [`Transcript::search`] found: `len` words from `word` in `cue`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Match {
    pub cue: usize,
    pub word: usize,
    pub len: usize,
    pub at_ms: u64,
}

/// Export formats (AUD-11 "Export transcript").
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Format {
    /// Paragraphs that start with a time link.
    Markdown,
    Text,
    WebVtt,
    Srt,
}

impl Transcript {
    /// The name shown for a speaker key: the user's name, or "Speaker 2"
    /// for `S2`.
    pub fn speaker_name(&self, key: &str) -> String {
        match self.speakers.get(key) {
            Some(name) if !name.trim().is_empty() => name.clone(),
            _ => match key.strip_prefix('S').and_then(|n| n.parse::<u32>().ok()) {
                Some(n) => format!("Speaker {n}"),
                None => key.to_owned(),
            },
        }
    }

    /// Whether any cue has a speaker label.
    pub fn has_speakers(&self) -> bool {
        self.cues.iter().any(|c| c.speaker.is_some())
    }

    /// The speaker keys in use, in order of first appearance.
    pub fn speaker_keys(&self) -> Vec<String> {
        let mut out: Vec<String> = Vec::new();
        for c in &self.cues {
            if let Some(s) = &c.speaker
                && !out.contains(s)
            {
                out.push(s.clone());
            }
        }
        out
    }

    /// End of the last cue.
    pub fn end_ms(&self) -> u64 {
        self.cues.iter().map(|c| c.end_ms).max().unwrap_or(0)
    }

    /// Words in the whole transcript.
    pub fn word_count(&self) -> usize {
        self.cues.iter().map(|c| c.words.len()).sum()
    }

    /// The plain text: cues joined by spaces, paragraphs by blank lines.
    pub fn plain_text(&self, pause_ms: u64) -> String {
        let mut out = String::new();
        for (i, para) in self.paragraphs(pause_ms).into_iter().enumerate() {
            if i > 0 {
                out.push_str("\n\n");
            }
            let text: Vec<String> = para.iter().map(|&c| self.cues[c].text()).collect();
            out.push_str(&text.join(" "));
        }
        out
    }

    /// Cue indices grouped into paragraphs: a new paragraph after a pause
    /// of at least `pause_ms` or when the speaker changes.
    pub fn paragraphs(&self, pause_ms: u64) -> Vec<Vec<usize>> {
        let mut out: Vec<Vec<usize>> = Vec::new();
        for (i, c) in self.cues.iter().enumerate() {
            let new = match i.checked_sub(1).map(|p| &self.cues[p]) {
                None => true,
                Some(prev) => {
                    c.start_ms.saturating_sub(prev.end_ms) >= pause_ms || c.speaker != prev.speaker
                }
            };
            if new || out.is_empty() {
                out.push(vec![i]);
            } else if let Some(last) = out.last_mut() {
                last.push(i);
            }
        }
        out
    }

    /// Whether cue `i` starts a paragraph.
    pub fn starts_paragraph(&self, i: usize, pause_ms: u64) -> bool {
        match (
            i.checked_sub(1).and_then(|p| self.cues.get(p)),
            self.cues.get(i),
        ) {
            (None, _) => true,
            (Some(prev), Some(c)) => {
                c.start_ms.saturating_sub(prev.end_ms) >= pause_ms || c.speaker != prev.speaker
            }
            (Some(_), None) => false,
        }
    }

    /// The cue and word spoken at `t_ms`: the last word that started at or
    /// before it, in the cue that holds `t_ms` (or the last cue before it).
    pub fn position(&self, t_ms: u64) -> Option<(usize, usize)> {
        let cue = self
            .cues
            .partition_point(|c| c.start_ms <= t_ms)
            .checked_sub(1)?;
        let c = &self.cues[cue];
        let word = c
            .words
            .partition_point(|w| w.at_ms <= t_ms)
            .saturating_sub(1);
        Some((cue, word.min(c.words.len().saturating_sub(1))))
    }

    /// Words whose start lies in `from_ms..=to_ms`, as (cue, word).
    pub fn words_between(&self, from_ms: u64, to_ms: u64) -> Vec<(usize, usize)> {
        let mut out = Vec::new();
        for (ci, c) in self.cues.iter().enumerate() {
            if c.end_ms < from_ms || c.start_ms > to_ms {
                continue;
            }
            for (wi, w) in c.words.iter().enumerate() {
                if w.at_ms >= from_ms && w.at_ms <= to_ms {
                    out.push((ci, wi));
                }
            }
        }
        out
    }

    /// Finds `query` (one or more words) in the transcript. `fold` makes
    /// the text comparable (lower case, no accents); it is applied to both
    /// sides. Punctuation around words is ignored.
    pub fn search(&self, query: &str, fold: &dyn Fn(&str) -> String) -> Vec<Match> {
        let wanted: Vec<String> = query
            .split_whitespace()
            .map(|w| fold(strip_punct(w)))
            .filter(|w| !w.is_empty())
            .collect();
        if wanted.is_empty() {
            return Vec::new();
        }
        let mut out = Vec::new();
        for (ci, c) in self.cues.iter().enumerate() {
            let words: Vec<String> = c.words.iter().map(|w| fold(strip_punct(&w.text))).collect();
            if words.len() < wanted.len() {
                continue;
            }
            for start in 0..=words.len() - wanted.len() {
                let last = wanted.len() - 1;
                let ok = wanted.iter().enumerate().all(|(k, q)| {
                    let w = &words[start + k];
                    // The last query word may be the start of a word.
                    if k == last {
                        w.starts_with(q.as_str())
                    } else {
                        w == q
                    }
                });
                if ok {
                    out.push(Match {
                        cue: ci,
                        word: start,
                        len: wanted.len(),
                        at_ms: c.words[start].at_ms,
                    });
                }
            }
        }
        out
    }

    /// Replaces the text of cue `index` (AUD-11 editing). Words that stay
    /// keep their time and confidence; a new word gets the time of the
    /// word before it (or the cue's start) and full confidence. An empty
    /// text removes the cue. Returns false for an unknown index.
    pub fn edit_cue(&mut self, index: usize, text: &str) -> bool {
        let Some(cue) = self.cues.get_mut(index) else {
            return false;
        };
        let new: Vec<&str> = text.split_whitespace().collect();
        if new.is_empty() {
            self.cues.remove(index);
            return true;
        }
        let old: Vec<&str> = cue.words.iter().map(|w| w.text.as_str()).collect();
        let pairs = align(&old, &new);
        let mut words: Vec<Word> = Vec::with_capacity(new.len());
        for (j, token) in new.iter().enumerate() {
            let word = match pairs[j] {
                Some(i) => {
                    let w = &cue.words[i];
                    Word {
                        text: (*token).to_owned(),
                        at_ms: w.at_ms,
                        conf: if w.text == *token { w.conf } else { 1.0 },
                    }
                }
                None => Word {
                    text: (*token).to_owned(),
                    at_ms: words.last().map_or(cue.start_ms, |w: &Word| w.at_ms),
                    conf: 1.0,
                },
            };
            words.push(word);
        }
        // Times never go back within a cue.
        for k in 1..words.len() {
            if words[k].at_ms < words[k - 1].at_ms {
                words[k].at_ms = words[k - 1].at_ms;
            }
        }
        cue.words = words;
        true
    }

    /// Replaces the whole text (the text of a voice note edited as one).
    /// Words that stay keep their time, confidence and cue; a new word
    /// joins the cue of the word before it. Cues left without words go.
    pub fn edit_all(&mut self, text: &str) {
        let new: Vec<&str> = text.split_whitespace().collect();
        let flat: Vec<(usize, &Word)> = self
            .cues
            .iter()
            .enumerate()
            .flat_map(|(ci, c)| c.words.iter().map(move |w| (ci, w)))
            .collect();
        if new.is_empty() {
            self.cues.clear();
            return;
        }
        if flat.is_empty() {
            // No timings to keep: one cue over the transcript's span.
            let end = self.end_ms();
            self.cues = vec![spread_words(text, 0, end)];
            return;
        }
        let old: Vec<&str> = flat.iter().map(|(_, w)| w.text.as_str()).collect();
        let pairs = align(&old, &new);
        let mut per_cue: Vec<Vec<Word>> = vec![Vec::new(); self.cues.len()];
        let mut cue = flat[0].0;
        let mut last_at = self.cues[cue].start_ms;
        for (j, token) in new.iter().enumerate() {
            let word = match pairs[j] {
                Some(i) => {
                    let (ci, w) = flat[i];
                    cue = ci.max(cue);
                    Word {
                        text: (*token).to_owned(),
                        at_ms: w.at_ms.max(last_at),
                        conf: if w.text == *token { w.conf } else { 1.0 },
                    }
                }
                None => Word {
                    text: (*token).to_owned(),
                    at_ms: last_at,
                    conf: 1.0,
                },
            };
            last_at = word.at_ms;
            per_cue[cue].push(word);
        }
        let mut cues = std::mem::take(&mut self.cues);
        for (c, words) in cues.iter_mut().zip(per_cue) {
            c.words = words;
        }
        cues.retain(|c| !c.words.is_empty());
        self.cues = cues;
    }

    /// Names a speaker; an empty name goes back to "Speaker <n>".
    pub fn rename_speaker(&mut self, key: &str, name: &str) {
        let name = name.trim();
        if name.is_empty() {
            self.speakers.remove(key);
        } else {
            self.speakers.insert(key.to_owned(), name.to_owned());
        }
    }

    /// Gives cue `index` to speaker `key` (a new key makes a new speaker).
    pub fn assign_speaker(&mut self, index: usize, key: &str) -> bool {
        match self.cues.get_mut(index) {
            Some(c) if !key.trim().is_empty() => {
                c.speaker = Some(key.trim().to_owned());
                true
            }
            _ => false,
        }
    }

    /// A key for a new speaker: the next free `S<n>`.
    pub fn new_speaker_key(&self) -> String {
        let used: Vec<u32> = self
            .speaker_keys()
            .iter()
            .chain(self.speakers.keys())
            .filter_map(|k| k.strip_prefix('S').and_then(|n| n.parse().ok()))
            .collect();
        format!("S{}", used.iter().max().map_or(1, |m| m + 1))
    }

    /// Labels the cues from speaker turns (AUD-10): each cue goes to the
    /// speaker that talks most during it; cues under a second go to the
    /// speaker of the cue before. With one speaker no labels are shown.
    /// Keys are numbered by first appearance; names given before are
    /// dropped, since the speakers were recomputed.
    pub fn apply_turns(&mut self, turns: &[Turn]) {
        let mut assigned: Vec<Option<u32>> = Vec::with_capacity(self.cues.len());
        for (i, c) in self.cues.iter().enumerate() {
            let short = c.end_ms.saturating_sub(c.start_ms) < 1000;
            let prev = i.checked_sub(1).and_then(|p| assigned[p]);
            let best = best_turn(turns, c.start_ms, c.end_ms);
            assigned.push(match (short, prev) {
                (true, Some(p)) => Some(p),
                _ => best.or(prev),
            });
        }
        let mut order: Vec<u32> = Vec::new();
        for s in assigned.iter().flatten() {
            if !order.contains(s) {
                order.push(*s);
            }
        }
        self.speakers.clear();
        let labelled = order.len() > 1;
        for (c, s) in self.cues.iter_mut().zip(assigned) {
            c.speaker = match s {
                Some(s) if labelled => order
                    .iter()
                    .position(|o| *o == s)
                    .map(|n| format!("S{}", n + 1)),
                _ => None,
            };
        }
    }

    /// The `.vtt` text. Speaker labels use the names; words carry inline
    /// timestamps.
    pub fn to_vtt(&self) -> String {
        let mut out = String::from("WEBVTT\n\n");
        let m = &self.meta;
        let _ = writeln!(
            out,
            "NOTE inkstead engine={} model={} lang={} created={}\n",
            note_value(&m.engine),
            note_value(&m.model),
            note_value(&m.lang),
            note_value(&m.created)
        );
        for c in &self.cues {
            let _ = writeln!(out, "{} --> {}", vtt_time(c.start_ms), vtt_time(c.end_ms));
            if let Some(s) = &c.speaker {
                let _ = write!(out, "<v {}>", escape(&self.speaker_name(s)));
            }
            for (i, w) in c.words.iter().enumerate() {
                if i > 0 {
                    out.push(' ');
                }
                let _ = write!(out, "<{}>{}", vtt_time(w.at_ms), escape(&w.text));
            }
            out.push_str("\n\n");
        }
        out
    }

    /// Reads a `.vtt`. Speaker names become keys `S1`, `S2`, ... in order
    /// of first appearance unless `names` (key to name, from the JSON next
    /// to it) knows them. Returns `None` when it is not WebVTT.
    pub fn from_vtt(text: &str, names: &BTreeMap<String, String>) -> Option<Self> {
        let text = text.strip_prefix('\u{feff}').unwrap_or(text);
        let text = text.replace("\r\n", "\n").replace('\r', "\n");
        let mut blocks = text.split("\n\n").map(|b| b.trim_matches('\n'));
        let header = blocks.next()?;
        let first = header.lines().next().unwrap_or_default();
        if !(first == "WEBVTT" || first.starts_with("WEBVTT ") || first.starts_with("WEBVTT\t")) {
            return None;
        }
        let mut t = Transcript::default();
        // Name to key, from the JSON first.
        let mut keys: BTreeMap<String, String> =
            names.iter().map(|(k, n)| (n.clone(), k.clone())).collect();
        for (k, n) in names {
            t.speakers.insert(k.clone(), n.clone());
        }
        for block in blocks {
            if block.trim().is_empty() {
                continue;
            }
            if let Some(note) = block.strip_prefix("NOTE") {
                if let Some(rest) = note.trim_start().strip_prefix("inkstead") {
                    let v = parse_note(rest);
                    let get = |k: &str| v.get(k).cloned().unwrap_or_default();
                    t.meta = Meta {
                        engine: get("engine"),
                        model: get("model"),
                        lang: get("lang"),
                        created: get("created"),
                    };
                }
                continue;
            }
            if block.starts_with("STYLE") || block.starts_with("REGION") {
                continue;
            }
            let mut lines = block.lines();
            let mut timing = lines.next()?;
            if !timing.contains("-->") {
                // A cue identifier.
                match lines.next() {
                    Some(l) if l.contains("-->") => timing = l,
                    _ => continue,
                }
            }
            let (a, b) = timing.split_once("-->")?;
            let (Some(start), Some(end)) = (
                parse_vtt_time(a),
                parse_vtt_time(b.split_whitespace().next().unwrap_or("")),
            ) else {
                continue;
            };
            let payload: Vec<&str> = lines.collect();
            let mut cue = parse_payload(&payload.join(" "), start, end);
            if let Some(name) = cue.speaker.take() {
                let key = match keys.get(&name) {
                    Some(k) => k.clone(),
                    None => {
                        let k = t.new_speaker_key_from(&keys);
                        keys.insert(name.clone(), k.clone());
                        if !is_default_name(&name, &k) {
                            t.speakers.insert(k.clone(), name);
                        }
                        k
                    }
                };
                cue.speaker = Some(key);
            }
            t.cues.push(cue);
        }
        Some(t)
    }

    fn new_speaker_key_from(&self, keys: &BTreeMap<String, String>) -> String {
        let max = keys
            .values()
            .chain(self.speakers.keys())
            .filter_map(|k| k.strip_prefix('S').and_then(|n| n.parse::<u32>().ok()))
            .max()
            .unwrap_or(0);
        format!("S{}", max + 1)
    }

    /// The transcript in an export format. `link_path` is the recording's
    /// library path, for the time links of the Markdown form.
    pub fn export(&self, format: Format, link_path: &str, pause_ms: u64) -> String {
        match format {
            Format::WebVtt => self.to_vtt(),
            Format::Srt => {
                let mut out = String::new();
                for (i, c) in self.cues.iter().enumerate() {
                    let _ = writeln!(out, "{}", i + 1);
                    let _ = writeln!(out, "{} --> {}", srt_time(c.start_ms), srt_time(c.end_ms));
                    match &c.speaker {
                        Some(s) => {
                            let _ = writeln!(out, "{}: {}", self.speaker_name(s), c.text());
                        }
                        None => {
                            let _ = writeln!(out, "{}", c.text());
                        }
                    }
                    out.push('\n');
                }
                out
            }
            Format::Text | Format::Markdown => {
                let md = format == Format::Markdown;
                let mut out = String::new();
                for (i, para) in self.paragraphs(pause_ms).into_iter().enumerate() {
                    if i > 0 {
                        out.push_str("\n\n");
                    }
                    let first = &self.cues[para[0]];
                    if md {
                        let _ = write!(
                            out,
                            "[[{}#t={}|{}]] ",
                            link_path,
                            first.start_ms / 1000,
                            clock(first.start_ms)
                        );
                    }
                    if let Some(s) = &first.speaker {
                        if md {
                            let _ = write!(out, "**{}:** ", self.speaker_name(s));
                        } else {
                            let _ = write!(out, "{}: ", self.speaker_name(s));
                        }
                    }
                    let text: Vec<String> = para.iter().map(|&c| self.cues[c].text()).collect();
                    out.push_str(&text.join(" "));
                }
                if !out.is_empty() {
                    out.push('\n');
                }
                out
            }
        }
    }
}

/// "Speaker 2" for `S2`: not worth keeping as a name.
fn is_default_name(name: &str, key: &str) -> bool {
    key.strip_prefix('S')
        .is_some_and(|n| name == format!("Speaker {n}"))
}

/// A stretch of one speaker, from a diarizer (AUD-10).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Turn {
    pub from_ms: u64,
    pub to_ms: u64,
    pub speaker: u32,
}

/// The speaker that talks most in `from..to`; ties go to the lower number.
fn best_turn(turns: &[Turn], from: u64, to: u64) -> Option<u32> {
    let mut totals: BTreeMap<u32, u64> = BTreeMap::new();
    for t in turns {
        let a = t.from_ms.max(from);
        let b = t.to_ms.min(to.max(from + 1));
        if b > a {
            *totals.entry(t.speaker).or_default() += b - a;
        }
    }
    let mut best: Option<(u32, u64)> = None;
    for (s, total) in totals {
        if best.is_none_or(|(_, b)| total > b) {
            best = Some((s, total));
        }
    }
    best.map(|(s, _)| s)
}

fn strip_punct(w: &str) -> &str {
    w.trim_matches(|c: char| !c.is_alphanumeric())
}

/// Which old word each new word continues: a longest common subsequence
/// of the words compared without case and punctuation; between two
/// matches, new words take the old words there in order.
fn align(old: &[&str], new: &[&str]) -> Vec<Option<usize>> {
    let key = |w: &str| strip_punct(w).to_lowercase();
    let a: Vec<String> = old.iter().map(|w| key(w)).collect();
    let b: Vec<String> = new.iter().map(|w| key(w)).collect();
    let (n, m) = (a.len(), b.len());
    // lcs[i][j]: LCS length of a[i..] and b[j..].
    let mut lcs = vec![vec![0u32; m + 1]; n + 1];
    for i in (0..n).rev() {
        for j in (0..m).rev() {
            lcs[i][j] = if a[i] == b[j] {
                lcs[i + 1][j + 1] + 1
            } else {
                lcs[i + 1][j].max(lcs[i][j + 1])
            };
        }
    }
    let mut out = vec![None; m];
    let (mut i, mut j) = (0, 0);
    while i < n && j < m {
        if a[i] == b[j] {
            out[j] = Some(i);
            i += 1;
            j += 1;
        } else if lcs[i + 1][j] >= lcs[i][j + 1] {
            i += 1;
        } else {
            j += 1;
        }
    }
    // Words between two matches continue the old words between them, in
    // order: a word changed in place keeps its time.
    let mut prev_old: isize = -1;
    let mut prev_new: isize = -1;
    let mut k = 0;
    while k <= m {
        let next = if k == m { Some(n) } else { out[k] };
        if let Some(next_old) = next {
            let gap_new = k as isize - prev_new - 1;
            let gap_old = next_old as isize - prev_old - 1;
            if gap_new > 0 && gap_old > 0 {
                for g in 0..gap_new.min(gap_old) {
                    out[(prev_new + 1 + g) as usize] = Some((prev_old + 1 + g) as usize);
                }
            }
            prev_old = next_old as isize;
            prev_new = k as isize;
        }
        k += 1;
    }
    out
}

/// Reads a cue's payload: an optional `<v Name>`, inline timestamps, and
/// text. Other tags are dropped.
fn parse_payload(text: &str, start: u64, end: u64) -> Cue {
    let mut speaker: Option<String> = None;
    let mut words: Vec<Word> = Vec::new();
    let mut at = start;
    let mut word = String::new();
    let mut word_at = at;
    let mut rest = text;
    let flush = |word: &mut String, word_at: u64, words: &mut Vec<Word>| {
        if !word.is_empty() {
            words.push(Word {
                text: unescape(word),
                at_ms: word_at,
                conf: 1.0,
            });
            word.clear();
        }
    };
    while !rest.is_empty() {
        if let Some(after) = rest.strip_prefix('<') {
            let Some(close) = after.find('>') else {
                word.push_str(rest);
                break;
            };
            let tag = &after[..close];
            rest = &after[close + 1..];
            if let Some(t) = parse_vtt_time(tag) {
                at = t.clamp(start, end.max(start));
                if word.is_empty() {
                    word_at = at;
                }
            } else if let Some(v) = tag.strip_prefix('v') {
                // `<v Name>` or `<v.loud Name>`.
                let name = match v.split_once(char::is_whitespace) {
                    Some((_, n)) => n.trim(),
                    None => "",
                };
                if !name.is_empty() && speaker.is_none() {
                    speaker = Some(unescape(name));
                }
            }
            continue;
        }
        let c = rest.chars().next().unwrap_or(' ');
        rest = &rest[c.len_utf8()..];
        if c.is_whitespace() {
            flush(&mut word, word_at, &mut words);
            word_at = at;
        } else {
            if word.is_empty() {
                word_at = at;
            }
            word.push(c);
        }
    }
    flush(&mut word, word_at, &mut words);
    Cue {
        start_ms: start,
        end_ms: end.max(start),
        speaker,
        lang: None,
        approximate: false,
        words,
    }
}

/// Spreads the words of a text evenly over `from..to`, for engines that
/// give no word times. The cue is marked approximate.
pub fn spread_words(text: &str, from: u64, to: u64) -> Cue {
    let tokens: Vec<&str> = text.split_whitespace().collect();
    let span = to.saturating_sub(from);
    let n = tokens.len().max(1) as u64;
    Cue {
        start_ms: from,
        end_ms: to.max(from),
        speaker: None,
        lang: None,
        approximate: true,
        words: tokens
            .iter()
            .enumerate()
            .map(|(i, t)| Word {
                text: (*t).to_owned(),
                at_ms: from + span * i as u64 / n,
                conf: 1.0,
            })
            .collect(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn w(text: &str, at: u64) -> Word {
        Word {
            text: text.into(),
            at_ms: at,
            conf: 0.9,
        }
    }

    fn sample() -> Transcript {
        Transcript {
            meta: Meta {
                engine: "local".into(),
                model: "small-q5_1".into(),
                lang: "auto".into(),
                created: "2026-10-25T10:02:11Z".into(),
            },
            cues: vec![
                Cue {
                    start_ms: 754_120,
                    end_ms: 758_900,
                    speaker: Some("S1".into()),
                    lang: Some("en".into()),
                    approximate: false,
                    words: vec![
                        w("The", 754_120),
                        w("nucleus", 754_300),
                        w("contains", 754_910),
                        w("the", 755_200),
                        w("DNA.", 755_350),
                    ],
                },
                Cue {
                    start_ms: 762_000,
                    end_ms: 765_000,
                    speaker: Some("S2".into()),
                    lang: Some("ar".into()),
                    approximate: false,
                    words: vec![w("نعم", 762_000), w("<yes>", 763_000)],
                },
            ],
            speakers: BTreeMap::from([("S1".to_owned(), "Teacher".to_owned())]),
        }
    }

    #[test]
    fn vtt_round_trips() {
        let t = sample();
        let vtt = t.to_vtt();
        assert!(vtt.starts_with("WEBVTT\n\nNOTE inkstead engine=local model=small-q5_1 lang=auto created=2026-10-25T10:02:11Z\n\n"));
        assert!(vtt.contains(
            "00:12:34.120 --> 00:12:38.900\n<v Teacher><00:12:34.120>The <00:12:34.300>nucleus <00:12:34.910>contains <00:12:35.200>the <00:12:35.350>DNA.\n"
        ));
        assert!(vtt.contains("<v Speaker 2><00:12:42.000>نعم <00:12:43.000>&lt;yes&gt;"));
        let back = Transcript::from_vtt(&vtt, &t.speakers).unwrap();
        assert_eq!(back.meta, t.meta);
        assert_eq!(back.cues.len(), 2);
        assert_eq!(
            back.cues[0].words,
            t.cues[0]
                .words
                .iter()
                .map(|x| Word {
                    conf: 1.0,
                    ..x.clone()
                })
                .collect::<Vec<_>>()
        );
        assert_eq!(back.cues[0].speaker.as_deref(), Some("S1"));
        assert_eq!(back.cues[1].speaker.as_deref(), Some("S2"));
        assert_eq!(back.cues[1].words[1].text, "<yes>");
        assert_eq!(back.speaker_name("S2"), "Speaker 2");
        // Without the JSON, names become keys in order.
        let plain = Transcript::from_vtt(&vtt, &BTreeMap::new()).unwrap();
        assert_eq!(plain.speaker_name("S1"), "Teacher");
        assert_eq!(plain.cues[1].speaker.as_deref(), Some("S2"));
        assert!(!plain.speakers.contains_key("S2"));
        assert_eq!(back.to_vtt(), vtt);
    }

    #[test]
    fn reads_other_vtt() {
        let vtt = "\u{feff}WEBVTT - made elsewhere\r\n\r\nSTYLE\r\n::cue {}\r\n\r\n1\r\n00:01.000 --> 00:04.000 align:start\r\n<v.loud Ann>Hello <c>there</c>\r\nfriend\r\n\r\nNOTE a comment\r\n\r\n00:05.500 --> 00:07.000\r\nBye &amp; thanks\r\n";
        let t = Transcript::from_vtt(vtt, &BTreeMap::new()).unwrap();
        assert_eq!(t.cues.len(), 2);
        assert_eq!(t.cues[0].text(), "Hello there friend");
        assert_eq!(t.cues[0].start_ms, 1000);
        assert_eq!(t.cues[0].words[2].at_ms, 1000);
        assert_eq!(t.speaker_name(t.cues[0].speaker.as_deref().unwrap()), "Ann");
        assert_eq!(t.cues[1].text(), "Bye & thanks");
        assert!(Transcript::from_vtt("hello", &BTreeMap::new()).is_none());
    }

    #[test]
    fn note_values_quote() {
        let mut t = sample();
        t.meta.engine = "api:My \"home\" server".into();
        let vtt = t.to_vtt();
        assert!(vtt.contains("engine=\"api:My \\\"home\\\" server\""));
        let back = Transcript::from_vtt(&vtt, &BTreeMap::new()).unwrap();
        assert_eq!(back.meta.engine, "api:My \"home\" server");
    }

    #[test]
    fn pieces_become_words() {
        let p = |t: &str, f: u64, pr: f32| Piece {
            text: t.into(),
            from_ms: f,
            to_ms: f + 100,
            p: pr,
        };
        let words = words_from_pieces(&[
            p("[_BEG_]", 0, 1.0),
            p(" The", 0, 0.9),
            p(" nucle", 180, 0.8),
            p("us", 300, 0.6),
            p(" DNA", 900, 0.4),
            p(".", 1100, 1.0),
            p("<|endoftext|>", 1200, 1.0),
        ]);
        let texts: Vec<&str> = words.iter().map(|w| w.text.as_str()).collect();
        assert_eq!(texts, ["The", "nucleus", "DNA."]);
        assert_eq!(words[1].at_ms, 180);
        assert_eq!(words[1].conf, 0.7);
        assert_eq!(words[2].conf, 0.7);
        // A first piece without a space still starts a word.
        let first = words_from_pieces(&[p("Hi", 5, 1.0)]);
        assert_eq!(first[0].text, "Hi");
    }

    #[test]
    fn editing_keeps_times() {
        let mut t = sample();
        assert!(t.edit_cue(0, "The nucleus holds all the DNA."));
        let c = &t.cues[0];
        let got: Vec<(&str, u64)> = c.words.iter().map(|w| (w.text.as_str(), w.at_ms)).collect();
        assert_eq!(
            got,
            [
                ("The", 754_120),
                ("nucleus", 754_300),
                ("holds", 754_910),
                ("all", 754_910),
                ("the", 755_200),
                ("DNA.", 755_350)
            ]
        );
        assert_eq!(c.words[0].conf, 0.9);
        assert_eq!(c.words[2].conf, 1.0);
        // A one-word fix in place.
        assert!(t.edit_cue(0, "The nucleus holds all the RNA."));
        assert_eq!(t.cues[0].words[5].at_ms, 755_350);
        assert_eq!(t.cues[0].words[5].text, "RNA.");
        // Case and punctuation do not count as changes.
        assert!(t.edit_cue(0, "the Nucleus holds all the RNA"));
        assert_eq!(t.cues[0].words[1].at_ms, 754_300);
        assert!(t.edit_cue(1, "  "));
        assert_eq!(t.cues.len(), 1);
        assert!(!t.edit_cue(5, "x"));
    }

    #[test]
    fn editing_the_whole_text() {
        let mut t = sample();
        t.edit_all("The nucleus holds the DNA. نعم okay <yes>");
        assert_eq!(t.cues.len(), 2);
        assert_eq!(t.cues[0].text(), "The nucleus holds the DNA.");
        assert_eq!(t.cues[0].words[2].at_ms, 754_910);
        assert_eq!(t.cues[1].text(), "نعم okay <yes>");
        assert_eq!(t.cues[1].words[1].at_ms, 762_000);
        t.edit_all("only this");
        assert_eq!(t.cues.len(), 1);
        t.edit_all("");
        assert!(t.cues.is_empty());
        t.edit_all("fresh words");
        assert_eq!(t.cues[0].text(), "fresh words");
        assert!(t.cues[0].approximate);
    }

    #[test]
    fn search_and_position() {
        let t = sample();
        let fold = |s: &str| s.to_lowercase();
        let m = t.search("the dna", &fold);
        assert_eq!(
            m,
            vec![Match {
                cue: 0,
                word: 3,
                len: 2,
                at_ms: 755_200
            }]
        );
        assert_eq!(t.search("nucl", &fold).len(), 1);
        assert!(t.search("  ", &fold).is_empty());
        assert_eq!(t.position(754_500), Some((0, 1)));
        assert_eq!(t.position(760_000), Some((0, 4)));
        assert_eq!(t.position(763_500), Some((1, 1)));
        assert_eq!(t.position(10), None);
        assert_eq!(t.words_between(754_300, 755_000), vec![(0, 1), (0, 2)]);
    }

    #[test]
    fn speakers_from_turns() {
        let mut t = sample();
        t.cues.push(Cue {
            start_ms: 765_100,
            end_ms: 765_600,
            speaker: None,
            lang: None,
            approximate: false,
            words: vec![w("ok", 765_100)],
        });
        let turns = [
            Turn {
                from_ms: 750_000,
                to_ms: 760_000,
                speaker: 7,
            },
            Turn {
                from_ms: 760_000,
                to_ms: 770_000,
                speaker: 3,
            },
        ];
        t.apply_turns(&turns);
        let keys: Vec<Option<&str>> = t.cues.iter().map(|c| c.speaker.as_deref()).collect();
        assert_eq!(keys, [Some("S1"), Some("S2"), Some("S2")]);
        assert!(t.speakers.is_empty());
        t.rename_speaker("S2", " Student ");
        assert_eq!(t.speaker_name("S2"), "Student");
        assert_eq!(t.new_speaker_key(), "S3");
        assert!(t.assign_speaker(0, "S2"));
        // One speaker: no labels.
        t.apply_turns(&[Turn {
            from_ms: 0,
            to_ms: 900_000,
            speaker: 1,
        }]);
        assert!(!t.has_speakers());
    }

    #[test]
    fn exports() {
        let t = sample();
        let md = t.export(Format::Markdown, "Biology.ink/audio/r_X.m4a", 2000);
        assert_eq!(
            md,
            "[[Biology.ink/audio/r_X.m4a#t=754|12:34]] **Teacher:** The nucleus contains the DNA.\n\n[[Biology.ink/audio/r_X.m4a#t=762|12:42]] **Speaker 2:** نعم <yes>\n"
        );
        let txt = t.export(Format::Text, "", 2000);
        assert!(txt.starts_with("Teacher: The nucleus"));
        let srt = t.export(Format::Srt, "", 2000);
        assert!(srt.starts_with(
            "1\n00:12:34,120 --> 00:12:38,900\nTeacher: The nucleus contains the DNA.\n\n2\n"
        ));
        assert_eq!(t.paragraphs(2000), vec![vec![0], vec![1]]);
        assert_eq!(
            t.plain_text(2000),
            "The nucleus contains the DNA.\n\nنعم <yes>"
        );
        assert_eq!(clock(3_723_000), "1:02:03");
        assert_eq!(parse_vtt_time("01:02.500"), Some(62_500));
        assert_eq!(parse_vtt_time("1:02:03.004"), Some(3_723_004));
        assert_eq!(parse_vtt_time("00:61.000"), None);
    }

    #[test]
    fn spread() {
        let c = spread_words("a b c d", 1000, 2000);
        let at: Vec<u64> = c.words.iter().map(|w| w.at_ms).collect();
        assert_eq!(at, [1000, 1250, 1500, 1750]);
        assert!(c.approximate);
    }
}
