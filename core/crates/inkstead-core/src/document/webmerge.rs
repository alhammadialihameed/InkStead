// SPDX-License-Identifier: GPL-3.0-or-later

//! "Refresh from the web" without losing what the person did to the note
//! (DOC-16): only the paragraphs the page changed are updated.
//!
//! The note and the fresh page are split into paragraphs (blank lines) and
//! compared on their words, with highlight marks left out, so a highlighted
//! paragraph still counts as unchanged:
//!
//! - A paragraph on both sides stays exactly as the note has it, with its
//!   highlights and the person's edits.
//! - A note paragraph that the page rewrote (most of its words are in a new
//!   paragraph at the same place) becomes the page's version; its highlights
//!   are put back where their words still are. When a highlight's words are
//!   gone, the old paragraph stays right after the new one, so nothing the
//!   person marked is lost.
//! - New page paragraphs go in at their place.
//! - A note paragraph that matches nothing on the page stays where it is,
//!   after the nearest kept paragraph: it may be the person's own writing, a
//!   handwriting block or a comment, or a removed paragraph they marked.
//!
//! The page's paragraphs as fetched last time are kept as short hashes per
//! note ([`fetch_hashes`]). A note paragraph that left the page is dropped
//! only when its hash is among them (it came from the page) and it has no
//! highlight, comment or ink. Notes saved before the hashes existed keep
//! every such paragraph: their own writing can't be told from page text.

/// What a refresh would change; the note itself is not changed here.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WebRefresh {
    /// The note's text with the page's changes merged in.
    pub text: String,
    /// Paragraphs the page rewrote, now in their new version.
    pub changed: u32,
    /// New paragraphs from the page.
    pub added: u32,
    /// Note paragraphs no longer on the page that were kept (the person's
    /// own writing, or removed paragraphs they marked).
    pub kept: u32,
    /// Paragraphs the page dropped that the person never marked: removed.
    pub removed: u32,
    /// Highlights whose words left the page: their old paragraph was kept
    /// next to the new one.
    pub unplaced_highlights: u32,
    /// What changed, paragraph by paragraph in the note's order, for the
    /// "The page changed" sheet ("− old / + new"). At most [`MAX_CHANGES`];
    /// the counts above are always complete.
    pub changes: Vec<ParagraphChange>,
}

/// How a paragraph changed.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ParagraphChangeKind {
    Changed,
    Added,
    Removed,
}

/// One paragraph in the "The page changed" list.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ParagraphChange {
    pub kind: ParagraphChangeKind,
    /// The note's paragraph before (changed, removed).
    pub old: Option<String>,
    /// The page's paragraph now, with the person's highlights carried over
    /// (changed, added).
    pub new: Option<String>,
}

/// The longest list of changes returned; the sheet shows "and N more".
pub const MAX_CHANGES: usize = 100;

impl WebRefresh {
    fn note(&mut self, kind: ParagraphChangeKind, old: Option<&str>, new: Option<&str>) {
        match kind {
            ParagraphChangeKind::Changed => self.changed += 1,
            ParagraphChangeKind::Added => self.added += 1,
            ParagraphChangeKind::Removed => self.removed += 1,
        }
        if self.changes.len() < MAX_CHANGES {
            self.changes.push(ParagraphChange {
                kind,
                old: old.map(str::to_owned),
                new: new.map(str::to_owned),
            });
        }
    }
}

impl WebRefresh {
    /// Whether the refresh would change anything in the body ("N paragraphs
    /// differ" when it does).
    pub fn paragraphs_differ(&self) -> u32 {
        self.changed + self.added + self.removed
    }
}

/// A paragraph's short hash, on its words (highlight marks left out).
fn hash(p: &str) -> String {
    blake3::hash(key(p).as_bytes()).to_hex()[..12].to_owned()
}

/// The hashes of a fetched note's body paragraphs, to keep with the note.
pub fn fetch_hashes(fetched: &str) -> Vec<String> {
    let (_, body) = split_front(fetched);
    blocks(body)
        .iter()
        .filter(|b| !key(b.text).is_empty())
        .map(|b| hash(b.text))
        .collect()
}

/// Whether the person marked or added to a paragraph: a highlight, a
/// comment, an embed (handwriting) or a callout.
fn marked(p: &str) -> bool {
    !highlights(p).is_empty() || p.contains("%%") || p.contains("![[") || p.contains("> [!")
}

/// A paragraph and the blank lines after it, as written.
struct Block<'a> {
    text: &'a str,
    gap: &'a str,
}

fn blocks(body: &str) -> Vec<Block<'_>> {
    let mut out = Vec::new();
    let mut rest = body;
    while !rest.is_empty() {
        let lead = rest.len() - rest.trim_start_matches('\n').len();
        if lead > 0 && out.is_empty() {
            // Blank lines before the first paragraph belong to nothing.
            out.push(Block {
                text: "",
                gap: &rest[..lead],
            });
        }
        rest = &rest[lead..];
        if rest.is_empty() {
            break;
        }
        // The last paragraph ends before the final newlines, which are its gap.
        let end = rest
            .find("\n\n")
            .unwrap_or_else(|| rest.trim_end_matches('\n').len());
        let text = &rest[..end];
        let after = &rest[end..];
        let gap_len = after.len() - after.trim_start_matches('\n').len();
        out.push(Block {
            text,
            gap: &after[..gap_len],
        });
        rest = &after[gap_len..];
    }
    out
}

/// The front matter (with its closing line) and the body.
fn split_front(text: &str) -> (&str, &str) {
    if let Some(after) = text.strip_prefix("---\n")
        && let Some(end) = after.find("\n---\n")
    {
        let cut = 4 + end + 5;
        return (&text[..cut], &text[cut..]);
    }
    ("", text)
}

/// The words of a paragraph, highlight marks and formatting left out.
fn words(p: &str) -> Vec<String> {
    p.replace("==", " ")
        .split(|c: char| c.is_whitespace())
        .map(|w| {
            w.trim_matches(|c: char| !c.is_alphanumeric())
                .to_lowercase()
        })
        .filter(|w| !w.is_empty())
        .collect()
}

fn key(p: &str) -> String {
    words(p).join(" ")
}

/// Share of `a`'s words also in `b` (0..1), counted with repeats.
fn overlap(a: &[String], b: &[String]) -> f64 {
    if a.is_empty() || b.is_empty() {
        return 0.0;
    }
    let mut pool: std::collections::HashMap<&str, u32> = std::collections::HashMap::new();
    for w in b {
        *pool.entry(w).or_default() += 1;
    }
    let mut hit = 0;
    for w in a {
        if let Some(n) = pool.get_mut(w.as_str())
            && *n > 0
        {
            *n -= 1;
            hit += 1;
        }
    }
    hit as f64 / a.len().max(b.len()) as f64
}

/// The highlighted parts of a paragraph (`==text==`).
fn highlights(p: &str) -> Vec<&str> {
    let mut out = Vec::new();
    let mut rest = p;
    while let Some(start) = rest.find("==") {
        let after = &rest[start + 2..];
        let Some(end) = after.find("==") else {
            break;
        };
        let inner = &after[..end];
        if !inner.trim().is_empty() {
            out.push(inner);
        }
        rest = &after[end + 2..];
    }
    out
}

/// `fresh` with the highlights of `old` put back where their words are.
/// Returns the paragraph and how many highlights had no place.
fn carry_highlights(old: &str, fresh: &str) -> (String, u32) {
    let mut text = fresh.to_owned();
    let mut lost = 0;
    for h in highlights(old) {
        if text.contains(&format!("=={h}==")) {
            continue;
        }
        // The first plain occurrence, outside the highlights already there.
        let mut placed = false;
        let mut from = 0;
        while let Some(i) = text[from..].find(h) {
            let at = from + i;
            let before = text[..at].matches("==").count();
            if before.is_multiple_of(2) {
                text.replace_range(at..at + h.len(), &format!("=={h}=="));
                placed = true;
                break;
            }
            from = at + h.len();
        }
        if !placed {
            lost += 1;
        }
    }
    (text, lost)
}

/// Longest common subsequence of the keys: pairs (note index, page index).
fn lcs(a: &[String], b: &[String]) -> Vec<(usize, usize)> {
    let (n, m) = (a.len(), b.len());
    let mut t = vec![vec![0u32; m + 1]; n + 1];
    for i in (0..n).rev() {
        for j in (0..m).rev() {
            t[i][j] = if a[i] == b[j] && !a[i].is_empty() {
                t[i + 1][j + 1] + 1
            } else {
                t[i + 1][j].max(t[i][j + 1])
            };
        }
    }
    let (mut i, mut j) = (0, 0);
    let mut out = Vec::new();
    while i < n && j < m {
        if a[i] == b[j] && !a[i].is_empty() {
            out.push((i, j));
            i += 1;
            j += 1;
        } else if t[i + 1][j] >= t[i][j + 1] {
            i += 1;
        } else {
            j += 1;
        }
    }
    out
}

/// A rewritten paragraph shares at least this share of its words.
const SAME_PARAGRAPH: f64 = 0.5;

/// Merges a fresh fetch of the page into the note (see the module notes).
/// `current` is the note as it is; `fresh` is the note "Save as note"
/// would make now.
///
/// `fetched` holds the hashes of the page's paragraphs as fetched last
/// time ([`fetch_hashes`]); `None` for a note saved before they were kept.
pub fn merge(current: &str, fresh: &str, fetched: Option<&[String]>) -> WebRefresh {
    let fetched: Option<std::collections::HashSet<&str>> =
        fetched.map(|f| f.iter().map(String::as_str).collect());
    let (front, body) = split_front(current);
    let (fresh_front, fresh_body) = split_front(fresh);
    let front = refreshed_front(front, fresh_front);
    let note = blocks(body);
    let page = blocks(fresh_body);
    let note_keys: Vec<String> = note.iter().map(|b| key(b.text)).collect();
    let page_keys: Vec<String> = page.iter().map(|b| key(b.text)).collect();
    let mut pairs = lcs(&note_keys, &page_keys);
    pairs.push((note.len(), page.len()));

    let mut out = String::from(front.as_str());
    let mut r = WebRefresh {
        text: String::new(),
        changed: 0,
        added: 0,
        kept: 0,
        removed: 0,
        unplaced_highlights: 0,
        changes: Vec::new(),
    };
    let fresh_gap = |out: &mut String, text: &str| {
        out.push_str(text);
        out.push_str("\n\n");
    };
    let (mut i, mut j) = (0, 0);
    for (pi, pj) in pairs {
        // The gap: note paragraphs i..pi and page paragraphs j..pj.
        let page_words: Vec<Vec<String>> = (j..pj).map(|k| words(page[k].text)).collect();
        let mut next_page = j;
        for b in &note[i..pi] {
            if b.text.is_empty() {
                out.push_str(b.gap);
                continue;
            }
            let w = words(b.text);
            let found =
                (next_page..pj).find(|&q| overlap(&w, &page_words[q - j]) >= SAME_PARAGRAPH);
            match found {
                Some(q) => {
                    for add in &page[next_page..q] {
                        fresh_gap(&mut out, add.text);
                        r.note(ParagraphChangeKind::Added, None, Some(add.text));
                    }
                    let (text, lost) = carry_highlights(b.text, page[q].text);
                    fresh_gap(&mut out, &text);
                    r.note(ParagraphChangeKind::Changed, Some(b.text), Some(&text));
                    if lost > 0 {
                        r.unplaced_highlights += lost;
                        out.push_str(b.text);
                        out.push_str(b.gap);
                    }
                    next_page = q + 1;
                }
                None => {
                    let from_page = fetched
                        .as_ref()
                        .is_some_and(|f| f.contains(hash(b.text).as_str()));
                    if from_page && !marked(b.text) {
                        r.note(ParagraphChangeKind::Removed, Some(b.text), None);
                    } else {
                        out.push_str(b.text);
                        out.push_str(b.gap);
                        r.kept += 1;
                    }
                }
            }
        }
        for add in &page[next_page..pj] {
            fresh_gap(&mut out, add.text);
            r.note(ParagraphChangeKind::Added, None, Some(add.text));
        }
        if pi < note.len() {
            // Unchanged: the note's own version, highlights and all.
            out.push_str(note[pi].text);
            out.push_str(note[pi].gap);
        }
        i = pi + 1;
        j = pj + 1;
    }
    // One newline at the end, as the note had it.
    let had_end = body.ends_with('\n');
    let trimmed = out.trim_end_matches('\n').len();
    out.truncate(trimmed);
    if had_end || body.is_empty() {
        out.push('\n');
    }
    r.text = out;
    r
}

/// The note's front matter with the `saved` date of the fresh fetch; every
/// other property stays as the person has it.
fn refreshed_front(front: &str, fresh_front: &str) -> String {
    let saved = fresh_front
        .lines()
        .find(|l| l.starts_with("saved:"))
        .map(str::to_owned);
    match saved {
        Some(saved) if !front.is_empty() => front
            .split_inclusive('\n')
            .map(|l| {
                if l.starts_with("saved:") {
                    format!("{saved}\n")
                } else {
                    l.to_owned()
                }
            })
            .collect(),
        _ => front.to_owned(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const FRONT: &str = "---\nsource: https://example.org/a\nsite: example.org\nsaved: 2026-11-01\ntags: [biology]\n---\n";
    const FRESH_FRONT: &str =
        "---\nsource: https://example.org/a\nsite: example.org\nsaved: 2026-11-28\n---\n";

    /// A note saved before the fetch hashes were kept.
    fn m(current: &str, fresh: &str) -> WebRefresh {
        merge(current, fresh, None)
    }

    fn note(body: &str) -> String {
        format!("{FRONT}{body}")
    }

    /// The note after a merge: the fresh fetch's `saved` date.
    fn merged(body: &str) -> String {
        note(body).replace("2026-11-01", "2026-11-28")
    }

    fn page(body: &str) -> String {
        format!("{FRESH_FRONT}{body}")
    }

    #[test]
    fn an_unchanged_page_changes_nothing_but_the_date() {
        let body = "# Cells\n\nThe ==nucleus== holds DNA.\n\nMitochondria make energy.\n";
        let r = m(
            &note(body),
            &page("# Cells\n\nThe nucleus holds DNA.\n\nMitochondria make energy.\n"),
        );
        assert_eq!(r.paragraphs_differ(), 0);
        assert_eq!(r.kept, 0);
        assert_eq!(r.text, note(body).replace("2026-11-01", "2026-11-28"));
        // The person's own properties stay.
        assert!(r.text.contains("tags: [biology]"));
    }

    #[test]
    fn only_the_rewritten_paragraph_is_updated() {
        let r = m(
            &note(
                "# Cells\n\nThe ==nucleus== holds DNA.\n\nMitochondria make energy for the cell.\n",
            ),
            &page(
                "# Cells\n\nThe nucleus holds DNA.\n\nMitochondria make most energy for the cell.\n",
            ),
        );
        assert_eq!(r.changed, 1);
        assert_eq!(r.added, 0);
        assert!(r.text.contains("The ==nucleus== holds DNA."));
        assert!(
            r.text
                .contains("Mitochondria make most energy for the cell.")
        );
        assert!(!r.text.contains("make energy for the cell."));
    }

    #[test]
    fn highlights_move_with_their_words_into_the_new_version() {
        let r = m(
            &note("Ribosomes ==build proteins== from amino acids in the cytoplasm.\n"),
            &page("Ribosomes build proteins from amino acids in the cell's cytoplasm.\n"),
        );
        assert_eq!(r.changed, 1);
        assert_eq!(r.unplaced_highlights, 0);
        assert_eq!(
            r.text,
            merged("Ribosomes ==build proteins== from amino acids in the cell's cytoplasm.\n")
        );
    }

    #[test]
    fn a_highlight_whose_words_left_keeps_its_old_paragraph_next_to_the_new_one() {
        let r = m(
            &note("Ribosomes build proteins from ==amino acids== in the cytoplasm today.\n"),
            &page("Ribosomes build proteins from peptides in the cytoplasm today.\n"),
        );
        assert_eq!(r.changed, 1);
        assert_eq!(r.unplaced_highlights, 1);
        assert_eq!(
            r.text,
            merged(
                "Ribosomes build proteins from peptides in the cytoplasm today.\n\n\
                 Ribosomes build proteins from ==amino acids== in the cytoplasm today.\n"
            )
        );
    }

    #[test]
    fn new_paragraphs_go_in_at_their_place() {
        let r = m(
            &note("# Cells\n\nFirst part.\n\nLast part.\n"),
            &page("# Cells\n\nFirst part.\n\nA new middle part.\n\nLast part.\n"),
        );
        assert_eq!(r.added, 1);
        assert_eq!(
            r.text,
            merged("# Cells\n\nFirst part.\n\nA new middle part.\n\nLast part.\n")
        );
    }

    #[test]
    fn the_persons_own_writing_and_ink_stay_after_their_paragraph() {
        let body = "# Cells\n\nFirst part.\n\nMy own note about it.\n\n![[_ink/Cells-k7f3a2.svg]]\n\nLast part.\n";
        let r = m(
            &note(body),
            &page("# Cells\n\nFirst part, now longer.\n\nLast part.\n"),
        );
        assert_eq!(r.changed, 1);
        assert_eq!(r.kept, 2);
        assert!(r.text.contains("First part, now longer.\n\nMy own note"));
        assert!(
            r.text
                .contains("My own note about it.\n\n![[_ink/Cells-k7f3a2.svg]]\n\nLast part.")
        );
        let first = r.text.find("First part").unwrap();
        let own = r.text.find("My own note").unwrap();
        assert!(first < own);
    }

    #[test]
    fn a_removed_marked_paragraph_stays() {
        let r = m(
            &note("Intro.\n\nThis ==whole paragraph== is gone from the page.\n\nOutro.\n"),
            &page("Intro.\n\nOutro.\n"),
        );
        assert_eq!(r.kept, 1);
        assert!(r.text.contains("This ==whole paragraph== is gone"));
    }

    #[test]
    fn blank_lines_and_the_end_stay_as_written() {
        let body = "One.\n\n\n\nTwo.";
        let r = m(&note(body), &page("One.\n\nTwo.\n"));
        assert_eq!(r.text, note(body).replace("2026-11-01", "2026-11-28"));
    }

    #[test]
    fn arabic_paragraphs_compare_on_their_words() {
        let r = m(
            &note("تحتوي ==النواة== على الحمض النووي.\n"),
            &page("تحتوي النواة على الحمض النووي.\n"),
        );
        assert_eq!(r.paragraphs_differ(), 0);
        assert!(r.text.contains("==النواة=="));
    }

    #[test]
    fn a_paragraph_the_page_dropped_goes_when_it_came_from_the_page_and_is_unmarked() {
        let old_page = page("Intro.\n\nA paragraph the page later dropped.\n\nOutro.\n");
        let hashes = fetch_hashes(&old_page);
        assert_eq!(hashes.len(), 3);
        let current =
            note("Intro.\n\nA paragraph the page later dropped.\n\nMy own words here.\n\nOutro.\n");
        let r = merge(&current, &page("Intro.\n\nOutro.\n"), Some(&hashes));
        assert_eq!((r.removed, r.kept), (1, 1));
        assert_eq!(r.paragraphs_differ(), 1);
        assert_eq!(
            r.text,
            note("Intro.\n\nMy own words here.\n\nOutro.\n").replace("2026-11-01", "2026-11-28")
        );
    }

    #[test]
    fn a_dropped_paragraph_with_a_highlight_or_ink_stays() {
        let old_page = page("Intro.\n\nGone from the page now.\n\nOutro.\n");
        let hashes = fetch_hashes(&old_page);
        // Highlighted: same words, so the hash matches, but it is marked.
        let r = merge(
            &note("Intro.\n\nGone from the ==page== now.\n\nOutro.\n"),
            &page("Intro.\n\nOutro.\n"),
            Some(&hashes),
        );
        assert_eq!((r.removed, r.kept), (0, 1));
        assert!(r.text.contains("Gone from the ==page== now."));
    }

    #[test]
    fn without_stored_hashes_a_dropped_paragraph_stays() {
        let r = m(
            &note("Intro.\n\nGone from the page now.\n\nOutro.\n"),
            &page("Intro.\n\nOutro.\n"),
        );
        assert_eq!((r.removed, r.kept), (0, 1));
    }

    #[test]
    fn the_changes_list_each_paragraph_old_and_new_in_order() {
        use ParagraphChangeKind::*;
        let hashes = fetch_hashes(&page(
            "Intro.\n\nDropped from the page now.\n\nOutro text stays here.\n",
        ));
        let r = merge(
            &note("Intro.\n\nDropped from the page now.\n\nOutro text ==stays== here.\n"),
            &page("Intro.\n\nOutro text stays right here.\n\nA new closing line.\n"),
            Some(&hashes),
        );
        let got: Vec<(ParagraphChangeKind, Option<&str>, Option<&str>)> = r
            .changes
            .iter()
            .map(|c| (c.kind, c.old.as_deref(), c.new.as_deref()))
            .collect();
        assert_eq!(
            got,
            vec![
                (Removed, Some("Dropped from the page now."), None),
                (
                    Changed,
                    Some("Outro text ==stays== here."),
                    Some("Outro text ==stays== right here.")
                ),
                (Added, None, Some("A new closing line.")),
            ]
        );
        assert_eq!(r.paragraphs_differ() as usize, r.changes.len());
    }

    #[test]
    fn the_changes_list_is_capped_and_the_counts_are_not() {
        let body: String = (0..MAX_CHANGES + 20)
            .map(|i| format!("New paragraph number {i}.\n\n"))
            .collect();
        let r = m(&note("Intro.\n"), &page(&format!("Intro.\n\n{body}")));
        assert_eq!(r.added as usize, MAX_CHANGES + 20);
        assert_eq!(r.changes.len(), MAX_CHANGES);
    }
}
