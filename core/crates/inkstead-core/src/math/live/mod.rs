// SPDX-License-Identifier: GPL-3.0-or-later

//! Live math on the page (AUD-21): a page that calculates like a
//! spreadsheet, in handwriting.
//!
//! The recognized lines of a page (its `.text.json`, corrections applied)
//! are read in reading order. A line `S = 1600` declares a variable, a
//! line ending in `=` gets its answer written after the `=`, and a line
//! `e = S / t =` does both. Formulas may use variables from anywhere on
//! the page; the order of evaluation follows the dependencies, as in a
//! spreadsheet. Each page keeps its own variables (Q-AUD-12).
//!
//! Answers are computed, never stored in the strokes: every device works
//! them out again from the recognized lines. The apps draw the answers
//! and highlights from a [`LivePage`]; [`diff`] tells them what changed
//! for the flash and the toast ("p changed, 3 answers updated").

mod page;

#[cfg(test)]
mod tests;

use std::collections::{BTreeMap, BTreeSet, HashMap};

pub use page::{
    EditorState, KEY, LiveMathMode, LiveUpdate, answers_svg, read_page_lines, with_overlay,
};

use super::parse::parse_equation_known;
use super::{Expr, MathError, MathSettings, format_number, to_display, to_latex};
use crate::recognize::files::TextFile;

/// The answer shown for a name that is missing (or for a line that
/// cannot be read).
pub const MISSING: &str = "?";
/// The answer shown for lines that depend on each other.
pub const LOOP: &str = "Loop";
/// The answer shown for a division by zero or a value outside the domain.
pub const UNDEFINED: &str = "Undefined";

/// One recognized word of a line: its text, box (pt) and strokes.
#[derive(Clone, Debug, PartialEq)]
pub struct LineWord {
    pub text: String,
    pub bbox: [f64; 4],
    pub strokes: Vec<String>,
}

/// One recognized line of a page, in reading order.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct PageLine {
    /// The words, left to right: formulas always read left to right, also
    /// in an Arabic notebook.
    pub words: Vec<LineWord>,
}

impl PageLine {
    /// A line of typed text without a position (tests, typed input).
    pub fn plain(text: &str) -> Self {
        PageLine {
            words: vec![LineWord {
                text: text.to_owned(),
                bbox: [0.0; 4],
                strokes: Vec::new(),
            }],
        }
    }

    /// The words joined by spaces.
    pub fn text(&self) -> String {
        let parts: Vec<&str> = self.words.iter().map(|w| w.text.as_str()).collect();
        parts.join(" ")
    }

    /// The box around every word.
    pub fn bbox(&self) -> [f64; 4] {
        let mut out: Option<[f64; 4]> = None;
        for w in &self.words {
            out = Some(match out {
                None => w.bbox,
                Some(b) => [
                    b[0].min(w.bbox[0]),
                    b[1].min(w.bbox[1]),
                    b[2].max(w.bbox[2]),
                    b[3].max(w.bbox[3]),
                ],
            });
        }
        out.unwrap_or([0.0; 4])
    }

    /// Every stroke of the line, sorted.
    pub fn strokes(&self) -> Vec<String> {
        let set: BTreeSet<&String> = self.words.iter().flat_map(|w| &w.strokes).collect();
        set.into_iter().cloned().collect()
    }

    /// Where the characters `from..to` of [`PageLine::text`] are: a box
    /// estimated from their place in their words, and the strokes of those
    /// words.
    pub fn span(&self, from: usize, to: usize) -> Span {
        let mut bbox: Option<[f64; 4]> = None;
        let mut strokes = BTreeSet::new();
        let mut at = 0;
        for w in &self.words {
            let len = w.text.chars().count();
            let (start, end) = (at, at + len);
            at = end + 1;
            if end <= from || start >= to || len == 0 {
                continue;
            }
            let width = w.bbox[2] - w.bbox[0];
            let x =
                |i: usize| w.bbox[0] + width * (i.clamp(start, end) - start) as f64 / len as f64;
            let part = [x(from), w.bbox[1], x(to), w.bbox[3]];
            bbox = Some(match bbox {
                None => part,
                Some(b) => [
                    b[0].min(part[0]),
                    b[1].min(part[1]),
                    b[2].max(part[2]),
                    b[3].max(part[3]),
                ],
            });
            strokes.extend(w.strokes.iter().cloned());
        }
        Span {
            bbox: bbox.unwrap_or([0.0; 4]),
            strokes: strokes.into_iter().collect(),
        }
    }
}

/// Lines of a page's recognized text, corrections applied, in reading
/// order; the words of each line left to right.
pub fn lines_from_text(file: &TextFile) -> Vec<PageLine> {
    let mut file = file.clone();
    file.apply_fixes();
    let mut order: Vec<u32> = Vec::new();
    let mut by_line: HashMap<u32, Vec<LineWord>> = HashMap::new();
    for w in &file.words {
        if !by_line.contains_key(&w.line) {
            order.push(w.line);
        }
        by_line.entry(w.line).or_default().push(LineWord {
            text: w.text.clone(),
            bbox: w.bbox,
            strokes: w.strokes.clone(),
        });
    }
    order
        .into_iter()
        .flat_map(|l| {
            let mut words = by_line.remove(&l).unwrap_or_default();
            words.sort_by(|a, b| a.bbox[0].total_cmp(&b.bbox[0]));
            split_sums(words)
        })
        .collect()
}

/// The recognizer gives everything on one baseline as one line, so sums
/// written side by side (`6+6=   1+1=`) arrive together and read as
/// nothing (#172). A line that is not a formula as a whole is split after
/// each word that ends in `=`; a line that reads as one (`S = 1600`,
/// `x = 2 + 3 =`) stays whole.
fn split_sums(words: Vec<LineWord>) -> Vec<PageLine> {
    let whole = PageLine { words };
    let text = whole.text();
    if !text.contains(['=', '＝']) || classify(0, &text).is_some() {
        return vec![whole];
    }
    let mut out = Vec::new();
    let mut current = Vec::new();
    for w in whole.words {
        let ends = w.text.trim_end().ends_with(['=', '＝']);
        current.push(w);
        if ends {
            out.push(PageLine {
                words: std::mem::take(&mut current),
            });
        }
    }
    if !current.is_empty() {
        out.push(PageLine { words: current });
    }
    // Only sums: prose with two `=` (`a = b = c`) stays one line, as before.
    let sums = out
        .iter()
        .filter(|l| l.text().trim_end().ends_with(['=', '＝']));
    if out.len() < 2 || !sums.clone().all(|l| looks_like_value(&l.text())) {
        let words = out.into_iter().flat_map(|l| l.words).collect();
        return vec![PageLine { words }];
    }
    out
}

/// A dot between two digits in handwriting, in a language that writes a
/// decimal comma, is the raised times dot (`2·2`), which the text
/// recognizer reads as a full stop (#172). Typed text keeps its point.
fn handwritten_text(line: &PageLine, settings: &MathSettings) -> String {
    let text = line.text();
    if !settings.decimal_comma() || line.words.iter().all(|w| w.strokes.is_empty()) {
        return text;
    }
    let chars: Vec<char> = text.chars().collect();
    chars
        .iter()
        .enumerate()
        .map(|(i, &c)| {
            let digit =
                |j: Option<usize>| j.and_then(|j| chars.get(j)).is_some_and(|d| is_digit(*d));
            if c == '.' && digit(i.checked_sub(1)) && digit(Some(i + 1)) {
                '·'
            } else {
                c
            }
        })
        .collect()
}

/// A part of a line on the page: where to draw a highlight.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Span {
    /// `[x0, y0, x1, y1]` in pt.
    pub bbox: [f64; 4],
    /// The strokes it was written with, sorted.
    pub strokes: Vec<String>,
}

/// How a line came out.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum LiveStatus {
    #[default]
    Ok,
    /// A name it uses is not declared on the page ("?").
    Missing,
    /// It depends on itself through other lines ("Loop").
    Loop,
    /// Division by zero or outside the domain ("Undefined").
    Undefined,
    /// It cannot be read as a formula ("?").
    Syntax,
}

impl LiveStatus {
    /// `ok`, `missing`, `loop`, `undefined` or `syntax`.
    pub fn code(self) -> &'static str {
        match self {
            LiveStatus::Ok => "ok",
            LiveStatus::Missing => "missing",
            LiveStatus::Loop => "loop",
            LiveStatus::Undefined => "undefined",
            LiveStatus::Syntax => "syntax",
        }
    }

    fn marker(self) -> &'static str {
        match self {
            LiveStatus::Ok => "",
            LiveStatus::Missing | LiveStatus::Syntax => MISSING,
            LiveStatus::Loop => LOOP,
            LiveStatus::Undefined => UNDEFINED,
        }
    }
}

/// One math line of the page, ready to draw.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct LiveLine {
    /// Index of the line among the page's recognized lines.
    pub line: usize,
    /// The line as read.
    pub text: String,
    pub bbox: [f64; 4],
    pub strokes: Vec<String>,
    /// The variable the line declares (`S = 1600`, `e = S / t =`).
    pub name: Option<String>,
    /// Where the declared name is written, for its highlight.
    pub name_span: Option<Span>,
    /// The line ends in `=`: the answer is written after it.
    pub shows_answer: bool,
    pub status: LiveStatus,
    pub value: Option<f64>,
    /// What to write after the `=`: the value (AUD-18's decimals and
    /// separator), or `?`, `Loop` or `Undefined`. Empty for a declaration
    /// that worked.
    pub answer: String,
    /// Where the answer starts, `[x, y]` in pt: right of the line, at its
    /// top. The line's height is the answer's height.
    pub answer_at: [f64; 2],
    /// The names it needs that the page does not declare, sorted.
    pub missing: Vec<String>,
    /// The lines that depend on each other, for "Loop".
    pub loop_lines: Vec<usize>,
    /// Other lines that declare the same name. Both are marked; the lowest
    /// on the page wins.
    pub duplicates: Vec<usize>,
    /// False for a declaration that a lower one of the same name replaces.
    pub active: bool,
    /// The names it uses, sorted.
    pub uses: Vec<String>,
    /// The line as LaTeX.
    pub latex: String,
    /// The line with the values filled in (`e = 1600/(3 × 2²)`).
    pub filled: String,
    /// Why it cannot be read, for [`LiveStatus::Syntax`] (English).
    pub detail: String,
}

/// A declared variable and its value.
#[derive(Clone, Debug, PartialEq)]
pub struct LiveVariable {
    pub name: String,
    /// The line that declares it (the lowest one).
    pub line: usize,
    pub value: Option<f64>,
}

/// The live math of a page.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct LivePage {
    /// The math lines, in reading order. Other lines are left out.
    pub lines: Vec<LiveLine>,
    /// The variable table, by name.
    pub variables: Vec<LiveVariable>,
}

impl LivePage {
    pub fn line(&self, line: usize) -> Option<&LiveLine> {
        self.lines.iter().find(|l| l.line == line)
    }

    pub fn variable(&self, name: &str) -> Option<&LiveVariable> {
        self.variables.iter().find(|v| v.name == name)
    }

    /// The answers the apps write, with errors.
    pub fn answers(&self) -> impl Iterator<Item = &LiveLine> {
        self.lines.iter().filter(|l| !l.answer.is_empty())
    }
}

/// What changed between two readings of a page, for the flash and the
/// toast.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct LiveChange {
    /// Names whose declaration changed, appeared or went away, sorted.
    pub changed: Vec<String>,
    /// Lines (by [`LiveLine::line`]) whose answer changed.
    pub updated: Vec<usize>,
}

impl LiveChange {
    pub fn is_empty(&self) -> bool {
        self.changed.is_empty() && self.updated.is_empty()
    }
}

fn is_digit(c: char) -> bool {
    c.is_ascii_digit()
        || ('\u{0660}'..='\u{0669}').contains(&c)
        || ('\u{06F0}'..='\u{06F9}').contains(&c)
}

fn is_name_letter(c: char) -> bool {
    c.is_ascii_alphabetic() || super::greek_name(c).is_some()
}

/// Reads a variable name: letters or a word, then an optional subscript
/// (`t_1`, `t_{12}`, `t₁`, `t1`). Function names and `pi` are not names.
pub fn read_name(src: &str) -> Option<String> {
    let chars: Vec<char> = src.trim().chars().collect();
    let mut i = 0;
    let mut base = String::new();
    while let Some(&c) = chars.get(i) {
        if c.is_ascii_alphabetic() {
            base.push(c);
        } else if let Some(g) = super::greek_name(c) {
            base.push_str(g);
        } else {
            break;
        }
        i += 1;
    }
    if base.is_empty() || base == "pi" || super::Func::NAMES.iter().any(|(n, _)| *n == base) {
        return None;
    }
    let rest = &chars[i..];
    let sub: String = match rest {
        [] => String::new(),
        ['_', '{', inner @ .., '}'] => inner.iter().collect(),
        ['_', sub @ ..] if !sub.is_empty() => sub.iter().collect(),
        _ if rest.iter().all(|c| ('\u{2080}'..='\u{2089}').contains(c)) => rest
            .iter()
            .filter_map(|c| char::from_digit(*c as u32 - 0x2080, 10))
            .collect(),
        _ if rest.iter().all(char::is_ascii_digit) => rest.iter().collect(),
        _ => return None,
    };
    if !sub.chars().all(char::is_alphanumeric) {
        return None;
    }
    Some(if sub.is_empty() {
        base
    } else {
        format!("{base}_{sub}")
    })
}

/// `1600 mm` is 1600: units after a number are out of scope for 1.0 and
/// ignored. Letters that are declared names stay (`2 n²`).
fn strip_unit<'a>(src: &'a str, names: &BTreeSet<String>) -> &'a str {
    let s = src.trim();
    let mut end = 0;
    let mut seen_digit = false;
    for (i, c) in s.char_indices() {
        let sign = i == 0 && matches!(c, '-' | '−' | '+');
        if is_digit(c) {
            seen_digit = true;
        } else if !(sign || matches!(c, '.' | ',' | '\u{066B}' | '\u{066C}')) {
            break;
        }
        end = i + c.len_utf8();
    }
    let rest = s[end..].trim();
    if !seen_digit || rest.is_empty() {
        return s;
    }
    let unit_like = rest.chars().all(|c| {
        is_name_letter(c)
            || c.is_whitespace()
            || matches!(c, '°' | '%' | '/' | '²' | '³' | '\'' | '"' | '·')
    });
    if !unit_like || rest.starts_with('/') {
        return s;
    }
    let all_names = rest
        .split(|c: char| !is_name_letter(c))
        .filter(|w| !w.is_empty())
        .all(|w| names.contains(w));
    if all_names && rest.chars().any(is_name_letter) {
        return s;
    }
    s[..end].trim()
}

/// A line that takes part in live math, before evaluation.
struct Candidate {
    line: usize,
    text: String,
    name: Option<String>,
    /// Char range of the name in the line text.
    name_chars: Option<(usize, usize)>,
    expr: String,
    shows_answer: bool,
}

/// Splits a line around its `=` signs and sorts out what it is.
fn classify(line: usize, text: &str) -> Option<Candidate> {
    let chars: Vec<char> = text.chars().collect();
    let eqs: Vec<usize> = chars
        .iter()
        .enumerate()
        .filter(|(_, c)| matches!(c, '=' | '＝'))
        .map(|(i, _)| i)
        .collect();
    if eqs.is_empty() || eqs.len() > 2 {
        return None;
    }
    let part = |from: usize, to: usize| -> String { chars[from..to].iter().collect() };
    let mut bounds = vec![0];
    for e in &eqs {
        bounds.push(*e);
        bounds.push(e + 1);
    }
    bounds.push(chars.len());
    let parts: Vec<String> = bounds.chunks(2).map(|b| part(b[0], b[1])).collect();
    let blank = |s: &str| s.trim().is_empty();
    let first = &parts[0];
    let name = read_name(first);
    let name_chars = name.as_ref().map(|_| {
        let lead = first.chars().take_while(|c| c.is_whitespace()).count();
        let len = first.trim().chars().count();
        (lead, lead + len)
    });
    let number = |s: &str| {
        let t = s.trim();
        !t.is_empty()
            && t.chars()
                .all(|c| is_digit(c) || matches!(c, '.' | ',' | '-' | '−' | '\u{066B}'))
    };
    let (name, name_chars, expr, shows_answer) = match parts.as_slice() {
        // `3/4 + 2^5 =` or `S =`
        [e, end] if blank(end) && !blank(e) => (None, None, e.clone(), true),
        // `S = 1600`
        [_, e] if name.is_some() && !blank(e) => (name, name_chars, e.clone(), false),
        // `e = S / t =`
        [_, e, end] if name.is_some() && !blank(e) && blank(end) => {
            (name, name_chars, e.clone(), true)
        }
        // `x = 2 + 3 = 5`: an answer kept as ink.
        [_, e, kept] if name.is_some() && !blank(e) && number(kept) => {
            (name, name_chars, e.clone(), false)
        }
        _ => return None,
    };
    Some(Candidate {
        line,
        text: text.to_owned(),
        name,
        name_chars,
        expr,
        shows_answer,
    })
}

/// Whether a declaration's right side looks like math, so a line of prose
/// with an `=` (`Mood = good`) is left alone.
fn looks_like_value(expr: &str) -> bool {
    expr.chars()
        .any(|c| is_digit(c) || "+-−×÷*/^√()²³·".contains(c))
}

/// The outcome of evaluating a name or a line.
#[derive(Clone, Debug, Default)]
struct Outcome {
    status: LiveStatus,
    value: Option<f64>,
    missing: BTreeSet<String>,
    loop_lines: BTreeSet<usize>,
    detail: String,
}

impl Outcome {
    fn worse(&self, other: &Outcome) -> bool {
        fn rank(s: LiveStatus) -> u8 {
            match s {
                LiveStatus::Ok => 0,
                LiveStatus::Undefined => 1,
                LiveStatus::Syntax => 2,
                LiveStatus::Missing => 3,
                LiveStatus::Loop => 4,
            }
        }
        rank(self.status) > rank(other.status)
    }
}

struct Parsed {
    cand: Candidate,
    expr: Result<Expr, MathError>,
    /// Names used that are declared.
    deps: BTreeSet<String>,
    /// Names used that are not.
    missing: BTreeSet<String>,
}

/// Works out the live math of a page from its recognized lines.
pub fn compute(lines: &[PageLine], settings: &MathSettings) -> LivePage {
    let texts: Vec<String> = lines
        .iter()
        .map(|l| handwritten_text(l, settings))
        .collect();
    let mut cands: Vec<Candidate> = texts
        .iter()
        .enumerate()
        .filter_map(|(i, t)| classify(i, t))
        .collect();

    // Declarations without digits or signs count only when they refer to
    // other declared names (`x = y`), so prose stays prose.
    let candidate_names: BTreeSet<String> = cands.iter().filter_map(|c| c.name.clone()).collect();
    let comma = settings.decimal_comma();
    cands.retain(|c| {
        if c.shows_answer || looks_like_value(&c.expr) {
            return true;
        }
        match parse_equation_known(&c.expr, comma, &candidate_names) {
            Ok(eq) => {
                let vars = eq.lhs.variables();
                !vars.is_empty() && vars.iter().all(|v| candidate_names.contains(v))
            }
            Err(_) => false,
        }
    });
    let names: BTreeSet<String> = cands.iter().filter_map(|c| c.name.clone()).collect();

    let parsed: Vec<Parsed> = cands
        .into_iter()
        .map(|cand| {
            let src = if cand.shows_answer {
                cand.expr.trim()
            } else {
                strip_unit(&cand.expr, &names)
            };
            let expr = match parse_equation_known(src, comma, &names) {
                Ok(eq) if eq.rhs.is_none() && !eq.trailing_equals => Ok(eq.lhs),
                Ok(_) => Err(MathError::Syntax("Only one = can be used here".into())),
                Err(e) => Err(e),
            };
            let (deps, mut missing) = match &expr {
                Ok(e) => e.variables().into_iter().partition(|v| names.contains(v)),
                Err(_) => (BTreeSet::new(), BTreeSet::new()),
            };
            // `Total =` with no `Total` on the page: the word is missing,
            // not its letters.
            if !missing.is_empty()
                && let Some(word) = read_name(src)
                && !names.contains(&word)
                && word.chars().count() > 1
            {
                missing = BTreeSet::from([word]);
            }
            Parsed {
                cand,
                expr,
                deps,
                missing,
            }
        })
        .collect();

    // The lowest declaration of a name wins.
    let mut winner: BTreeMap<String, usize> = BTreeMap::new();
    let mut declared_at: BTreeMap<String, Vec<usize>> = BTreeMap::new();
    for (i, p) in parsed.iter().enumerate() {
        if let Some(n) = &p.cand.name {
            winner.insert(n.clone(), i);
            declared_at.entry(n.clone()).or_default().push(p.cand.line);
        }
    }

    let outcomes = evaluate_names(&parsed, &winner, settings);

    let mut out = LivePage::default();
    for (i, p) in parsed.iter().enumerate() {
        let active = p
            .cand
            .name
            .as_ref()
            .is_none_or(|n| winner.get(n) == Some(&i));
        let outcome = match &p.cand.name {
            Some(n) if active => outcomes.get(n).cloned().unwrap_or_default(),
            _ => evaluate_line(p, &outcomes, settings),
        };
        out.lines.push(live_line(
            &lines[p.cand.line],
            p,
            outcome,
            active,
            &declared_at,
            &outcomes,
            settings,
        ));
    }
    for (name, &i) in &winner {
        out.variables.push(LiveVariable {
            name: name.clone(),
            line: parsed[i].cand.line,
            value: outcomes.get(name).and_then(|o| o.value),
        });
    }
    out
}

/// Evaluates every declared name in dependency order: strongly connected
/// groups of names are loops; the rest follows from its dependencies.
fn evaluate_names(
    parsed: &[Parsed],
    winner: &BTreeMap<String, usize>,
    settings: &MathSettings,
) -> HashMap<String, Outcome> {
    let names: Vec<&String> = winner.keys().collect();
    let index: HashMap<&str, usize> = names
        .iter()
        .enumerate()
        .map(|(i, n)| (n.as_str(), i))
        .collect();
    let edges: Vec<Vec<usize>> = names
        .iter()
        .map(|n| {
            parsed[winner[*n]]
                .deps
                .iter()
                .filter_map(|d| index.get(d.as_str()).copied())
                .collect()
        })
        .collect();
    let mut outcomes: HashMap<String, Outcome> = HashMap::new();
    // Tarjan's algorithm yields each group after the groups it depends on.
    for group in strongly_connected(&edges) {
        let looped = group.len() > 1 || edges[group[0]].contains(&group[0]);
        if looped {
            let lines: BTreeSet<usize> = group
                .iter()
                .map(|&g| parsed[winner[names[g]]].cand.line)
                .collect();
            for &g in &group {
                outcomes.insert(
                    names[g].clone(),
                    Outcome {
                        status: LiveStatus::Loop,
                        loop_lines: lines.clone(),
                        ..Outcome::default()
                    },
                );
            }
            continue;
        }
        let n = names[group[0]];
        let o = evaluate_line(&parsed[winner[n]], &outcomes, settings);
        outcomes.insert(n.clone(), o);
    }
    outcomes
}

/// Evaluates one line with the outcomes of the names it uses.
fn evaluate_line(
    p: &Parsed,
    outcomes: &HashMap<String, Outcome>,
    settings: &MathSettings,
) -> Outcome {
    let expr = match &p.expr {
        Ok(e) => e,
        Err(e) => {
            return Outcome {
                status: LiveStatus::Syntax,
                detail: e.to_string(),
                ..Outcome::default()
            };
        }
    };
    let mut out = Outcome {
        missing: p.missing.clone(),
        ..Outcome::default()
    };
    if !out.missing.is_empty() {
        out.status = LiveStatus::Missing;
    }
    for d in &p.deps {
        let Some(o) = outcomes.get(d) else { continue };
        out.missing.extend(o.missing.iter().cloned());
        if o.worse(&out) {
            out.status = o.status;
            out.loop_lines = o.loop_lines.clone();
            out.detail = o.detail.clone();
        }
    }
    if out.status != LiveStatus::Ok {
        return out;
    }
    let lookup = |name: &str| outcomes.get(name).and_then(|o| o.value);
    match expr.eval(&lookup, settings.degrees) {
        Ok(v) if v.is_finite() => out.value = Some(v),
        Ok(_) => out.status = LiveStatus::Undefined,
        Err(MathError::Unknowns(v)) => {
            out.status = LiveStatus::Missing;
            out.missing.extend(v);
        }
        Err(e) => {
            out.status = LiveStatus::Syntax;
            out.detail = e.to_string();
        }
    }
    out
}

/// Tarjan's strongly connected components, dependencies first.
fn strongly_connected(edges: &[Vec<usize>]) -> Vec<Vec<usize>> {
    struct State<'a> {
        edges: &'a [Vec<usize>],
        index: Vec<Option<usize>>,
        low: Vec<usize>,
        on_stack: Vec<bool>,
        stack: Vec<usize>,
        next: usize,
        out: Vec<Vec<usize>>,
    }
    fn visit(s: &mut State, v: usize) {
        s.index[v] = Some(s.next);
        s.low[v] = s.next;
        s.next += 1;
        s.stack.push(v);
        s.on_stack[v] = true;
        for i in 0..s.edges[v].len() {
            let w = s.edges[v][i];
            match s.index[w] {
                None => {
                    visit(s, w);
                    s.low[v] = s.low[v].min(s.low[w]);
                }
                Some(iw) if s.on_stack[w] => s.low[v] = s.low[v].min(iw),
                Some(_) => {}
            }
        }
        if Some(s.low[v]) == s.index[v] {
            let mut group = Vec::new();
            while let Some(w) = s.stack.pop() {
                s.on_stack[w] = false;
                group.push(w);
                if w == v {
                    break;
                }
            }
            group.sort_unstable();
            s.out.push(group);
        }
    }
    let n = edges.len();
    let mut s = State {
        edges,
        index: vec![None; n],
        low: vec![0; n],
        on_stack: vec![false; n],
        stack: Vec::new(),
        next: 0,
        out: Vec::new(),
    };
    for v in 0..n {
        if s.index[v].is_none() {
            visit(&mut s, v);
        }
    }
    s.out
}

/// The expression with the known values in place of their names, each
/// rounded to the decimals shown.
fn fill_values(e: &Expr, values: &dyn Fn(&str) -> Option<f64>, decimals: u32) -> Expr {
    let f = |x: &Expr| Box::new(fill_values(x, values, decimals));
    match e {
        Expr::Var(n) => match values(n) {
            Some(v) => {
                let scale = 10f64.powi(decimals.min(15) as i32);
                let r = (v * scale).round() / scale;
                Expr::Num(if r == 0.0 { 0.0 } else { r })
            }
            None => e.clone(),
        },
        Expr::Num(_) | Expr::Const(_) => e.clone(),
        Expr::Neg(a) => Expr::Neg(f(a)),
        Expr::Add(a, b) => Expr::Add(f(a), f(b)),
        Expr::Sub(a, b) => Expr::Sub(f(a), f(b)),
        Expr::Mul(a, b) => Expr::Mul(f(a), f(b)),
        Expr::Times(a, b) => Expr::Times(f(a), f(b)),
        Expr::Div(a, b) => Expr::Div(f(a), f(b)),
        Expr::Pow(a, b) => Expr::Pow(f(a), f(b)),
        Expr::Func(func, args) => Expr::Func(
            *func,
            args.iter()
                .map(|a| fill_values(a, values, decimals))
                .collect(),
        ),
    }
}

fn live_line(
    page_line: &PageLine,
    p: &Parsed,
    outcome: Outcome,
    active: bool,
    declared_at: &BTreeMap<String, Vec<usize>>,
    outcomes: &HashMap<String, Outcome>,
    settings: &MathSettings,
) -> LiveLine {
    let bbox = page_line.bbox();
    let height = bbox[3] - bbox[1];
    let answer = match outcome.status {
        LiveStatus::Ok if p.cand.shows_answer => outcome
            .value
            .map(|v| format_number(v, settings))
            .unwrap_or_default(),
        LiveStatus::Ok => String::new(),
        s => s.marker().to_owned(),
    };
    let duplicates: Vec<usize> = p
        .cand
        .name
        .as_ref()
        .and_then(|n| declared_at.get(n))
        .map(|lines| {
            lines
                .iter()
                .copied()
                .filter(|l| *l != p.cand.line)
                .collect()
        })
        .unwrap_or_default();
    let (latex, filled, uses) = match &p.expr {
        Ok(e) => {
            let lookup = |n: &str| outcomes.get(n).and_then(|o| o.value);
            let mut filled = to_display(&fill_values(e, &lookup, settings.decimals));
            if settings.separator != '.' {
                filled = filled.replace('.', &settings.separator.to_string());
            }
            let mut latex = to_latex(e);
            if let Some(n) = &p.cand.name {
                latex = format!("{}={latex}", super::var_latex(n));
                filled = format!("{} = {filled}", super::var_plain(n));
            }
            if p.cand.shows_answer {
                latex.push('=');
                filled.push_str(" =");
            }
            let mut uses = e.variables();
            uses.extend(p.missing.iter().cloned());
            (latex, filled, uses.into_iter().collect())
        }
        Err(_) => (String::new(), String::new(), Vec::new()),
    };
    LiveLine {
        line: p.cand.line,
        text: p.cand.text.clone(),
        bbox,
        strokes: page_line.strokes(),
        name: p.cand.name.clone(),
        name_span: p.cand.name_chars.map(|(a, b)| page_line.span(a, b)),
        shows_answer: p.cand.shows_answer,
        status: outcome.status,
        value: outcome.value,
        answer,
        answer_at: [bbox[2] + height * 0.25, bbox[1]],
        missing: outcome.missing.into_iter().collect(),
        loop_lines: outcome.loop_lines.into_iter().collect(),
        duplicates,
        active,
        uses,
        latex,
        filled,
        detail: outcome.detail,
    }
}

/// A key for a line that survives other lines being added above it: its
/// strokes, or its text for typed lines.
fn line_key(l: &LiveLine) -> String {
    if l.strokes.is_empty() {
        format!("text:{}", l.text)
    } else {
        l.strokes.join(",")
    }
}

/// What changed from `old` to `new`: the names whose declaration changed
/// (written anew, corrected, added or removed) and the answers that
/// changed with them.
pub fn diff(old: &LivePage, new: &LivePage) -> LiveChange {
    let decl = |p: &LivePage| -> BTreeMap<String, (String, Option<f64>)> {
        p.lines
            .iter()
            .filter(|l| l.active)
            .filter_map(|l| {
                let n = l.name.clone()?;
                let rhs = l
                    .latex
                    .split_once('=')
                    .map(|(_, r)| r.trim_end_matches('=').to_owned());
                Some((n, (rhs.unwrap_or_default(), l.value)))
            })
            .collect()
    };
    let (a, b) = (decl(old), decl(new));
    let mut changed: BTreeSet<String> = BTreeSet::new();
    for (n, (rhs, _)) in &b {
        match a.get(n) {
            Some((old_rhs, _)) if old_rhs == rhs => {}
            _ => {
                changed.insert(n.clone());
            }
        }
    }
    for n in a.keys() {
        if !b.contains_key(n) {
            changed.insert(n.clone());
        }
    }
    let before: HashMap<String, &LiveLine> = old.lines.iter().map(|l| (line_key(l), l)).collect();
    let mut updated = Vec::new();
    for l in &new.lines {
        if let Some(o) = before.get(&line_key(l))
            && l.shows_answer
            && o.answer != l.answer
        {
            updated.push(l.line);
        }
    }
    LiveChange {
        changed: changed.into_iter().collect(),
        updated,
    }
}
