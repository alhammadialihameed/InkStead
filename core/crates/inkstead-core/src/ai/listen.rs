// SPDX-License-Identifier: GPL-3.0-or-later

//! Listen to a note (AUD-26): what the platform's own voices read. The
//! core turns a note, a view or a summary into a script of utterances, one
//! per paragraph, heading or list item, each with its language, so the app
//! picks a voice per language and reads it with the player of AUD-05.
//! Maths is read as words from the LaTeX the recognizer made ("x
//! squared").
//!
//! With AI features on (switch "listen"), "Listen as a conversation" first
//! has the model write a short dialogue between two people about the note,
//! read with two voices.
//!
//! "Save as recording" keeps the spoken version as a normal recording
//! (AUD-06) with `spoken: true`; the app synthesizes it to AAC with its own
//! voices (`AVSpeechSynthesizer.write`, `TextToSpeech.synthesizeToFile`,
//! Core Speech Kit) and hands the file over.
//!
//! Privacy: the voices are the device's own and work offline; reading
//! aloud sends nothing anywhere. The conversation is written by the engine
//! chosen for it, the local model by default (AUD-20 consent otherwise).

use serde::{Deserialize, Serialize};

use super::config::Feature;
use super::model::AiError;
use super::plan::{Outcome, Plan, SummaryTarget, Task};
use super::{Assistant, summary};
use crate::error::Result;
use crate::ids::NotebookId;
use crate::library::Library;

/// One piece the voice reads.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Utterance {
    pub text: String,
    /// `ar`, `nl` or `en`: the language guessed from the letters and
    /// words, to pick the voice. Empty when unsure: use the note's.
    pub lang: String,
    /// 0 or 1: the voice in a conversation; 0 when reading.
    pub speaker: u8,
    /// A heading: a short pause after it.
    pub heading: bool,
}

fn is_arabic(c: char) -> bool {
    matches!(c, '\u{0600}'..='\u{06FF}' | '\u{0750}'..='\u{077F}' | '\u{08A0}'..='\u{08FF}' | '\u{FB50}'..='\u{FDFF}' | '\u{FE70}'..='\u{FEFF}')
}

/// The language of a piece of text, as far as the letters and the most
/// common words tell: Arabic letters, else Dutch or English words.
pub fn guess_lang(text: &str) -> String {
    let letters = text.chars().filter(|c| c.is_alphabetic()).count();
    if letters == 0 {
        return String::new();
    }
    let arabic = text.chars().filter(|c| is_arabic(*c)).count();
    if arabic * 2 > letters {
        return "ar".into();
    }
    let lower = format!(" {} ", crate::text::fold(text));
    let count = |words: &[&str]| {
        words
            .iter()
            .filter(|w| lower.contains(&format!(" {w} ")))
            .count()
    };
    let nl = count(&[
        "de", "het", "een", "en", "van", "is", "niet", "dat", "voor", "met", "zijn", "op", "ook",
        "wordt",
    ]);
    let en = count(&[
        "the", "a", "and", "of", "is", "not", "that", "for", "with", "are", "on", "also", "to",
        "in",
    ]);
    if nl > en {
        "nl".into()
    } else if en > nl || en > 0 {
        "en".into()
    } else {
        String::new()
    }
}

struct MathWords {
    squared: &'static str,
    cubed: &'static str,
    power: &'static str,
    over: &'static str,
    root: &'static str,
    times: &'static str,
    plus: &'static str,
    minus: &'static str,
    equals: &'static str,
    less: &'static str,
    greater: &'static str,
    less_eq: &'static str,
    greater_eq: &'static str,
    sub: &'static str,
    sum: &'static str,
    integral: &'static str,
    infinity: &'static str,
    not_equal: &'static str,
    approx: &'static str,
    open: &'static str,
}

fn math_words(lang: &str) -> MathWords {
    match lang {
        "nl" => MathWords {
            squared: "kwadraat",
            cubed: "tot de derde",
            power: "tot de macht",
            over: "gedeeld door",
            root: "de wortel van",
            times: "keer",
            plus: "plus",
            minus: "min",
            equals: "is gelijk aan",
            less: "is kleiner dan",
            greater: "is groter dan",
            less_eq: "is kleiner dan of gelijk aan",
            greater_eq: "is groter dan of gelijk aan",
            sub: "index",
            sum: "de som van",
            integral: "de integraal van",
            infinity: "oneindig",
            not_equal: "is niet gelijk aan",
            approx: "is ongeveer",
            open: "haakje",
        },
        "ar" => MathWords {
            squared: "تربيع",
            cubed: "تكعيب",
            power: "أس",
            over: "على",
            root: "الجذر التربيعي لـ",
            times: "ضرب",
            plus: "زائد",
            minus: "ناقص",
            equals: "يساوي",
            less: "أصغر من",
            greater: "أكبر من",
            less_eq: "أصغر من أو يساوي",
            greater_eq: "أكبر من أو يساوي",
            sub: "دليل",
            sum: "مجموع",
            integral: "تكامل",
            infinity: "ما لا نهاية",
            not_equal: "لا يساوي",
            approx: "يساوي تقريباً",
            open: "قوس",
        },
        _ => MathWords {
            squared: "squared",
            cubed: "cubed",
            power: "to the power of",
            over: "over",
            root: "the square root of",
            times: "times",
            plus: "plus",
            minus: "minus",
            equals: "equals",
            less: "is less than",
            greater: "is greater than",
            less_eq: "is less than or equal to",
            greater_eq: "is greater than or equal to",
            sub: "sub",
            sum: "the sum of",
            integral: "the integral of",
            infinity: "infinity",
            not_equal: "is not equal to",
            approx: "is about",
            open: "bracket",
        },
    }
}

const GREEK: &[(&str, &str)] = &[
    ("alpha", "alpha"),
    ("beta", "beta"),
    ("gamma", "gamma"),
    ("delta", "delta"),
    ("Delta", "delta"),
    ("epsilon", "epsilon"),
    ("theta", "theta"),
    ("lambda", "lambda"),
    ("mu", "mu"),
    ("pi", "pi"),
    ("rho", "rho"),
    ("sigma", "sigma"),
    ("Sigma", "sigma"),
    ("tau", "tau"),
    ("phi", "phi"),
    ("omega", "omega"),
    ("Omega", "omega"),
];

/// The group after `\frac`, `^`, `_` or `\sqrt`: `{…}` or one character.
fn group(chars: &[char], i: &mut usize) -> String {
    while *i < chars.len() && chars[*i] == ' ' {
        *i += 1;
    }
    if *i >= chars.len() {
        return String::new();
    }
    if chars[*i] == '{' {
        let mut depth = 0;
        let start = *i + 1;
        while *i < chars.len() {
            match chars[*i] {
                '{' => depth += 1,
                '}' => {
                    depth -= 1;
                    if depth == 0 {
                        let s: String = chars[start..*i].iter().collect();
                        *i += 1;
                        return s;
                    }
                }
                _ => {}
            }
            *i += 1;
        }
        chars[start..].iter().collect()
    } else if chars[*i] == '\\' {
        let start = *i;
        *i += 1;
        while *i < chars.len() && chars[*i].is_ascii_alphabetic() {
            *i += 1;
        }
        chars[start..*i].iter().collect()
    } else {
        *i += 1;
        chars[*i - 1].to_string()
    }
}

/// LaTeX read as words: `x^2 + \frac{a}{b}` → "x squared plus a over b".
pub fn latex_words(latex: &str, lang: &str) -> String {
    let w = math_words(lang);
    let chars: Vec<char> = latex.chars().collect();
    let mut out: Vec<String> = Vec::new();
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        match c {
            ' ' | '{' | '}' => i += 1,
            '^' => {
                i += 1;
                let g = group(&chars, &mut i);
                match g.trim() {
                    "2" => out.push(w.squared.into()),
                    "3" => out.push(w.cubed.into()),
                    other => {
                        out.push(w.power.into());
                        out.push(latex_words(other, lang));
                    }
                }
            }
            '_' => {
                i += 1;
                let g = group(&chars, &mut i);
                out.push(w.sub.into());
                out.push(latex_words(&g, lang));
            }
            '+' => {
                out.push(w.plus.into());
                i += 1;
            }
            '-' => {
                out.push(w.minus.into());
                i += 1;
            }
            '=' => {
                out.push(w.equals.into());
                i += 1;
            }
            '<' => {
                out.push(w.less.into());
                i += 1;
            }
            '>' => {
                out.push(w.greater.into());
                i += 1;
            }
            '*' => {
                out.push(w.times.into());
                i += 1;
            }
            '/' => {
                out.push(w.over.into());
                i += 1;
            }
            '(' | '[' => {
                out.push(w.open.into());
                i += 1;
            }
            ')' | ']' => i += 1,
            '\\' => {
                let start = i + 1;
                i += 1;
                while i < chars.len() && chars[i].is_ascii_alphabetic() {
                    i += 1;
                }
                let name: String = chars[start..i].iter().collect();
                match name.as_str() {
                    "frac" | "dfrac" | "tfrac" => {
                        let a = group(&chars, &mut i);
                        let b = group(&chars, &mut i);
                        out.push(latex_words(&a, lang));
                        out.push(w.over.into());
                        out.push(latex_words(&b, lang));
                    }
                    "sqrt" => {
                        let a = group(&chars, &mut i);
                        out.push(w.root.into());
                        out.push(latex_words(&a, lang));
                    }
                    "cdot" | "times" => out.push(w.times.into()),
                    "div" => out.push(w.over.into()),
                    "le" | "leq" => out.push(w.less_eq.into()),
                    "ge" | "geq" => out.push(w.greater_eq.into()),
                    "ne" | "neq" => out.push(w.not_equal.into()),
                    "approx" => out.push(w.approx.into()),
                    "sum" => out.push(w.sum.into()),
                    "int" => out.push(w.integral.into()),
                    "infty" => out.push(w.infinity.into()),
                    "pm" => out.push(format!("{} {}", w.plus, w.minus)),
                    "left" | "right" | "," | ";" | "quad" | "qquad" | "text" | "mathrm" => {}
                    other => {
                        if let Some((_, g)) = GREEK.iter().find(|(n, _)| *n == other) {
                            out.push((*g).to_owned());
                        } else if !other.is_empty() {
                            out.push(other.to_owned());
                        } else {
                            // `\,`, `\;` and other spacing.
                            i += 1;
                        }
                    }
                }
            }
            _ => {
                let start = i;
                while i < chars.len()
                    && (chars[i].is_alphanumeric() || chars[i] == '.' || chars[i] == ',')
                    && !"^_".contains(chars[i])
                {
                    i += 1;
                }
                if i == start {
                    i += 1;
                } else {
                    out.push(chars[start..i].iter().collect());
                }
            }
        }
    }
    out.retain(|s| !s.trim().is_empty());
    out.join(" ")
}

/// The math in a line read as words: `$…$` and `\(…\)`.
fn speak_math(line: &str, lang: &str) -> String {
    let mut out = String::new();
    let mut rest = line;
    loop {
        let dollar = rest.find('$');
        let paren = rest.find("\\(");
        let (start, open, close) = match (dollar, paren) {
            (Some(d), Some(p)) if p < d => (p, 2, "\\)"),
            (Some(d), _) => (d, 1, "$"),
            (None, Some(p)) => (p, 2, "\\)"),
            (None, None) => break,
        };
        let after = &rest[start + open..];
        let Some(end) = after.find(close) else { break };
        out.push_str(&rest[..start]);
        out.push_str(&latex_words(&after[..end], lang));
        rest = &after[end + close.len()..];
    }
    out.push_str(rest);
    out
}

/// Markdown inline syntax dropped: emphasis, code marks, links (their
/// text), wikilinks (their alias or name), pictures, footnote marks, tags'
/// `#`, highlights.
fn plain_inline(line: &str) -> String {
    let mut s = line.to_owned();
    // Pictures go entirely.
    while let Some(i) = s.find("![") {
        let Some(j) = s[i..].find(')').or_else(|| s[i..].find("]]")) else {
            break;
        };
        let end = i + j + if s[i + j..].starts_with("]]") { 2 } else { 1 };
        s.replace_range(i..end, "");
    }
    // [[target|alias]] → alias, [[target]] → target's name.
    while let Some(i) = s.find("[[") {
        let Some(j) = s[i..].find("]]") else { break };
        let inner = s[i + 2..i + j].to_owned();
        let shown = inner
            .split_once('|')
            .map(|(_, a)| a.to_owned())
            .unwrap_or_else(|| {
                let t = inner.split('#').next().unwrap_or(&inner);
                t.rsplit('/').next().unwrap_or(t).to_owned()
            });
        s.replace_range(i..i + j + 2, &shown);
    }
    // [text](url) → text.
    while let Some(i) = s.find("](") {
        let Some(open) = s[..i].rfind('[') else { break };
        let Some(close) = s[i..].find(')') else { break };
        let text = s[open + 1..i].to_owned();
        s.replace_range(open..i + close + 1, &text);
    }
    // Footnote marks [^1].
    while let Some(i) = s.find("[^") {
        let Some(j) = s[i..].find(']') else { break };
        s.replace_range(i..i + j + 1, "");
    }
    for mark in ["**", "__", "~~", "==", "`"] {
        s = s.replace(mark, "");
    }
    // Single * or _ around words.
    let s: String = s
        .split(' ')
        .map(|w| w.trim_matches(|c| c == '*' || c == '_'))
        .collect::<Vec<_>>()
        .join(" ");
    s.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// The script a voice reads for a Markdown text: front matter, comments,
/// code blocks and tables' rules left out, maths as words.
pub fn script(markdown: &str, note_lang: &str) -> Vec<Utterance> {
    let mut out: Vec<Utterance> = Vec::new();
    let mut para = String::new();
    let mut lines = markdown.lines().peekable();
    // Front matter.
    if lines.peek().map(|l| l.trim_end()) == Some("---") {
        lines.next();
        for l in lines.by_ref() {
            if matches!(l.trim_end(), "---" | "...") {
                break;
            }
        }
    }
    let push = |out: &mut Vec<Utterance>, text: &str, heading: bool| {
        let lang_guess = guess_lang(text);
        let lang = if lang_guess.is_empty() {
            note_lang.to_owned()
        } else {
            lang_guess
        };
        let spoken = plain_inline(&speak_math(text, &lang));
        if spoken.chars().any(char::is_alphanumeric) {
            out.push(Utterance {
                text: spoken,
                lang,
                speaker: 0,
                heading,
            });
        }
    };
    let mut fence: Option<String> = None;
    let mut math_block: Option<String> = None;
    let mut comment = false;
    for line in lines {
        let t = line.trim();
        if let Some(f) = &fence {
            if t.starts_with(f.as_str()) {
                fence = None;
            }
            continue;
        }
        if let Some(m) = &mut math_block {
            if t.ends_with("$$") {
                m.push(' ');
                m.push_str(t.trim_end_matches("$$"));
                let text = format!("${}$", m.trim());
                math_block = None;
                push(&mut out, &text, false);
            } else {
                m.push(' ');
                m.push_str(t);
            }
            continue;
        }
        if comment {
            if t.contains("-->") || t.contains("%%") {
                comment = false;
            }
            continue;
        }
        if t.starts_with("<!--") && !t.contains("-->") || t == "%%" {
            comment = true;
            continue;
        }
        if t.starts_with("<!--") || (t.starts_with("%%") && t.ends_with("%%")) {
            continue;
        }
        let flush = |para: &mut String, out: &mut Vec<Utterance>| {
            if !para.trim().is_empty() {
                let p = std::mem::take(para);
                push(out, p.trim(), false);
            }
            para.clear();
        };
        if t.starts_with("```") || t.starts_with("~~~") {
            flush(&mut para, &mut out);
            fence = Some(t[..3].to_owned());
            continue;
        }
        if let Some(rest) = t.strip_prefix("$$") {
            flush(&mut para, &mut out);
            if rest.ends_with("$$") && rest.len() > 2 {
                push(
                    &mut out,
                    &format!("${}$", rest.trim_end_matches("$$")),
                    false,
                );
            } else {
                math_block = Some(rest.to_owned());
            }
            continue;
        }
        if t.is_empty() {
            flush(&mut para, &mut out);
            continue;
        }
        if t.starts_with('#') && t.trim_start_matches('#').starts_with(' ') {
            flush(&mut para, &mut out);
            push(&mut out, t.trim_start_matches('#').trim(), true);
            continue;
        }
        if t.starts_with('|') {
            flush(&mut para, &mut out);
            let cells: Vec<&str> = t
                .trim_matches('|')
                .split('|')
                .map(str::trim)
                .filter(|c| !c.is_empty())
                .collect();
            if cells
                .iter()
                .all(|c| c.chars().all(|ch| matches!(ch, '-' | ':')))
            {
                continue;
            }
            push(&mut out, &cells.join(", "), false);
            continue;
        }
        let item = t
            .strip_prefix("- [ ] ")
            .or_else(|| t.strip_prefix("- [x] "))
            .or_else(|| t.strip_prefix("- "))
            .or_else(|| t.strip_prefix("* "))
            .or_else(|| t.strip_prefix("+ "))
            .or_else(|| {
                let digits = t.chars().take_while(char::is_ascii_digit).count();
                (digits > 0 && t[digits..].starts_with(". ")).then(|| &t[digits + 2..])
            });
        if let Some(item) = item {
            flush(&mut para, &mut out);
            push(&mut out, item, false);
            continue;
        }
        let t = t.trim_start_matches('>').trim();
        if !para.is_empty() {
            para.push(' ');
        }
        para.push_str(t);
    }
    if !para.trim().is_empty() {
        push(&mut out, para.trim(), false);
    }
    out
}

/// The language most of a script is in, for the note's voice.
pub fn main_lang(script: &[Utterance]) -> String {
    let mut counts: std::collections::BTreeMap<&str, usize> = Default::default();
    for u in script {
        *counts.entry(u.lang.as_str()).or_default() += u.text.chars().count();
    }
    counts
        .into_iter()
        .filter(|(l, _)| !l.is_empty())
        .max_by_key(|(_, n)| *n)
        .map(|(l, _)| l.to_owned())
        .unwrap_or_default()
}

/// A voice the platform has.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Voice {
    pub id: String,
    /// BCP 47: `nl-NL`, `ar-SA`, `en-GB`.
    pub lang: String,
    /// Higher is better (enhanced, premium, network-free).
    pub quality: u32,
}

/// The voice for `lang`: the chosen one if it is still there, else the
/// best for the language, preferring the system's region. `None` when no
/// voice is installed for it: say so and link to the system's voice
/// settings.
pub fn pick_voice(
    lang: &str,
    voices: &[Voice],
    chosen: Option<&str>,
    region: &str,
) -> Option<String> {
    let base = |l: &str| l.split(['-', '_']).next().unwrap_or("").to_lowercase();
    let want = base(lang);
    if want.is_empty() {
        return None;
    }
    if let Some(id) = chosen
        && voices.iter().any(|v| v.id == id && base(&v.lang) == want)
    {
        return Some(id.to_owned());
    }
    voices
        .iter()
        .filter(|v| base(&v.lang) == want)
        .max_by_key(|v| {
            let same_region =
                v.lang.to_lowercase().ends_with(&region.to_lowercase()) && !region.is_empty();
            (same_region, v.quality)
        })
        .map(|v| v.id.clone())
}

/// Two different voices for a conversation in `lang`, when there are two.
pub fn conversation_voices(lang: &str, voices: &[Voice], region: &str) -> Option<(String, String)> {
    let first = pick_voice(lang, voices, None, region)?;
    let rest: Vec<Voice> = voices.iter().filter(|v| v.id != first).cloned().collect();
    let second = pick_voice(lang, &rest, None, region).unwrap_or_else(|| first.clone());
    Some((first, second))
}

/// Voice and speed per language, a device setting (`listen.json` in the
/// app's data, never synced).
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ListenSettings {
    /// Language (`nl`) to voice id.
    #[serde(default)]
    pub voices: std::collections::BTreeMap<String, String>,
    /// Language to speed, 0.5 to 2.0; the system default when missing.
    #[serde(default)]
    pub speeds: std::collections::BTreeMap<String, f32>,
}

pub fn dialogue_prompt(language: &str) -> String {
    format!(
        "You turn the user's notes into a short, friendly conversation between two people, Sam and Noor, who go over the notes together to remember them. Use only the numbered passages you are given and keep every fact as it is. Write about 12 to 20 turns. Each turn is one line starting with \"A: \" for Sam or \"B: \" for Noor. Do not cite passage numbers and write nothing else. {}",
        summary::language_instruction(language)
    )
}

/// The script of a written conversation: `A:` lines for the first voice,
/// `B:` lines for the second.
pub fn dialogue_script(text: &str, note_lang: &str) -> Vec<Utterance> {
    let mut out = Vec::new();
    for line in text.lines().map(str::trim) {
        let (speaker, said) = if let Some(s) = line.strip_prefix("A:") {
            (0, s)
        } else if let Some(s) = line.strip_prefix("B:") {
            (1, s)
        } else {
            continue;
        };
        let said = plain_inline(said.trim());
        if said.is_empty() {
            continue;
        }
        let g = guess_lang(&said);
        out.push(Utterance {
            lang: if g.is_empty() {
                note_lang.to_owned()
            } else {
                g
            },
            text: said,
            speaker,
            heading: false,
        });
    }
    out
}

impl Assistant {
    /// "Listen as a conversation": step one; run it, then read
    /// [`dialogue_script`] of the answer with two voices.
    pub fn prepare_listen_conversation(
        &self,
        path: &str,
        key: Option<String>,
    ) -> Result<Plan, AiError> {
        let target = SummaryTarget::Item {
            path: path.to_owned(),
            pages: None,
        };
        let mut plan = self.prepare_summary_as(Feature::Listen, &target, None, key)?;
        plan.notices
            .retain(|n| !matches!(n, super::plan::Notice::InParts(_)));
        plan.task = Task::Dialogue {
            language: self.settings().summary_language.clone(),
        };
        Ok(plan)
    }

    /// The script of a conversation's answer.
    pub fn conversation_script(&self, outcome: &Outcome, note_lang: &str) -> Vec<Utterance> {
        dialogue_script(&outcome.text, note_lang)
    }

    /// What "Listen" reads for the item at `path`: a Markdown note's text,
    /// or the recognized text of a notebook or PDF.
    pub fn listen_script(&self, path: &str) -> Result<Vec<Utterance>, AiError> {
        let rel = crate::paths::normalize(path)?;
        if rel.ends_with(".md") {
            let text = std::fs::read_to_string(crate::paths::fs_path(self.lib.root(), &rel))
                .map_err(|e| AiError::Library(e.to_string()))?;
            let s = script(&text, "");
            let lang = main_lang(&s);
            return Ok(s
                .into_iter()
                .map(|mut u| {
                    if u.lang.is_empty() {
                        u.lang = lang.clone();
                    }
                    u
                })
                .collect());
        }
        let item = self.lib.item(&rel)?;
        let item = super::sources::ItemRef {
            path: item.path,
            kind: item.kind,
        };
        let sources = self
            .sources
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        let segs = super::sources::gather(&self.lib, &sources, &item)?;
        let text = segs
            .iter()
            .map(|s| s.text.as_str())
            .collect::<Vec<_>>()
            .join("\n\n");
        Ok(script(&text, ""))
    }
}

impl Library {
    fn listen_file(&self) -> Option<std::path::PathBuf> {
        self.data_dir().map(|d| d.join("listen.json"))
    }

    pub fn listen_settings(&self) -> ListenSettings {
        self.listen_file()
            .and_then(|f| std::fs::read(f).ok())
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or_default()
    }

    pub fn set_listen_settings(&self, settings: &ListenSettings) -> Result<()> {
        let Some(file) = self.listen_file() else {
            return Err(crate::error::Error::InvalidArgument(
                "this library keeps no device data".into(),
            ));
        };
        let mut s = settings.clone();
        for v in s.speeds.values_mut() {
            *v = if v.is_finite() {
                v.clamp(0.5, 2.0)
            } else {
                1.0
            };
        }
        if let Some(dir) = file.parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        let bytes = serde_json::to_vec_pretty(&s)
            .map_err(|e| crate::error::Error::InvalidArgument(e.to_string()))?;
        crate::util::write_atomic(&file, &bytes)
    }

    /// "Save as recording": adds the spoken version (an M4A or ADTS AAC
    /// file the app synthesized) to the notebook as a normal recording
    /// with `spoken: true`.
    pub fn import_spoken_recording(
        &self,
        notebook: &NotebookId,
        file: &std::path::Path,
        title: &str,
    ) -> Result<crate::audio::Recording> {
        self.track_import("spoken_recording", || {
            self.import_spoken_recording_inner(notebook, file, title)
        })
    }

    fn import_spoken_recording_inner(
        &self,
        notebook: &NotebookId,
        file: &std::path::Path,
        title: &str,
    ) -> Result<crate::audio::Recording> {
        // Kept as M4A (Q-AUD-1), also when the app made ADTS.
        let m4a = spoken_m4a(file)?;
        let dir = tempfile_dir()?;
        let tmp = dir.join("spoken.m4a");
        crate::util::write_atomic(&tmp, &m4a)?;
        let result = self.import_recording(notebook, &tmp, title);
        let _ = std::fs::remove_dir_all(&dir);
        let mut r = result?;
        r.source = Some("spoken".into());
        r.original_name = None;
        r.extra
            .insert("spoken".into(), serde_json::Value::Bool(true));
        self.save_recording(notebook, &r)?;
        Ok(r)
    }

    /// "Save as recording" for a Markdown note: the spoken version as
    /// `<Note> (spoken).m4a` in the note's `_media/` folder, embedded at the
    /// end of the note like a recording moved there (AUD-07). Returns the
    /// audio file's path.
    pub fn save_spoken_for_note(&self, note: &str, file: &std::path::Path) -> Result<String> {
        let rel = crate::paths::normalize(note)?;
        if !rel.ends_with(".md") {
            return Err(crate::error::Error::InvalidArgument(
                "a spoken version is kept with a Markdown note".into(),
            ));
        }
        let m4a = spoken_m4a(file)?;
        let parent = crate::paths::parent(&rel).to_owned();
        let media = crate::paths::join(&parent, crate::study::ink::MEDIA_DIR);
        if self.item(&media).is_err() {
            self.create_folder(&parent, crate::study::ink::MEDIA_DIR)?;
        }
        let stem = crate::paths::name(&rel).trim_end_matches(".md").to_owned();
        let mut name = format!("{stem} (spoken).m4a");
        let mut n = 2;
        while self.item(&crate::paths::join(&media, &name)).is_ok() {
            name = format!("{stem} (spoken {n}).m4a");
            n += 1;
        }
        let item = self.import_bytes(&name, &m4a, &media)?;
        let embed = format!("![[{}]]", item.path);
        self.edit_text(&rel, |t| {
            let mut out = t.trim_end().to_owned();
            if !out.is_empty() {
                out.push_str("\n\n");
            }
            out.push_str(&embed);
            out.push('\n');
            Some(out)
        })?;
        Ok(item.path)
    }
}

/// The spoken version as M4A: an M4A (AAC-LC) as it is, an ADTS stream
/// put in an M4A.
fn spoken_m4a(file: &std::path::Path) -> Result<Vec<u8>> {
    let bytes = std::fs::read(file).map_err(|e| crate::error::Error::Io {
        path: file.to_owned(),
        source: e,
    })?;
    if crate::audio::adts::looks_like_adts(&bytes) {
        return crate::audio::mp4::mux(&bytes, 64_000);
    }
    let info = crate::audio::mp4::probe(&bytes)?;
    if info.object_type != 2 {
        return Err(crate::error::Error::InvalidArgument(
            "the spoken version must be AAC-LC".into(),
        ));
    }
    Ok(bytes)
}

fn tempfile_dir() -> Result<std::path::PathBuf> {
    let dir = std::env::temp_dir().join(format!("inkstead-spoken-{}", ulid::Ulid::generate()));
    std::fs::create_dir_all(&dir).map_err(|e| crate::error::Error::Io {
        path: dir.clone(),
        source: e,
    })?;
    Ok(dir)
}
