// SPDX-License-Identifier: GPL-3.0-or-later

//! Flashcards in Markdown (LRN-03), in the syntax of the Obsidian Spaced
//! Repetition plugin: `Question::Answer`, `Question:::Answer` (both ways),
//! multi-line cards split by a `?` or `??` line, and cloze cards with
//! `==gaps==`, `{{gaps}}` or Anki's `{{c1::gap::hint}}`.
//!
//! A note holds cards only when it carries the deck tag (`#flashcards` by
//! default), in its front matter or in its text. Code, front matter and
//! headings never hold cards.

use std::collections::HashMap;
use std::ops::Range;

use super::sr::{self, SrSchedule};

/// How a card block is written.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CardForm {
    /// `Question::Answer`.
    Inline,
    /// `Question:::Answer`: two cards.
    InlineBoth,
    /// Question lines, a `?` line, answer lines.
    Multi,
    /// As [`CardForm::Multi`] with `??`: two cards.
    MultiBoth,
    /// A sentence with gaps: one card per gap (or per Anki number).
    Cloze,
    /// An image with an `inkstead-occlusion` block (LRN-07): one card per
    /// mask group.
    Occlusion,
}

impl CardForm {
    pub fn as_str(self) -> &'static str {
        match self {
            CardForm::Inline => "inline",
            CardForm::InlineBoth => "inline-both",
            CardForm::Multi => "multi",
            CardForm::MultiBoth => "multi-both",
            CardForm::Cloze => "cloze",
            CardForm::Occlusion => "occlusion",
        }
    }
}

/// Something about a card the editor shows in the margin.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CardWarning {
    /// No answer: shown, not scheduled.
    NoAnswer,
    /// The same question and answer earlier in the same deck.
    Duplicate,
}

/// A gap of a cloze card.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ClozeGap {
    /// Byte range of the whole gap (with its markers) in the card text.
    pub range: Range<usize>,
    /// The hidden text.
    pub answer: String,
    /// Anki's hint (`{{c1::answer::hint}}`), if any.
    pub hint: Option<String>,
    /// Gaps with the same group are one card. Anki's number, or the gap's
    /// position (from 1) for other forms.
    pub group: u32,
}

/// A card block as written in a note. Two-way and cloze blocks give more
/// than one card to review ([`ParsedBlock::sides`]).
#[derive(Clone, Debug, PartialEq)]
pub struct ParsedBlock {
    pub form: CardForm,
    /// The front, as Markdown. For a cloze card, the whole text.
    pub question: String,
    /// The back, as Markdown. Empty for a cloze card.
    pub answer: String,
    /// The deck, as a path below the deck tag (`biology/cell`).
    pub deck: String,
    /// First and last line of the block (from 0), the schedule comment
    /// excluded.
    pub lines: Range<u32>,
    /// Byte range of the block in the file, the schedule comment excluded.
    pub range: Range<usize>,
    /// The `<!--SR:…-->` schedule, one entry per side in order.
    pub schedule: Vec<SrSchedule>,
    /// Byte range of the schedule comment, when there is one.
    pub schedule_range: Option<Range<usize>>,
    /// True when the comment sits at the end of the card's last line
    /// rather than on its own line.
    pub schedule_inline: bool,
    pub gaps: Vec<ClozeGap>,
    /// The shapes of an occlusion card (LRN-07).
    pub masks: Vec<OcclusionMask>,
    /// The link target of a card made from handwriting, from its last
    /// line `[[Biology.ink#page=p-…|Source: …]]` (LRN-06), which is left
    /// out of the answer.
    pub source: Option<String>,
    /// `hide-all-guess-one` or `hide-one-guess-one` for occlusion cards.
    pub mode: String,
    pub warning: Option<CardWarning>,
}

/// A shape over an image of an occlusion card, in coordinates relative to
/// the image (0 to 1), so it scales with the image (LRN-07).
#[derive(Clone, Debug, PartialEq)]
pub struct OcclusionMask {
    /// Shapes with the same id are one card.
    pub id: u32,
    /// `rect` or `path`.
    pub shape: String,
    /// For `rect`: `[x, y, width, height]`.
    pub rect: [f64; 4],
    /// For `path`: `M0.40 0.70 L0.52 0.71 L0.50 0.80 Z`.
    pub d: String,
    pub label: Option<String>,
}

/// Info string of the code block that holds an occlusion card's shapes.
pub const OCCLUSION_FENCE: &str = "inkstead-occlusion";

/// The two modes of an occlusion card.
pub const HIDE_ALL: &str = "hide-all-guess-one";
pub const HIDE_ONE: &str = "hide-one-guess-one";

impl ParsedBlock {
    /// Number of cards the block gives: 2 for two-way cards, one per gap
    /// group for cloze cards, 0 without an answer.
    pub fn sides(&self) -> u32 {
        if self.warning == Some(CardWarning::NoAnswer) {
            return 0;
        }
        match self.form {
            CardForm::InlineBoth | CardForm::MultiBoth => 2,
            CardForm::Cloze | CardForm::Occlusion => self.groups().len() as u32,
            CardForm::Inline | CardForm::Multi => 1,
        }
    }

    /// The cloze groups in order of first appearance; for occlusion cards
    /// the mask ids in order.
    pub fn groups(&self) -> Vec<u32> {
        if self.form == CardForm::Occlusion {
            let mut ids: Vec<u32> = self.masks.iter().map(|m| m.id).collect();
            ids.sort_unstable();
            ids.dedup();
            return ids;
        }
        let mut out: Vec<u32> = Vec::new();
        for g in &self.gaps {
            if !out.contains(&g.group) {
                out.push(g.group);
            }
        }
        out
    }

    /// The front and back of side `side` (from 0), as Markdown. A cloze
    /// side shows `[...]` (or the hint) for its own gaps; the other gaps
    /// are filled in.
    pub fn side(&self, side: u32) -> (String, String) {
        match self.form {
            CardForm::InlineBoth | CardForm::MultiBoth if side == 1 => {
                (self.answer.clone(), self.question.clone())
            }
            CardForm::Cloze => {
                let groups = self.groups();
                let Some(&group) = groups.get(side as usize) else {
                    return (self.question.clone(), String::new());
                };
                let mut front = String::new();
                let mut back = String::new();
                let mut pos = 0;
                for g in &self.gaps {
                    front.push_str(&self.question[pos..g.range.start]);
                    back.push_str(&self.question[pos..g.range.start]);
                    if g.group == group {
                        match &g.hint {
                            Some(h) => front.push_str(&format!("[{h}]")),
                            None => front.push_str("[...]"),
                        }
                        back.push_str(&format!("=={}==", g.answer));
                    } else {
                        front.push_str(&g.answer);
                        back.push_str(&g.answer);
                    }
                    pos = g.range.end;
                }
                front.push_str(&self.question[pos..]);
                back.push_str(&self.question[pos..]);
                (front, back)
            }
            CardForm::Occlusion => {
                let groups = self.groups();
                let id = groups.get(side as usize).copied().unwrap_or(0);
                let labels: Vec<&str> = self
                    .masks
                    .iter()
                    .filter(|m| m.id == id)
                    .filter_map(|m| m.label.as_deref())
                    .collect();
                (self.question.clone(), labels.join(", "))
            }
            _ => (self.question.clone(), self.answer.clone()),
        }
    }
}

/// The settings of LRN-03 that change what is a card.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CardSyntax {
    /// Without `#`: `flashcards`.
    pub deck_tag: String,
    pub inline: String,
    pub inline_both: String,
    pub multi: String,
    pub multi_both: String,
    /// `==gap==`.
    pub cloze_highlight: bool,
    /// `{{gap}}` and `{{c1::gap::hint}}`.
    pub cloze_braces: bool,
    /// `**gap**`.
    pub cloze_bold: bool,
    /// Every folder below `Flashcards/` is a deck, tag or not.
    pub folder_decks: bool,
}

impl Default for CardSyntax {
    fn default() -> Self {
        CardSyntax {
            deck_tag: "flashcards".into(),
            inline: "::".into(),
            inline_both: ":::".into(),
            multi: "?".into(),
            multi_both: "??".into(),
            cloze_highlight: true,
            cloze_braces: true,
            cloze_bold: false,
            folder_decks: false,
        }
    }
}

/// Every card block of a note, and a problem with its front matter.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct ParsedFile {
    pub blocks: Vec<ParsedBlock>,
    /// The front matter is not valid YAML: its tags were not read.
    pub yaml_error: bool,
}

/// A line of the file with its byte range (line break excluded).
struct Line<'a> {
    text: &'a str,
    start: usize,
}

fn split_lines(text: &str) -> Vec<Line<'_>> {
    let mut out = Vec::new();
    let mut start = 0;
    for raw in text.split_inclusive('\n') {
        let bare = raw.trim_end_matches(['\n', '\r']);
        out.push(Line { text: bare, start });
        start += raw.len();
    }
    if text.is_empty() || text.ends_with('\n') {
        out.push(Line { text: "", start });
    }
    out
}

/// Replaces inline code (`` `…` ``) with spaces of the same length, so
/// separators and gaps inside it are not seen.
fn mask_code(line: &str) -> String {
    let bytes = line.as_bytes();
    let mut out = bytes.to_vec();
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'`' {
            let ticks = bytes[i..].iter().take_while(|b| **b == b'`').count();
            let fence = &line[i..i + ticks];
            if let Some(end) = line[i + ticks..].find(fence) {
                let stop = i + ticks + end + ticks;
                for b in &mut out[i..stop] {
                    *b = b' ';
                }
                i = stop;
                continue;
            }
            i += ticks;
        } else {
            i += 1;
        }
    }
    // Only ASCII bytes were replaced, by ASCII.
    String::from_utf8(out).unwrap_or_else(|_| line.to_owned())
}

/// Also masks `{{…}}`, so Anki's `{{c1::a::hint}}` is not read as a
/// `::` card.
fn mask_braces(line: &str) -> String {
    let mut out = line.to_owned();
    let mut from = 0;
    while let Some(open) = out[from..].find("{{").map(|i| i + from) {
        let Some(close) = out[open + 2..].find("}}").map(|i| i + open + 2) else {
            break;
        };
        let masked: String = out[open..close + 2]
            .chars()
            .map(|c| if c.is_ascii() { ' ' } else { c })
            .collect();
        out.replace_range(open..close + 2, &masked);
        from = close + 2;
    }
    out
}

fn is_fence(trimmed: &str) -> Option<(char, usize)> {
    let c = trimmed.chars().next().filter(|c| *c == '`' || *c == '~')?;
    let n = trimmed.len() - trimmed.trim_start_matches(c).len();
    (n >= 3).then_some((c, n))
}

fn is_heading(trimmed: &str) -> bool {
    let hashes = trimmed.len() - trimmed.trim_start_matches('#').len();
    (1..=6).contains(&hashes)
        && trimmed[hashes..]
            .chars()
            .next()
            .is_none_or(char::is_whitespace)
}

/// Inline tags (`#tag/sub`) of a line, without `#`.
pub(crate) fn inline_tags(line: &str) -> Vec<(Range<usize>, String)> {
    let mut out = Vec::new();
    let mut prev: Option<char> = None;
    for (i, c) in line.char_indices() {
        if c == '#' && prev.is_none_or(char::is_whitespace) {
            let rest = &line[i + 1..];
            let len = rest
                .char_indices()
                .find(|(_, c)| !(c.is_alphanumeric() || matches!(c, '_' | '-' | '/')))
                .map_or(rest.len(), |(j, _)| j);
            let tag = rest[..len].trim_end_matches('/');
            if !tag.is_empty() && !tag.chars().all(|c| c.is_ascii_digit()) {
                out.push((i..i + 1 + len, tag.to_owned()));
            }
        }
        prev = Some(c);
    }
    out
}

/// The deck of `tag` when it is the deck tag or below it: `Some("")` for
/// the tag itself, `Some("biology/cell")` for `flashcards/biology/cell`.
fn deck_of(tag: &str, deck_tag: &str) -> Option<String> {
    let t = tag.to_lowercase();
    let d = deck_tag.trim_start_matches('#').to_lowercase();
    if t == d {
        Some(String::new())
    } else {
        t.strip_prefix(&format!("{d}/"))
            .map(|_| tag[d.len() + 1..].to_owned())
    }
}

/// The deck name of a card in a file whose tag gave `deck` (`""` for the
/// tag itself): below the tag as written, else the file's title.
fn deck_name(deck: &str, path: &str) -> String {
    if !deck.is_empty() {
        return deck.to_owned();
    }
    let name = crate::paths::name(path);
    name.strip_suffix(".md").unwrap_or(name).to_owned()
}

/// The deck from the folder, with folder decks on: `Flashcards/Bio/Cell.md`
/// is in deck `Bio`; a file directly in `Flashcards/` is a deck of its own
/// title.
fn folder_deck(path: &str) -> Option<String> {
    let rest = path.strip_prefix("Flashcards/")?;
    let parent = crate::paths::parent(rest);
    Some(if parent.is_empty() {
        deck_name("", path)
    } else {
        parent.to_owned()
    })
}

/// True for a line that holds only tags.
fn tag_only(trimmed: &str) -> bool {
    let tags = inline_tags(trimmed);
    if tags.is_empty() {
        return false;
    }
    let mut rest = trimmed.to_owned();
    for (r, _) in tags.iter().rev() {
        rest.replace_range(r.clone(), "");
    }
    rest.trim().is_empty()
}

/// Splits a single-line card at the first separator outside code and
/// braces. Returns the form and the byte offsets of the separator.
fn inline_split(masked: &str, syntax: &CardSyntax) -> Option<(CardForm, Range<usize>)> {
    let both = &syntax.inline_both;
    let one = &syntax.inline;
    // The longer separator wins where both match (`:::` contains `::`).
    let (first, second) = if both.len() >= one.len() {
        ((both, CardForm::InlineBoth), (one, CardForm::Inline))
    } else {
        ((one, CardForm::Inline), (both, CardForm::InlineBoth))
    };
    for (sep, form) in [first, second] {
        if sep.is_empty() {
            continue;
        }
        if let Some(i) = masked.find(sep.as_str()) {
            // `::::` and longer runs are not separators.
            let run = masked[i..]
                .bytes()
                .take_while(|b| *b == sep.as_bytes()[0])
                .count();
            if run > sep.len() && sep.bytes().all(|b| b == sep.as_bytes()[0]) {
                continue;
            }
            return Some((form, i..i + sep.len()));
        }
    }
    None
}

/// The cloze gaps of `text` (already masked for code in `masked`).
fn cloze_gaps(text: &str, masked: &str, syntax: &CardSyntax) -> Vec<ClozeGap> {
    let mut gaps: Vec<ClozeGap> = Vec::new();
    let mut taken: Vec<Range<usize>> = Vec::new();
    let mut add = |gaps: &mut Vec<ClozeGap>, range: Range<usize>, inner: Range<usize>| {
        if taken
            .iter()
            .any(|t| t.start < range.end && range.start < t.end)
        {
            return;
        }
        let body = &text[inner];
        if body.trim().is_empty() {
            return;
        }
        taken.push(range.clone());
        // Anki: c<n>::answer[::hint].
        let anki = body.strip_prefix('c').and_then(|r| {
            let digits = r.bytes().take_while(u8::is_ascii_digit).count();
            let n: u32 = r[..digits].parse().ok()?;
            let rest = r[digits..].strip_prefix("::")?;
            Some((n, rest))
        });
        let gap = match anki {
            Some((n, rest)) => {
                let (answer, hint) = match rest.split_once("::") {
                    Some((a, h)) => (a.to_owned(), Some(h.to_owned())),
                    None => (rest.to_owned(), None),
                };
                ClozeGap {
                    range,
                    answer,
                    hint,
                    group: n,
                }
            }
            None => ClozeGap {
                range,
                answer: body.to_owned(),
                hint: None,
                group: 0,
            },
        };
        gaps.push(gap);
    };
    let mut pairs: Vec<(&str, &str)> = Vec::new();
    if syntax.cloze_braces {
        pairs.push(("{{", "}}"));
    }
    if syntax.cloze_highlight {
        pairs.push(("==", "=="));
    }
    if syntax.cloze_bold {
        pairs.push(("**", "**"));
    }
    for (open, close) in pairs {
        let mut from = 0;
        while let Some(o) = masked[from..].find(open).map(|i| i + from) {
            let inner_start = o + open.len();
            let Some(c) = masked[inner_start..].find(close).map(|i| i + inner_start) else {
                break;
            };
            // A gap stays on one line.
            if masked[inner_start..c].contains('\n') {
                from = inner_start;
                continue;
            }
            add(&mut gaps, o..c + close.len(), inner_start..c);
            from = c + close.len();
        }
    }
    gaps.sort_by_key(|g| g.range.start);
    // Gaps without an Anki number each get their own group, after the
    // highest Anki number.
    let mut next = gaps.iter().map(|g| g.group).max().unwrap_or(0) + 1;
    for g in &mut gaps {
        if g.group == 0 {
            g.group = next;
            next += 1;
        }
    }
    gaps
}

/// The front matter's deck tags, or `Err` when it is not valid YAML.
fn front_matter_decks(text: &str, deck_tag: &str) -> (Vec<String>, bool, usize) {
    let Some((yaml, block)) = crate::markdown::props::front_matter(text) else {
        return (Vec::new(), false, 0);
    };
    if yaml_rust2::YamlLoader::load_from_str(&text[yaml]).is_err() {
        return (Vec::new(), true, block.end);
    }
    let decks = crate::markdown::props::tags(text)
        .iter()
        .filter_map(|t| deck_of(t, deck_tag))
        .collect();
    (decks, false, block.end)
}

/// Finds the cards of a note at `path` (an item path; used for deck
/// names and folder decks).
pub fn parse(path: &str, text: &str, syntax: &CardSyntax) -> ParsedFile {
    let (fm_decks, yaml_error, body_start) = front_matter_decks(text, &syntax.deck_tag);
    let lines = split_lines(text);
    // The deck the whole file belongs to: the front matter's, else the
    // first deck tag in the text, else the folder.
    let mut file_deck: Option<String> = fm_decks.first().map(|d| deck_name(d, path));
    if file_deck.is_none() {
        let mut fence: Option<(char, usize)> = None;
        'find: for line in &lines {
            if line.start < body_start {
                continue;
            }
            let trimmed = line.text.trim_start();
            if let Some(f) = is_fence(trimmed) {
                fence = match fence {
                    None => Some(f),
                    Some(open) if open.0 == f.0 && f.1 >= open.1 => None,
                    keep => keep,
                };
                continue;
            }
            if fence.is_some() {
                continue;
            }
            for (_, tag) in inline_tags(&mask_code(line.text)) {
                if let Some(d) = deck_of(&tag, &syntax.deck_tag) {
                    file_deck = Some(deck_name(&d, path));
                    break 'find;
                }
            }
        }
    }
    if file_deck.is_none() && syntax.folder_decks {
        file_deck = folder_deck(path);
    }
    let Some(file_deck) = file_deck else {
        return ParsedFile {
            blocks: Vec::new(),
            yaml_error,
        };
    };

    let mut blocks = Vec::new();
    let mut deck = file_deck;
    let mut fence: Option<(char, usize)> = None;
    // Lines of the paragraph being read: (index, masked text).
    let mut para: Vec<usize> = Vec::new();
    let mut i = 0;
    let finish = |para: &mut Vec<usize>, blocks: &mut Vec<ParsedBlock>, deck: &str| {
        if !para.is_empty() {
            read_paragraph(text, &lines, para, deck, syntax, blocks);
            para.clear();
        }
    };
    while i < lines.len() {
        let line = &lines[i];
        if line.start < body_start {
            i += 1;
            continue;
        }
        let trimmed = line.text.trim();
        if fence.is_none()
            && let Some(f) = is_fence(trimmed)
            && trimmed[f.1..].trim() == OCCLUSION_FENCE
            && let Some(&img) = para.last()
            && is_image_embed(lines[img].text)
            && let Some((block, next)) = read_occlusion(text, &lines, img, i, f, &deck)
        {
            para.pop();
            finish(&mut para, &mut blocks, &deck);
            blocks.push(block);
            i = next;
            continue;
        }
        if let Some(f) = is_fence(trimmed) {
            fence = match fence {
                None => {
                    // A code block inside a multi-line answer stays with it.
                    if para.is_empty() {
                        Some(f)
                    } else {
                        para.push(i);
                        Some(f)
                    }
                }
                Some(open) if open.0 == f.0 && f.1 >= open.1 => {
                    if !para.is_empty() {
                        para.push(i);
                    }
                    None
                }
                keep => {
                    if !para.is_empty() {
                        para.push(i);
                    }
                    keep
                }
            };
            i += 1;
            continue;
        }
        if fence.is_some() {
            if !para.is_empty() {
                para.push(i);
            }
            i += 1;
            continue;
        }
        if trimmed.is_empty() {
            finish(&mut para, &mut blocks, &deck);
            i += 1;
            continue;
        }
        if is_heading(trimmed) {
            finish(&mut para, &mut blocks, &deck);
            i += 1;
            continue;
        }
        if tag_only(trimmed) {
            finish(&mut para, &mut blocks, &deck);
            for (_, tag) in inline_tags(trimmed) {
                if let Some(d) = deck_of(&tag, &syntax.deck_tag) {
                    deck = deck_name(&d, path);
                }
            }
            i += 1;
            continue;
        }
        para.push(i);
        i += 1;
    }
    finish(&mut para, &mut blocks, &deck);
    mark_duplicates(&mut blocks);
    ParsedFile { blocks, yaml_error }
}

/// The schedule comment at the start of `line` (alone on it) or at its
/// end: its byte range in the line.
fn schedule_in(line: &str) -> Option<Range<usize>> {
    let start = line.find("<!--SR:")?;
    let end = line[start..].find("-->")? + start + 3;
    line[end..].trim().is_empty().then_some(start..end)
}

fn read_paragraph(
    text: &str,
    lines: &[Line<'_>],
    para: &[usize],
    deck: &str,
    syntax: &CardSyntax,
    out: &mut Vec<ParsedBlock>,
) {
    // Schedule comments on their own line belong to the card above.
    let line_end = |i: usize| lines[i].start + lines[i].text.len();
    let mut idx: Vec<usize> = para.to_vec();
    let multi = |t: &str| t.trim() == syntax.multi || t.trim() == syntax.multi_both;
    let has_sep = idx.iter().any(|&i| multi(lines[i].text));
    if has_sep {
        // One multi-line card; a schedule comment is its last line.
        let mut schedule_range = None;
        let mut inline = false;
        if let Some(&last) = idx.last() {
            let t = lines[last].text;
            if let Some(r) = schedule_in(t) {
                if t[..r.start].trim().is_empty() {
                    schedule_range = Some(lines[last].start + r.start..lines[last].start + r.end);
                    idx.pop();
                } else {
                    schedule_range = Some(lines[last].start + r.start..lines[last].start + r.end);
                    inline = true;
                }
            }
        }
        let Some(sep_pos) = idx.iter().position(|&i| multi(lines[i].text)) else {
            return;
        };
        let both = lines[idx[sep_pos]].text.trim() == syntax.multi_both;
        let join = |range: &[usize]| -> String {
            let mut s = String::new();
            for (n, &i) in range.iter().enumerate() {
                if n > 0 {
                    s.push('\n');
                }
                let mut t = lines[i].text;
                if inline && Some(&i) == idx.last() {
                    let r = schedule_in(t).map_or(t.len(), |r| r.start);
                    t = &t[..r];
                }
                s.push_str(t);
            }
            s.trim().to_owned()
        };
        let question = join(&idx[..sep_pos]);
        let mut answer = join(&idx[sep_pos + 1..]);
        let mut source = None;
        if let Some((rest, last)) = answer.rsplit_once('\n')
            && let Some(target) = source_link(last)
        {
            source = Some(target);
            answer = rest.trim_end().to_owned();
        }
        let first = idx[0];
        let last = *idx.last().unwrap_or(&first);
        let mut end = line_end(last);
        if inline && let Some(r) = &schedule_range {
            end = r.start;
        }
        let schedule = schedule_range
            .as_ref()
            .map(|r| sr::parse_comment(&text[r.clone()]))
            .unwrap_or_default();
        let warning = (question.is_empty() || answer.is_empty()).then_some(CardWarning::NoAnswer);
        out.push(ParsedBlock {
            form: if both {
                CardForm::MultiBoth
            } else {
                CardForm::Multi
            },
            question,
            answer,
            deck: deck.to_owned(),
            lines: first as u32..last as u32,
            range: lines[first].start..end,
            schedule,
            schedule_range,
            schedule_inline: inline,
            gaps: Vec::new(),
            masks: Vec::new(),
            source,
            mode: String::new(),
            warning,
        });
        return;
    }

    // Single-line cards, line by line; the rest of the paragraph may be a
    // cloze card.
    let mut rest: Vec<usize> = Vec::new();
    let mut n = 0;
    while n < idx.len() {
        let i = idx[n];
        let t = lines[i].text;
        if schedule_in(t).is_some_and(|r| t[..r.start].trim().is_empty()) {
            // A stray comment (its card is above it in `rest` or gone).
            rest.push(i);
            n += 1;
            continue;
        }
        let (content, sched) = match schedule_in(t) {
            Some(r) => (&t[..r.start], Some((r, true))),
            None => (t, None),
        };
        let masked = mask_braces(&mask_code(content));
        if let Some((form, sep)) = inline_split(&masked, syntax) {
            // The comment on the next line, when not on this one.
            let mut schedule_range = sched
                .as_ref()
                .map(|(r, _)| lines[i].start + r.start..lines[i].start + r.end);
            let mut inline = sched.is_some();
            if schedule_range.is_none()
                && let Some(&next) = idx.get(n + 1)
                && let Some(r) = schedule_in(lines[next].text)
                && lines[next].text[..r.start].trim().is_empty()
            {
                schedule_range = Some(lines[next].start + r.start..lines[next].start + r.end);
                inline = false;
                n += 1;
            }
            let question = content[..sep.start].trim().to_owned();
            let answer = content[sep.end..].trim().to_owned();
            let schedule = schedule_range
                .as_ref()
                .map(|r| sr::parse_comment(&text[r.clone()]))
                .unwrap_or_default();
            let warning =
                (question.is_empty() || answer.is_empty()).then_some(CardWarning::NoAnswer);
            let start = lines[i].start;
            out.push(ParsedBlock {
                form,
                question,
                answer,
                deck: deck.to_owned(),
                lines: i as u32..i as u32,
                range: start..start + content.trim_end().len(),
                schedule,
                schedule_range,
                schedule_inline: inline,
                gaps: Vec::new(),
                masks: Vec::new(),
                mode: String::new(),
                source: None,
                warning,
            });
        } else {
            rest.push(i);
        }
        n += 1;
    }
    read_cloze(text, lines, &rest, deck, syntax, out);
}

/// Consecutive lines of `rest` that hold gaps make one cloze card each
/// (lines between single-line cards split them).
fn read_cloze(
    text: &str,
    lines: &[Line<'_>],
    rest: &[usize],
    deck: &str,
    syntax: &CardSyntax,
    out: &mut Vec<ParsedBlock>,
) {
    let mut runs: Vec<Vec<usize>> = Vec::new();
    for &i in rest {
        match runs.last_mut() {
            Some(run) if run.last().is_some_and(|&l| l + 1 == i) => run.push(i),
            _ => runs.push(vec![i]),
        }
    }
    for mut run in runs {
        let mut schedule_range = None;
        let mut inline = false;
        if let Some(&last) = run.last()
            && let Some(r) = schedule_in(lines[last].text)
        {
            schedule_range = Some(lines[last].start + r.start..lines[last].start + r.end);
            if lines[last].text[..r.start].trim().is_empty() {
                run.pop();
            } else {
                inline = true;
            }
        }
        let (Some(&first), Some(&last)) = (run.first(), run.last()) else {
            continue;
        };
        let start = lines[first].start;
        let mut end = lines[last].start + lines[last].text.len();
        if inline && let Some(r) = &schedule_range {
            end = r.start;
        }
        let body = &text[start..end];
        let trimmed_len = body.trim_end().len();
        let body = &body[..trimmed_len];
        let masked: String = body
            .split('\n')
            .map(mask_code)
            .collect::<Vec<_>>()
            .join("\n");
        let gaps = cloze_gaps(body, &masked, syntax);
        if gaps.is_empty() {
            continue;
        }
        let schedule = schedule_range
            .as_ref()
            .map(|r| sr::parse_comment(&text[r.clone()]))
            .unwrap_or_default();
        out.push(ParsedBlock {
            form: CardForm::Cloze,
            question: body.to_owned(),
            answer: String::new(),
            deck: deck.to_owned(),
            lines: first as u32..last as u32,
            range: start..start + body.len(),
            schedule,
            schedule_range,
            schedule_inline: inline,
            gaps,
            masks: Vec::new(),
            source: None,
            mode: String::new(),
            warning: None,
        });
    }
    out.sort_by_key(|b| b.range.start);
}

/// The target of a source link line `[[target|Source: …]]` (LRN-06).
fn source_link(line: &str) -> Option<String> {
    let inner = line.trim().strip_prefix("[[")?.strip_suffix("]]")?;
    let (target, label) = inner.split_once('|')?;
    label
        .starts_with("Source:")
        .then(|| target.trim().to_owned())
}

/// True for a line that is only an image embed (`![[…]]` or `![…](…)`).
pub(crate) fn is_image_embed(line: &str) -> bool {
    let t = line.trim();
    (t.starts_with("![[") && t.ends_with("]]") && t.matches("]]").count() == 1)
        || (t.starts_with("![") && t.ends_with(')') && t.contains("]("))
}

/// The target of an image embed line: `_media/heart.png`.
pub fn embed_target(line: &str) -> Option<String> {
    let t = line.trim();
    if let Some(inner) = t.strip_prefix("![[").and_then(|r| r.strip_suffix("]]")) {
        return Some(inner.split('|').next().unwrap_or(inner).trim().to_owned());
    }
    let open = t.find("](")?;
    let inner = t[open + 2..].strip_suffix(')')?;
    Some(crate::text::percent_decode(
        inner.split(' ').next().unwrap_or(inner),
    ))
}

/// Reads an occlusion card: the image on line `img`, its code block from
/// line `open` (fence `fence`). Returns the block and the line after it
/// (and after its schedule comment).
fn read_occlusion(
    text: &str,
    lines: &[Line<'_>],
    img: usize,
    open: usize,
    fence: (char, usize),
    deck: &str,
) -> Option<(ParsedBlock, usize)> {
    let close = (open + 1..lines.len()).find(|&j| {
        let t = lines[j].text.trim();
        is_fence(t).is_some_and(|f| f.0 == fence.0 && f.1 >= fence.1)
            && t.trim_start_matches(fence.0).trim().is_empty()
    })?;
    let yaml_start = lines[open + 1].start.min(lines[close].start);
    let yaml = &text[yaml_start..lines[close].start];
    let (mode, masks) = parse_masks(yaml);
    let end = lines[close].start + lines[close].text.len();
    let mut next = close + 1;
    let mut schedule_range = None;
    let mut schedule = Vec::new();
    if let Some(l) = lines.get(close + 1)
        && let Some(r) = schedule_in(l.text)
        && l.text[..r.start].trim().is_empty()
    {
        let range = l.start + r.start..l.start + r.end;
        schedule = sr::parse_comment(&text[range.clone()]);
        schedule_range = Some(range);
        next += 1;
    }
    let warning = masks.is_empty().then_some(CardWarning::NoAnswer);
    Some((
        ParsedBlock {
            form: CardForm::Occlusion,
            question: lines[img].text.trim().to_owned(),
            answer: String::new(),
            deck: deck.to_owned(),
            lines: img as u32..close as u32,
            range: lines[img].start..end,
            schedule,
            schedule_range,
            schedule_inline: false,
            gaps: Vec::new(),
            masks,
            source: None,
            mode,
            warning,
        },
        next,
    ))
}

/// The mode and shapes in an occlusion code block.
pub fn parse_masks(yaml: &str) -> (String, Vec<OcclusionMask>) {
    use yaml_rust2::Yaml;
    let Ok(docs) = yaml_rust2::YamlLoader::load_from_str(yaml) else {
        return (HIDE_ALL.into(), Vec::new());
    };
    let Some(doc) = docs.first() else {
        return (HIDE_ALL.into(), Vec::new());
    };
    let mode = match doc["mode"].as_str() {
        Some(m) if m == HIDE_ONE => HIDE_ONE.to_owned(),
        _ => HIDE_ALL.to_owned(),
    };
    let num = |y: &Yaml| match y {
        Yaml::Real(r) => r.parse::<f64>().ok(),
        Yaml::Integer(i) => Some(*i as f64),
        _ => None,
    };
    let mut masks = Vec::new();
    if let Some(list) = doc["masks"].as_vec() {
        for m in list {
            let Some(id) = m["id"].as_i64().filter(|i| *i > 0) else {
                continue;
            };
            let shape = m["shape"].as_str().unwrap_or("rect").to_owned();
            let mut rect = [0.0; 4];
            if let Some(b) = m["box"].as_vec() {
                for (k, v) in b.iter().take(4).enumerate() {
                    rect[k] = num(v).unwrap_or(0.0).clamp(0.0, 1.0);
                }
            }
            let d = m["d"].as_str().unwrap_or_default().to_owned();
            if shape == "path" && d.is_empty() {
                continue;
            }
            masks.push(OcclusionMask {
                id: id as u32,
                shape,
                rect,
                d,
                label: m["label"]
                    .as_str()
                    .map(str::to_owned)
                    .filter(|l| !l.trim().is_empty()),
            });
        }
    }
    (mode, masks)
}

/// Writes an occlusion card: the image line, the code block and nothing
/// else (the schedule comment is added on review).
pub fn format_occlusion(image: &str, mode: &str, masks: &[OcclusionMask]) -> String {
    let n = |v: f64| {
        let s = format!("{:.4}", v);
        let s = s.trim_end_matches('0').trim_end_matches('.').to_owned();
        if s.is_empty() || s == "-0" {
            "0".to_owned()
        } else {
            s
        }
    };
    let mut out = format!("{image}\n```{OCCLUSION_FENCE}\nmode: {mode}\nmasks:\n");
    for m in masks {
        out.push_str(&format!(
            "  - {{ id: {}, shape: {}",
            m.id,
            if m.shape == "path" { "path" } else { "rect" }
        ));
        if m.shape == "path" {
            out.push_str(&format!(", d: \"{}\"", m.d.replace('"', "")));
        } else {
            out.push_str(&format!(
                ", box: [{}, {}, {}, {}]",
                n(m.rect[0]),
                n(m.rect[1]),
                n(m.rect[2]),
                n(m.rect[3])
            ));
        }
        if let Some(l) = &m.label {
            out.push_str(&format!(", label: {}", serde_json::Value::from(l.as_str())));
        }
        out.push_str(" }\n");
    }
    out.push_str("```");
    out
}

fn mark_duplicates(blocks: &mut [ParsedBlock]) {
    let mut seen: HashMap<(String, String, String), ()> = HashMap::new();
    for b in blocks {
        if b.warning.is_some() {
            continue;
        }
        let key = (
            b.deck.to_lowercase(),
            b.question.trim().to_owned(),
            b.answer.trim().to_owned(),
        );
        if seen.insert(key, ()).is_some() {
            b.warning = Some(CardWarning::Duplicate);
        }
    }
}
