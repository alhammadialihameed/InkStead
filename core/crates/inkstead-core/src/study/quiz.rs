// SPDX-License-Identifier: GPL-3.0-or-later

//! Quizzes (LRN-08): questions from a deck's cards or from a quiz file,
//! checking typed and written answers, results, and an HTML export that
//! works offline in any browser.
//!
//! A quiz file is a Markdown note tagged `#quiz`. Each `##` heading is a
//! question; a task list under it makes it multiple choice (`[x]` is
//! right); `> Answer: Baghdad | بغداد` makes it an open question with the
//! accepted answers split at `|`. The front matter may hold
//! `quiz: { shuffle: true, timeLimit: 600 }` (seconds).

use std::collections::HashSet;

use serde_json::{Value, json};

use super::session::in_deck;
use super::{CardEntry, CardForm};
use crate::error::{Error, Result};
use crate::library::Library;
use crate::paths;

/// Question types.
pub const CHOICE: &str = "choice";
pub const TRUE_FALSE: &str = "true-false";
pub const TYPE: &str = "type";
pub const WRITE: &str = "write";
pub const MATCH: &str = "match";

/// One question of a quiz.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct QuizQuestion {
    /// The card id for questions from a deck, `q<n>` for a quiz file.
    pub id: String,
    /// `choice`, `true-false`, `type`, `write` or `match`.
    pub kind: String,
    /// The question, as Markdown.
    pub prompt: String,
    /// Choice: the options in the order to show.
    pub options: Vec<String>,
    /// Choice: indexes of the right options. True or false: `[0]` when the
    /// statement is true, `[1]` when it is false.
    pub correct: Vec<u32>,
    /// True or false: the answer shown with the question.
    pub statement: Option<String>,
    /// Type and write: the accepted answers.
    pub accepted: Vec<String>,
    /// Match: questions on one side, answers (shuffled) on the other;
    /// `pair_of[i]` is the index in `right` that belongs to `left[i]`.
    pub left: Vec<String>,
    pub right: Vec<String>,
    pub pair_of: Vec<u32>,
    /// Match: the card of each pair.
    pub cards: Vec<String>,
    /// The answer is a picture: the user grades a written answer.
    pub image_answer: bool,
}

/// A quiz ready to run.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Quiz {
    /// The quiz file, or `deck:<deck>`.
    pub source: String,
    pub title: String,
    pub questions: Vec<QuizQuestion>,
    /// Seconds, 0 for none.
    pub time_limit: u32,
}

/// How to build a quiz (LRN-08 settings).
#[derive(Clone, Debug, PartialEq)]
pub struct QuizOptions {
    pub count: u32,
    pub kinds: Vec<String>,
    /// Only cards that are hard to remember (low stability or forgotten
    /// before).
    pub hard_only: bool,
    pub shuffle: bool,
    /// Seconds, 0 for none; a quiz file's own limit wins when this is 0.
    pub time_limit: u32,
    /// The same seed gives the same quiz.
    pub seed: u64,
}

impl Default for QuizOptions {
    fn default() -> Self {
        QuizOptions {
            count: 10,
            kinds: vec![CHOICE.into(), TYPE.into(), MATCH.into()],
            hard_only: false,
            shuffle: true,
            time_limit: 0,
            seed: 1,
        }
    }
}

/// How close an answer is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Verdict {
    Right,
    /// One letter off in a word of 5 letters or more: "count it?".
    Almost,
    Wrong,
}

impl Verdict {
    pub fn as_str(self) -> &'static str {
        match self {
            Verdict::Right => "right",
            Verdict::Almost => "almost",
            Verdict::Wrong => "wrong",
        }
    }
}

/// A small seeded random generator (SplitMix64), so a seed gives the same
/// quiz on every platform.
struct Rng(u64);

impl Rng {
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }

    fn below(&mut self, n: usize) -> usize {
        if n == 0 {
            0
        } else {
            (self.next() % n as u64) as usize
        }
    }

    fn shuffle<T>(&mut self, v: &mut [T]) {
        for i in (1..v.len()).rev() {
            let j = self.below(i + 1);
            v.swap(i, j);
        }
    }
}

/// Text folded for comparing answers: case, accents, Arabic letter forms
/// and harakat, punctuation and extra spaces do not count.
pub fn normalize_answer(s: &str) -> String {
    let folded = crate::text::fold(s.trim());
    let mut out = String::with_capacity(folded.len());
    let mut space = false;
    for c in folded.chars() {
        if c.is_alphanumeric() {
            if space && !out.is_empty() {
                out.push(' ');
            }
            space = false;
            out.push(c);
        } else {
            space = true;
        }
    }
    out
}

/// Levenshtein distance by characters, stopping once it passes `max`.
fn distance(a: &[char], b: &[char], max: usize) -> usize {
    if a.len().abs_diff(b.len()) > max {
        return max + 1;
    }
    let mut prev: Vec<usize> = (0..=b.len()).collect();
    for (i, ca) in a.iter().enumerate() {
        let mut cur = vec![i + 1; b.len() + 1];
        for (j, cb) in b.iter().enumerate() {
            cur[j + 1] = (prev[j] + usize::from(ca != cb))
                .min(prev[j + 1] + 1)
                .min(cur[j] + 1);
        }
        prev = cur;
    }
    prev[b.len()]
}

/// Compares a typed or recognized answer with the accepted ones.
pub fn check_answer(given: &str, accepted: &[String]) -> Verdict {
    let g = normalize_answer(given);
    if g.is_empty() {
        return Verdict::Wrong;
    }
    let mut verdict = Verdict::Wrong;
    for a in accepted {
        let a = normalize_answer(a);
        if a == g {
            return Verdict::Right;
        }
        let ac: Vec<char> = a.chars().collect();
        let gc: Vec<char> = g.chars().collect();
        // One letter off counts as almost in words of 5 letters or more.
        let longest_word = a.split(' ').map(|w| w.chars().count()).max().unwrap_or(0);
        if longest_word >= 5 && distance(&ac, &gc, 1) == 1 {
            verdict = Verdict::Almost;
        }
    }
    verdict
}

/// What an answer is, for picking distractors of the same kind.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum AnswerKind {
    Image,
    Year,
    Number,
    Short,
    Long,
}

fn kind_of(answer: &str) -> AnswerKind {
    let t = answer.trim();
    if t.contains("![[") || t.contains("![") {
        return AnswerKind::Image;
    }
    let digits: String = t
        .chars()
        .filter(|c| !matches!(c, ' ' | ',' | '\u{202F}'))
        .collect();
    if let Ok(n) = digits.parse::<i64>()
        && (1000..=2100).contains(&n)
        && digits.len() == 4
    {
        return AnswerKind::Year;
    }
    if digits.replace(',', ".").parse::<f64>().is_ok() {
        return AnswerKind::Number;
    }
    if t.split_whitespace().count() <= 3 && !t.contains('\n') {
        AnswerKind::Short
    } else {
        AnswerKind::Long
    }
}

/// The answer to type for a card: the gaps for a cloze side (marked
/// `==…==` on its back), else the back.
fn answer_of(c: &CardEntry) -> String {
    if c.card.form == CardForm::Cloze {
        let mut out = Vec::new();
        let mut rest = c.card.back.as_str();
        while let Some(i) = rest.find("==") {
            let after = &rest[i + 2..];
            let Some(j) = after.find("==") else { break };
            out.push(after[..j].to_owned());
            rest = &after[j + 2..];
        }
        return out.join(", ");
    }
    c.card.back.trim().to_owned()
}

/// Builds questions from cards (already chosen and in order).
fn questions_from_cards(
    cards: &[&CardEntry],
    pool: &[&CardEntry],
    opts: &QuizOptions,
    rng: &mut Rng,
) -> Vec<QuizQuestion> {
    let mut cards: Vec<&CardEntry> = cards.to_vec();
    let allowed: Vec<&str> = opts.kinds.iter().map(String::as_str).collect();
    let few = pool.len() < 4;
    // Every answer of the deck, for distractors.
    let answers: Vec<(String, AnswerKind)> = pool
        .iter()
        .map(|c| {
            let a = answer_of(c);
            let k = kind_of(&a);
            (a, k)
        })
        .collect();
    let mut out = Vec::new();
    let mut kinds: Vec<&str> = if few {
        vec![TYPE, TRUE_FALSE]
    } else {
        let k: Vec<&str> = allowed
            .iter()
            .copied()
            .filter(|k| [CHOICE, TRUE_FALSE, TYPE, WRITE, MATCH].contains(k))
            .collect();
        if k.is_empty() { vec![CHOICE] } else { k }
    };
    if few {
        kinds
            .retain(|k| allowed.contains(k) || allowed.iter().all(|a| *a == CHOICE || *a == MATCH));
        if kinds.is_empty() {
            kinds = vec![TYPE, TRUE_FALSE];
        }
    }
    let mut i = 0;
    let mut turn = 0;
    // Kinds tried for the current card; a card no kind fits is skipped.
    let mut tried = 0;
    while i < cards.len() && (out.len() as u32) < opts.count {
        if tried >= kinds.len() {
            i += 1;
            tried = 0;
            continue;
        }
        let kind = kinds[turn % kinds.len()];
        turn += 1;
        tried += 1;
        let c = cards[i];
        let answer = answer_of(c);
        let akind = kind_of(&answer);
        let others: Vec<&(String, AnswerKind)> = answers
            .iter()
            .filter(|(a, _)| normalize_answer(a) != normalize_answer(&answer) && !a.is_empty())
            .collect();
        match kind {
            MATCH => {
                // 4 to 6 cards with short text answers.
                let take: Vec<&CardEntry> = cards[i..]
                    .iter()
                    .copied()
                    .filter(|c| kind_of(&answer_of(c)) != AnswerKind::Image)
                    .take(6)
                    .collect();
                if take.len() < 4 {
                    // Not enough left: ask this one another way.
                    continue;
                }
                let mut right: Vec<(usize, String)> = take
                    .iter()
                    .enumerate()
                    .map(|(k, c)| (k, answer_of(c)))
                    .collect();
                if opts.shuffle {
                    rng.shuffle(&mut right);
                }
                let mut pair_of = vec![0u32; take.len()];
                for (pos, (k, _)) in right.iter().enumerate() {
                    pair_of[*k] = pos as u32;
                }
                out.push(QuizQuestion {
                    id: take[0].card.id.clone(),
                    kind: MATCH.into(),
                    left: take.iter().map(|c| c.card.front.clone()).collect(),
                    right: right.into_iter().map(|(_, a)| a).collect(),
                    pair_of,
                    cards: take.iter().map(|c| c.card.id.clone()).collect(),
                    ..QuizQuestion::default()
                });
                // The cards used, wherever they were.
                // The cards used leave the list; the next card is asked
                // next, in the next kind.
                let used: HashSet<&str> = take.iter().map(|c| c.card.id.as_str()).collect();
                let rest: Vec<&CardEntry> = cards[i..]
                    .iter()
                    .copied()
                    .filter(|c| !used.contains(c.card.id.as_str()))
                    .collect();
                cards.truncate(i);
                cards.extend(rest);
                tried = 0;
                continue;
            }
            CHOICE if others.len() >= 3 => {
                // Same kind first, then any.
                let mut same: Vec<&String> = others
                    .iter()
                    .filter(|(_, k)| *k == akind)
                    .map(|(a, _)| a)
                    .collect();
                let mut rest: Vec<&String> = others
                    .iter()
                    .filter(|(_, k)| *k != akind)
                    .map(|(a, _)| a)
                    .collect();
                rng.shuffle(&mut same);
                rng.shuffle(&mut rest);
                let mut seen: HashSet<String> = HashSet::new();
                seen.insert(normalize_answer(&answer));
                let mut picks: Vec<String> = Vec::new();
                for a in same.into_iter().chain(rest) {
                    if picks.len() == 3 {
                        break;
                    }
                    if seen.insert(normalize_answer(a)) {
                        picks.push(a.clone());
                    }
                }
                if picks.len() < 3 {
                    continue;
                }
                let mut options: Vec<(bool, String)> = vec![(true, answer.clone())];
                options.extend(picks.into_iter().map(|a| (false, a)));
                if opts.shuffle {
                    rng.shuffle(&mut options);
                }
                out.push(QuizQuestion {
                    id: c.card.id.clone(),
                    kind: CHOICE.into(),
                    prompt: c.card.front.clone(),
                    correct: options
                        .iter()
                        .enumerate()
                        .filter(|(_, o)| o.0)
                        .map(|(k, _)| k as u32)
                        .collect(),
                    options: options.into_iter().map(|(_, o)| o).collect(),
                    image_answer: akind == AnswerKind::Image,
                    ..QuizQuestion::default()
                });
            }
            TRUE_FALSE => {
                let truth = others.is_empty() || rng.below(2) == 0;
                let statement = if truth {
                    answer.clone()
                } else {
                    let same: Vec<&&(String, AnswerKind)> =
                        others.iter().filter(|(_, k)| *k == akind).collect();
                    let list: Vec<&String> = if same.is_empty() {
                        others.iter().map(|(a, _)| a).collect()
                    } else {
                        same.iter().map(|(a, _)| a).collect()
                    };
                    list[rng.below(list.len())].clone()
                };
                out.push(QuizQuestion {
                    id: c.card.id.clone(),
                    kind: TRUE_FALSE.into(),
                    prompt: c.card.front.clone(),
                    statement: Some(statement),
                    correct: vec![if truth { 0 } else { 1 }],
                    image_answer: akind == AnswerKind::Image,
                    ..QuizQuestion::default()
                });
            }
            TYPE | WRITE => {
                // Pictures cannot be typed: written answers are graded by
                // the user.
                if kind == TYPE && akind == AnswerKind::Image {
                    continue;
                }
                out.push(QuizQuestion {
                    id: c.card.id.clone(),
                    kind: kind.into(),
                    prompt: c.card.front.clone(),
                    accepted: vec![answer.clone()],
                    image_answer: akind == AnswerKind::Image,
                    ..QuizQuestion::default()
                });
            }
            _ => continue,
        }
        i += 1;
        tried = 0;
    }
    out
}

/// Reads a quiz file's questions.
pub fn parse_quiz_file(text: &str) -> (Vec<QuizQuestion>, bool, u32) {
    let fm = crate::markdown::props::front_matter_json(text);
    let settings = fm.get("quiz").and_then(Value::as_object);
    let shuffle = settings
        .and_then(|q| q.get("shuffle"))
        .and_then(Value::as_bool)
        .unwrap_or(true);
    let limit = settings
        .and_then(|q| q.get("timeLimit"))
        .and_then(Value::as_u64)
        .unwrap_or(0) as u32;
    (parse_questions(text, |_| {}), shuffle, limit)
}

/// Only tagged notes appear in the quiz picker. An ordinary checklist
/// under a heading can otherwise look exactly like a choice question.
pub(crate) fn choice_lines(text: &str) -> HashSet<usize> {
    let mut lines = HashSet::new();
    if text.contains("## ")
        && crate::markdown::note_tags(text)
            .iter()
            .any(|tag| tag == "quiz" || tag.starts_with("quiz/"))
    {
        parse_questions(text, |options| lines.extend(options));
    }
    lines
}

fn parse_questions(text: &str, mut choices: impl FnMut(&[usize])) -> Vec<QuizQuestion> {
    let body_start = crate::markdown::props::front_matter(text).map_or(0, |(_, b)| b.end);
    let mut out: Vec<QuizQuestion> = Vec::new();
    let mut current: Option<QuizQuestion> = None;
    let mut in_fence = false;
    let first_line = text[..body_start].bytes().filter(|&b| b == b'\n').count();
    let mut options = Vec::new();
    let mut finish =
        |q: Option<QuizQuestion>, out: &mut Vec<QuizQuestion>, options: &mut Vec<usize>| {
            if let Some(mut q) = q {
                q.prompt = q.prompt.trim().to_owned();
                if !q.options.is_empty() && !q.correct.is_empty() {
                    choices(options);
                    q.kind = CHOICE.into();
                    out.push(q);
                } else if !q.accepted.is_empty() {
                    q.kind = TYPE.into();
                    out.push(q);
                }
            }
            options.clear();
        };
    for (i, line) in text[body_start..].lines().enumerate() {
        let t = line.trim();
        if t.starts_with("```") || t.starts_with("~~~") {
            in_fence = !in_fence;
        }
        if in_fence {
            if let Some(q) = current.as_mut() {
                q.prompt.push('\n');
                q.prompt.push_str(line);
            }
            continue;
        }
        if let Some(h) = t.strip_prefix("## ") {
            finish(current.take(), &mut out, &mut options);
            current = Some(QuizQuestion {
                id: format!("q{}", out.len() + 1),
                prompt: h.trim().to_owned(),
                ..QuizQuestion::default()
            });
            continue;
        }
        let Some(q) = current.as_mut() else { continue };
        let task = ["- [", "* [", "+ ["]
            .iter()
            .find_map(|p| t.strip_prefix(p))
            .and_then(|r| r.split_once(']'));
        if let Some((mark, option)) = task {
            if mark.trim().eq_ignore_ascii_case("x") {
                q.correct.push(q.options.len() as u32);
            }
            options.push(first_line + i);
            q.options.push(option.trim().to_owned());
        } else if let Some(a) = t.strip_prefix('>').map(str::trim).and_then(|r| {
            r.strip_prefix("Answer:")
                .or_else(|| r.strip_prefix("Antwoord:"))
                .or_else(|| r.strip_prefix("الإجابة:"))
        }) {
            q.accepted.extend(
                a.split('|')
                    .map(|v| v.trim().to_owned())
                    .filter(|v| !v.is_empty()),
            );
        } else if !t.is_empty() && q.options.is_empty() && q.accepted.is_empty() {
            q.prompt.push('\n');
            q.prompt.push_str(line);
        }
    }
    finish(current.take(), &mut out, &mut options);
    for (n, q) in out.iter_mut().enumerate() {
        q.id = format!("q{}", n + 1);
    }
    out
}

/// The instructions for generated questions, in the quiz file syntax.
pub fn quiz_prompt(count: u32, language: &str) -> String {
    format!(
        "You write quiz questions about the user's notes, to study for an exam. Use only the numbered passages you are given. Write {count} questions. Each question is a Markdown heading starting with \"## \". For multiple choice, put four options under it as a task list, the right one as \"- [x]\" and the others as \"- [ ]\". For an open question, put one line \"> Answer: \" with the answer, and other accepted answers after \" | \". Mix both kinds. Do not number the questions and write nothing else. {}",
        crate::ai::summary::language_instruction(language)
    )
}

/// The questions of a generated answer that are well formed, as quiz file
/// text; everything else is dropped.
pub fn draft_body(markdown: &str) -> String {
    let (questions, _, _) = parse_quiz_file(markdown);
    let mut out = String::new();
    for q in questions {
        // Source numbers like [2] have no place in a quiz.
        let clean = |s: &str| {
            let mut t = s.to_owned();
            while let Some(i) = t.find('[') {
                let Some(j) = t[i..].find(']') else { break };
                if t[i + 1..i + j]
                    .chars()
                    .all(|c| c.is_ascii_digit() || c == ',' || c == ' ')
                    && j > 1
                {
                    t.replace_range(i..i + j + 1, "");
                } else {
                    break;
                }
            }
            t.trim().to_owned()
        };
        out.push_str(&format!("\n## {}\n", clean(&q.prompt)));
        if q.kind == CHOICE {
            for (i, o) in q.options.iter().enumerate() {
                let mark = if q.correct.contains(&(i as u32)) {
                    'x'
                } else {
                    ' '
                };
                out.push_str(&format!("- [{mark}] {}\n", clean(o)));
            }
        } else {
            out.push_str(&format!("> Answer: {}\n", q.accepted.join(" | ")));
        }
    }
    out.trim_start().to_owned()
}

/// One answered question, for the result.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct QuizAnswer {
    pub question: String,
    /// Cards the question asked (a match question has several).
    pub cards: Vec<String>,
    pub right: bool,
}

/// A finished quiz.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct QuizResult {
    pub quiz: String,
    /// Unix ms.
    pub t: i64,
    pub score: u32,
    pub of: u32,
    /// Questions answered wrong.
    pub wrong: Vec<String>,
}

impl Library {
    /// A quiz from a deck's cards (`""` for all decks).
    pub fn quiz_from_deck(&self, deck: &str, opts: &QuizOptions, now_ms: i64) -> Result<Quiz> {
        let st = self.study_states(now_ms)?;
        let deck = (!deck.trim().is_empty()).then_some(deck.trim());
        let pool: Vec<&CardEntry> = st
            .cards
            .iter()
            // An occlusion card hides parts of a picture: it has no answer
            // to choose, type or match.
            .filter(|c| {
                in_deck(&c.card.deck, deck)
                    && c.card.form != CardForm::Occlusion
                    && !answer_of(c).is_empty()
            })
            .collect();
        if pool.is_empty() {
            return Err(Error::InvalidArgument("this deck has no cards".into()));
        }
        let mut rng = Rng(opts.seed);
        let mut chosen: Vec<&CardEntry> = pool.clone();
        if opts.hard_only {
            let mut hard: Vec<(f32, &CardEntry)> = chosen
                .iter()
                .filter_map(|c| {
                    let s = st.states.get(&c.card.id)?;
                    let stability = s.memory.map_or(0.0, |m| m.stability);
                    (s.lapses > 0 || (s.memory.is_some() && stability < 7.0))
                        .then_some((stability, *c))
                })
                .collect();
            hard.sort_by(|a, b| a.0.total_cmp(&b.0));
            chosen = hard.into_iter().map(|(_, c)| c).collect();
            if chosen.is_empty() {
                return Err(Error::InvalidArgument(
                    "no hard cards in this deck yet".into(),
                ));
            }
        } else {
            rng.shuffle(&mut chosen);
        }
        let questions = questions_from_cards(&chosen, &pool, opts, &mut rng);
        Ok(Quiz {
            source: format!("deck:{}", deck.unwrap_or("")),
            title: deck.map_or_else(
                || "All decks".to_owned(),
                |d| d.rsplit('/').next().unwrap_or(d).to_owned(),
            ),
            questions,
            time_limit: opts.time_limit,
        })
    }

    /// A quiz from a quiz file (`#quiz`).
    pub fn quiz_from_file(&self, path: &str, opts: &QuizOptions) -> Result<Quiz> {
        let rel = paths::normalize(path)?;
        let text = self.read_text(&rel)?;
        let (mut questions, shuffle, limit) = parse_quiz_file(&text);
        if questions.is_empty() {
            return Err(Error::InvalidArgument("this quiz has no questions".into()));
        }
        let mut rng = Rng(opts.seed);
        if shuffle && opts.shuffle {
            rng.shuffle(&mut questions);
            for q in &mut questions {
                if q.kind == CHOICE {
                    let mut o: Vec<(bool, String)> = q
                        .options
                        .iter()
                        .enumerate()
                        .map(|(i, s)| (q.correct.contains(&(i as u32)), s.clone()))
                        .collect();
                    rng.shuffle(&mut o);
                    q.correct = o
                        .iter()
                        .enumerate()
                        .filter(|(_, x)| x.0)
                        .map(|(i, _)| i as u32)
                        .collect();
                    q.options = o.into_iter().map(|(_, s)| s).collect();
                }
            }
        }
        if opts.kinds.iter().any(|k| k == WRITE) && !opts.kinds.iter().any(|k| k == TYPE) {
            for q in &mut questions {
                if q.kind == TYPE {
                    q.kind = WRITE.into();
                }
            }
        }
        questions.truncate(opts.count.max(1) as usize);
        let name = paths::name(&rel);
        Ok(Quiz {
            source: rel.clone(),
            title: name.strip_suffix(".md").unwrap_or(name).to_owned(),
            questions,
            time_limit: if opts.time_limit > 0 {
                opts.time_limit
            } else {
                limit
            },
        })
    }

    /// Records a finished quiz. With `counts_as_review`, every card asked
    /// is rated: Good when right, Again when wrong.
    pub fn quiz_finish(
        &self,
        quiz: &str,
        answers: &[QuizAnswer],
        counts_as_review: bool,
        now_ms: i64,
    ) -> Result<QuizResult> {
        let result = QuizResult {
            quiz: quiz.to_owned(),
            t: now_ms,
            score: answers.iter().filter(|a| a.right).count() as u32,
            of: answers.len() as u32,
            wrong: answers
                .iter()
                .filter(|a| !a.right)
                .map(|a| a.question.clone())
                .collect(),
        };
        let value = json!({
            "quiz": result.quiz,
            "t": result.t,
            "score": result.score,
            "of": result.of,
            "wrong": result.wrong,
            "dev": self.device_id().as_str(),
        });
        let doc = self.study_doc()?;
        doc.push_quiz_result(self.log(), &value)?;
        let mut line = value.clone();
        line["t"] = Value::from(crate::util::rfc3339_utc(now_ms));
        super::history::append_line(self.root(), "quiz-results.jsonl", &line.to_string());
        if counts_as_review {
            for a in answers {
                for card in &a.cards {
                    let _ = self.study_rate(card, if a.right { 3 } else { 1 }, 0, now_ms);
                }
            }
        }
        self.notify_study();
        Ok(result)
    }

    /// The finished quizzes of a quiz file or deck (`deck:<deck>`), or all
    /// of them for `""`, oldest first.
    pub fn quiz_results(&self, quiz: &str) -> Result<Vec<QuizResult>> {
        Ok(self
            .study_doc()?
            .quiz_results()
            .into_iter()
            .filter(|v| quiz.is_empty() || v.get("quiz").and_then(Value::as_str) == Some(quiz))
            .map(|v| QuizResult {
                quiz: v
                    .get("quiz")
                    .and_then(Value::as_str)
                    .unwrap_or_default()
                    .to_owned(),
                t: v.get("t").and_then(Value::as_i64).unwrap_or(0),
                score: v.get("score").and_then(Value::as_u64).unwrap_or(0) as u32,
                of: v.get("of").and_then(Value::as_u64).unwrap_or(0) as u32,
                wrong: v
                    .get("wrong")
                    .and_then(Value::as_array)
                    .map(|a| {
                        a.iter()
                            .filter_map(|w| w.as_str().map(str::to_owned))
                            .collect()
                    })
                    .unwrap_or_default(),
            })
            .collect())
    }

    /// The quiz as one HTML file that runs offline in a browser: no
    /// tracking, no network, pictures inlined. `note` is where image
    /// embeds are resolved from (the quiz file or a deck file).
    pub fn quiz_html(&self, quiz: &Quiz, lang: &str) -> Result<String> {
        let mut inline = |md: &str| self.inline_html(md, &quiz.source);
        let questions: Vec<Value> = quiz
            .questions
            .iter()
            .map(|q| {
                json!({
                    "kind": q.kind,
                    "prompt": inline(&q.prompt),
                    "options": q.options.iter().map(|o| inline(o)).collect::<Vec<_>>(),
                    "correct": q.correct,
                    "statement": q.statement.as_deref().map(&mut inline),
                    "accepted": q.accepted.iter().map(|a| normalize_answer(a)).collect::<Vec<_>>(),
                    "acceptedText": q.accepted,
                    "left": q.left.iter().map(|o| inline(o)).collect::<Vec<_>>(),
                    "right": q.right.iter().map(|o| inline(o)).collect::<Vec<_>>(),
                    "pairOf": q.pair_of,
                })
            })
            .collect();
        let words = html_words(lang);
        let data = json!({
            "title": quiz.title,
            "timeLimit": quiz.time_limit,
            "questions": questions,
            "words": words,
        });
        let rtl = lang.starts_with("ar");
        // `</` inside the JSON would end the script element.
        let data = data.to_string().replace("</", "<\\/");
        Ok(QUIZ_HTML
            .replace("{lang}", &crate::ink::svg::escape(lang))
            .replace("{dir}", if rtl { "rtl" } else { "ltr" })
            .replace("{title}", &crate::ink::svg::escape(&quiz.title))
            .replace("{data}", &data))
    }

    /// Markdown of a question as simple HTML: text escaped, line breaks,
    /// `**bold**`, and image embeds as data URLs.
    fn inline_html(&self, md: &str, note: &str) -> String {
        let note = if note.starts_with("deck:") { "" } else { note };
        let mut out = String::new();
        for (n, line) in md.lines().enumerate() {
            if n > 0 {
                out.push_str("<br>");
            }
            let t = line.trim();
            if super::cards::is_image_embed(t)
                && let Some(target) = super::cards::embed_target(t)
            {
                let path = self
                    .embed_path(note, &target, t.starts_with("![["))
                    .unwrap_or(target.clone());
                match std::fs::read(paths::fs_path(self.root(), &path)) {
                    Ok(bytes) => {
                        let mime = if path.ends_with(".svg") {
                            "image/svg+xml"
                        } else if path.ends_with(".jpg") || path.ends_with(".jpeg") {
                            "image/jpeg"
                        } else {
                            "image/png"
                        };
                        out.push_str(&format!(
                            "<img alt=\"\" src=\"data:{mime};base64,{}\">",
                            crate::util::b64_encode(&bytes)
                        ));
                    }
                    Err(_) => out.push_str(&format!(
                        "<span class=\"missing\">{}</span>",
                        crate::ink::svg::escape(&target)
                    )),
                }
                continue;
            }
            let esc = crate::ink::svg::escape(line);
            // **bold**
            let mut parts = esc.split("**");
            if let Some(first) = parts.next() {
                out.push_str(first);
            }
            for (i, p) in parts.enumerate() {
                out.push_str(if i % 2 == 0 { "<b>" } else { "</b>" });
                out.push_str(p);
            }
            if esc.matches("**").count() % 2 == 1 {
                out.push_str("</b>");
            }
        }
        out
    }
}

fn html_words(lang: &str) -> Value {
    let l = lang.split(['-', '_']).next().unwrap_or("en");
    match l {
        "nl" => {
            json!({"true":"Waar","false":"Onwaar","check":"Controleren","next":"Volgende","answer":"Je antwoord","score":"Score","wrong":"Fout beantwoord","right":"Goed","again":"Opnieuw","time":"Tijd","almost":"Bijna goed","pick":"Kies"})
        }
        "ar" => {
            json!({"true":"صح","false":"خطأ","check":"تحقّق","next":"التالي","answer":"إجابتك","score":"النتيجة","wrong":"إجابات خاطئة","right":"صحيح","again":"من جديد","time":"الوقت","almost":"قريب من الصحيح","pick":"اختر"})
        }
        _ => {
            json!({"true":"True","false":"False","check":"Check","next":"Next","answer":"Your answer","score":"Score","wrong":"Answered wrong","right":"Right","again":"Again","time":"Time","almost":"Almost right","pick":"Pick"})
        }
    }
}

/// The exported page. `{data}` holds the quiz as JSON; the script folds
/// answers the same way as [`normalize_answer`] for Latin text and Arabic
/// letter forms.
const QUIZ_HTML: &str = r#"<!doctype html>
<html lang="{lang}" dir="{dir}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<style>
:root{--bg:#FBFAF7;--fg:#1A1A1A;--muted:#6B6B6B;--line:#E4E1DA;--accent:#1F5FBF;--good:#2E7D4F;--bad:#C0392B}
@media (prefers-color-scheme:dark){:root{--bg:#161616;--fg:#EDEDED;--muted:#A0A0A0;--line:#333;--accent:#7FA8F0;--good:#6CC08B;--bad:#F08A7E}}
body{margin:0;background:var(--bg);color:var(--fg);font:17px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif}
main{max-width:680px;margin:0 auto;padding:24px 16px}
h1{font-size:22px;margin:0 0 4px}
.bar{height:4px;background:var(--line);border-radius:2px;margin:12px 0 20px}
.bar i{display:block;height:100%;background:var(--accent);border-radius:2px;width:0}
.meta{color:var(--muted);font-size:14px;display:flex;justify-content:space-between}
.q{font-size:20px;margin:8px 0 16px}
button,.opt,select,input{font:inherit;color:inherit}
.opt{display:block;width:100%;text-align:start;background:none;border:1px solid var(--line);border-radius:10px;padding:12px 14px;margin:8px 0;cursor:pointer}
.opt.sel{border-color:var(--accent)}
.opt.good{border-color:var(--good);color:var(--good)}
.opt.bad{border-color:var(--bad);color:var(--bad)}
input,select{width:100%;box-sizing:border-box;border:1px solid var(--line);border-radius:10px;padding:10px 12px;background:transparent}
.pair{display:grid;grid-template-columns:1fr 1fr;gap:8px;align-items:center;margin:8px 0}
.go{margin-top:16px;background:var(--accent);color:#fff;border:0;border-radius:10px;padding:10px 18px;cursor:pointer}
.note{margin-top:12px;color:var(--muted)}
img{max-width:100%;height:auto}
.missing{color:var(--muted);font-style:italic}
li{margin:6px 0}
</style>
</head>
<body>
<main id="app"></main>
<script id="quiz" type="application/json">{data}</script>
<script>
(function(){
var Q=JSON.parse(document.getElementById('quiz').textContent),W=Q.words,app=document.getElementById('app');
var i=0,score=0,wrong=[],start=Date.now(),timer=null;
function fold(s){s=(s||'').normalize('NFKD').replace(/[̀-ًͯ-ٰٟـ]/g,'').toLowerCase()
.replace(/[آأإٱ]/g,'ا').replace(/ى/g,'ي').replace(/ة/g,'ه');
return s.replace(/[^\p{L}\p{N}]+/gu,' ').trim();}
function el(t,c,h){var e=document.createElement(t);if(c)e.className=c;if(h!=null)e.innerHTML=h;return e;}
function header(){var h=el('div');h.appendChild(el('h1','',Q.title.replace(/[<&]/g,'')));
var m=el('div','meta');m.appendChild(el('span','',(i+1)+' / '+Q.questions.length));var t=el('span','tm','');m.appendChild(t);h.appendChild(m);
var b=el('div','bar');var f=el('i');f.style.width=(100*i/Q.questions.length)+'%';b.appendChild(f);h.appendChild(b);return h;}
function tick(){var t=document.querySelector('.tm');if(!t||!Q.timeLimit)return;var left=Q.timeLimit-Math.floor((Date.now()-start)/1000);
if(left<=0){end();return;}t.textContent=W.time+' '+Math.floor(left/60)+':'+('0'+left%60).slice(-2);}
function done(ok,q){if(ok)score++;else wrong.push(q);var n=el('button','go',W.next);n.onclick=function(){i++;show();};return n;}
function show(){if(i>=Q.questions.length){end();return;}var q=Q.questions[i];app.innerHTML='';app.appendChild(header());tick();
app.appendChild(el('div','q',q.prompt));
if(q.kind==='choice'||q.kind==='true-false'){var opts=q.kind==='choice'?q.options:[W['true'],W['false']];
if(q.kind==='true-false')app.appendChild(el('div','q',q.statement||''));
opts.forEach(function(o,k){var b=el('button','opt',o);b.onclick=function(){if(app.querySelector('.go'))return;
var ok=q.correct.indexOf(k)>=0;b.classList.add(ok?'good':'bad');app.querySelectorAll('.opt').forEach(function(x,j){if(q.correct.indexOf(j)>=0)x.classList.add('good');});
app.appendChild(done(ok,q.prompt));};app.appendChild(b);});}
else if(q.kind==='match'){var sels=[];q.left.forEach(function(l,k){var r=el('div','pair');r.appendChild(el('div','',l));var s=el('select');
s.appendChild(el('option','',W.pick));q.right.forEach(function(x,j){var o=el('option','',x.replace(/<[^>]*>/g,''));o.value=j;s.appendChild(o);});
r.appendChild(s);sels.push(s);app.appendChild(r);});var c=el('button','go',W.check);c.onclick=function(){var ok=sels.every(function(s,k){return +s.value===q.pairOf[k];});
c.remove();app.appendChild(el('div','note',ok?W.right:q.left.map(function(l,k){return l+' → '+q.right[q.pairOf[k]];}).join('<br>')));app.appendChild(done(ok,q.prompt));};app.appendChild(c);}
else{var inp=el('input');inp.placeholder=W.answer;app.appendChild(inp);var c=el('button','go',W.check);c.onclick=function(){
var g=fold(inp.value),ok=q.accepted.indexOf(g)>=0;c.remove();app.appendChild(el('div','note',(ok?W.right:'→ ')+(ok?'':q.acceptedText.join(' | ').replace(/[<&]/g,''))));
app.appendChild(done(ok,q.prompt));};app.appendChild(c);inp.focus();}}
function end(){clearInterval(timer);app.innerHTML='';app.appendChild(el('h1','',Q.title.replace(/[<&]/g,'')));
app.appendChild(el('div','q',W.score+': '+score+' / '+Q.questions.length));
if(wrong.length){app.appendChild(el('div','note',W.wrong));var u=el('ul');wrong.forEach(function(w){u.appendChild(el('li','',w));});app.appendChild(u);}
var a=el('button','go',W.again);a.onclick=function(){i=0;score=0;wrong=[];start=Date.now();timer=setInterval(tick,1000);show();};app.appendChild(a);}
timer=setInterval(tick,1000);show();
})();
</script>
</body>
</html>
"#;
