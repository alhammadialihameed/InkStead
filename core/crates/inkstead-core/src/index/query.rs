// SPDX-License-Identifier: GPL-3.0-or-later

//! The search query syntax (ORG-10):
//!
//! | Syntax | Meaning |
//! |---|---|
//! | `cell membrane` | both words |
//! | `"light reaction"` | exact phrase |
//! | `cell OR membrane` | either (binds tighter than the implicit AND) |
//! | `-exam` | without the word (or `-"phrase"`) |
//! | `photo*` | prefix |
//! | `tag:#biology/cell` | with the tag or a tag below it |
//! | `path:Courses/Biology` | inside the folder |
//! | `kind:note`, `kind:notebook`, `kind:file` | kind (`type:` and `md`, `ink` work too) |
//! | `title:word` | the word in the title |
//! | `in:handwriting`, `in:scan`, `in:pdf`, `in:audio`, `in:text`, `in:title` | only hits from that source (M5) |
//!
//! Anything the parser does not understand is searched as plain words, so
//! a query never fails.

use super::sources::HitSource;
use crate::text::fold;
use crate::tree::ItemKind;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Term {
    /// Folded text (one word, or several for a phrase).
    pub text: String,
    pub prefix: bool,
    pub title_only: bool,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Query {
    /// All groups must match; within a group any term may.
    pub groups: Vec<Vec<Term>>,
    pub excluded: Vec<Term>,
    /// Tag keys (lowercase, no `#`).
    pub tags: Vec<String>,
    /// Folder item paths, lowercase.
    pub paths: Vec<String>,
    pub kinds: Vec<ItemKind>,
    /// `in:` sources; empty means all.
    pub sources: Vec<HitSource>,
}

impl Query {
    pub fn is_empty(&self) -> bool {
        self.groups.is_empty()
            && self.excluded.is_empty()
            && self.tags.is_empty()
            && self.paths.is_empty()
            && self.kinds.is_empty()
    }

    /// Folded words and phrases to highlight in snippets.
    pub fn highlight_terms(&self) -> Vec<String> {
        let mut out: Vec<String> = self
            .groups
            .iter()
            .flatten()
            .filter(|t| !t.title_only)
            .map(|t| t.text.clone())
            .collect();
        out.sort_by_key(|t| std::cmp::Reverse(t.len()));
        out.dedup();
        out
    }
}

#[derive(Debug, PartialEq)]
enum Token {
    Word {
        text: String,
        quoted: bool,
        negated: bool,
    },
    Or,
}

fn tokenize(input: &str) -> Vec<Token> {
    let chars: Vec<char> = input.chars().collect();
    let mut out = Vec::new();
    let mut i = 0;
    while i < chars.len() {
        if chars[i].is_whitespace() || chars[i] == '(' || chars[i] == ')' {
            i += 1;
            continue;
        }
        let mut negated = false;
        if chars[i] == '-' && i + 1 < chars.len() && !chars[i + 1].is_whitespace() {
            negated = true;
            i += 1;
        }
        let mut text = String::new();
        let mut quoted = false;
        while i < chars.len() && !chars[i].is_whitespace() && chars[i] != ')' && chars[i] != '(' {
            if chars[i] == '"' {
                quoted = true;
                i += 1;
                while i < chars.len() && chars[i] != '"' {
                    text.push(chars[i]);
                    i += 1;
                }
                i += 1;
                continue;
            }
            text.push(chars[i]);
            i += 1;
        }
        if text == "OR" && !quoted && !negated {
            out.push(Token::Or);
        } else if !text.is_empty() {
            out.push(Token::Word {
                text,
                quoted,
                negated,
            });
        }
    }
    out
}

fn has_word_chars(s: &str) -> bool {
    s.chars().any(char::is_alphanumeric)
}

/// Parses a query. Never fails.
pub fn parse(input: &str) -> Query {
    let mut q = Query::default();
    let mut pending_or = false;
    for token in tokenize(input) {
        let (text, quoted, negated) = match token {
            Token::Or => {
                pending_or = !q.groups.is_empty();
                continue;
            }
            Token::Word {
                text,
                quoted,
                negated,
            } => (text, quoted, negated),
        };
        let mut title_only = false;
        let mut body = text.as_str();
        if (!quoted || text.contains(':'))
            && let Some((key, value)) = text.split_once(':')
            && !value.is_empty()
        {
            match key.to_lowercase().as_str() {
                "tag" => {
                    let tag = crate::markdown::tag_key(value);
                    if !tag.is_empty() {
                        q.tags.push(tag.trim_end_matches('/').to_owned());
                    }
                    pending_or = false;
                    continue;
                }
                "path" | "folder" => {
                    let p = crate::text::nfc(value.trim_matches('/')).to_lowercase();
                    q.paths.push(p);
                    pending_or = false;
                    continue;
                }
                "kind" | "type" => {
                    let kind = match value.to_lowercase().as_str() {
                        "note" | "md" | "markdown" => Some(ItemKind::Note),
                        "notebook" | "ink" => Some(ItemKind::Notebook),
                        "file" => Some(ItemKind::File),
                        _ => None,
                    };
                    if let Some(kind) = kind {
                        q.kinds.push(kind);
                        pending_or = false;
                        continue;
                    }
                }
                "title" => {
                    title_only = true;
                    body = value;
                }
                "in" | "source" | "bron" | "مصدر" => {
                    if let Some(source) = HitSource::from_filter(value) {
                        if !q.sources.contains(&source) {
                            q.sources.push(source);
                        }
                        pending_or = false;
                        continue;
                    }
                }
                _ => {}
            }
        }
        let prefix = !quoted && body.ends_with('*') && body.len() > 1;
        let folded = fold(body.trim_end_matches('*'));
        if !has_word_chars(&folded) {
            pending_or = false;
            continue;
        }
        let term = Term {
            text: folded,
            prefix,
            title_only,
        };
        if negated {
            q.excluded.push(term);
            pending_or = false;
        } else if pending_or {
            if let Some(last) = q.groups.last_mut() {
                last.push(term);
            }
            pending_or = false;
        } else {
            q.groups.push(vec![term]);
        }
    }
    q
}

fn fts_term(t: &Term) -> String {
    let mut s = format!("\"{}\"", t.text.replace('"', "\"\""));
    if t.prefix {
        s.push('*');
    }
    if t.title_only {
        s = format!("title : {s}");
    }
    s
}

/// The FTS5 `MATCH` expression for the positive terms, or `None` when
/// there are none.
pub fn fts_match(q: &Query) -> Option<String> {
    if q.groups.is_empty() {
        return None;
    }
    let groups: Vec<String> = q
        .groups
        .iter()
        .map(|g| {
            if g.len() == 1 {
                fts_term(&g[0])
            } else {
                format!(
                    "({})",
                    g.iter().map(fts_term).collect::<Vec<_>>().join(" OR ")
                )
            }
        })
        .collect();
    Some(groups.join(" AND "))
}

fn quoted(t: &Term) -> String {
    let mut s = format!("\"{}\"", t.text.replace('"', "\"\""));
    if t.prefix {
        s.push('*');
    }
    s
}

fn grouped(q: &Query, term: &dyn Fn(&Term) -> String) -> String {
    let groups: Vec<String> = q
        .groups
        .iter()
        .map(|g| {
            if g.len() == 1 {
                term(&g[0])
            } else {
                let any: Vec<String> = g.iter().map(term).collect();
                format!("({})", any.join(" OR "))
            }
        })
        .collect();
    groups.join(" AND ")
}

/// The `MATCH` expression for recognized and spoken text (M5), or `None`
/// when there is nothing to look for there (no words, or `title:` words).
/// Without `alternatives` the engines' other readings are left out.
pub fn chunk_match(q: &Query, alternatives: bool) -> Option<String> {
    if q.groups.is_empty() || q.groups.iter().flatten().any(|t| t.title_only) {
        return None;
    }
    Some(grouped(q, &|t| {
        if alternatives {
            quoted(t)
        } else {
            format!("text : {}", quoted(t))
        }
    }))
}

/// The `MATCH` expression for the trigram table, which finds words inside
/// longer words ("kern" in "celkern"). `None` when a word is shorter than
/// three characters.
pub fn trigram_match(q: &Query) -> Option<String> {
    let mut terms = q.groups.iter().flatten();
    if q.groups.is_empty() || terms.any(|t| t.title_only || t.text.chars().count() < 3) {
        return None;
    }
    Some(grouped(q, &|t| {
        format!("\"{}\"", t.text.replace('"', "\"\""))
    }))
}

/// The FTS5 expression for the excluded terms, for recognized text.
pub fn chunk_excluded(q: &Query) -> Option<String> {
    if q.excluded.is_empty() {
        return None;
    }
    let any: Vec<String> = q.excluded.iter().map(quoted).collect();
    Some(any.join(" OR "))
}

/// The `MATCH` expression for the item table with every positive term
/// limited to one column (`title` or `body`), for `in:title` and
/// `in:text`.
pub fn fts_match_in(q: &Query, column: &str) -> Option<String> {
    if q.groups.is_empty() {
        return None;
    }
    Some(grouped(q, &|t| {
        let col = if t.title_only { "title" } else { column };
        format!("{col} : {}", quoted(t))
    }))
}

/// The FTS5 expression matching any excluded term.
pub fn fts_excluded(q: &Query) -> Option<String> {
    if q.excluded.is_empty() {
        return None;
    }
    Some(
        q.excluded
            .iter()
            .map(fts_term)
            .collect::<Vec<_>>()
            .join(" OR "),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn syntax() {
        let q = parse(
            r#"cell "light Reaction" photo* -exam tag:#Bio/Cell path:/Courses/Biology/ kind:note title:Plan"#,
        );
        assert_eq!(q.groups.len(), 4);
        assert_eq!(q.groups[1][0].text, "light reaction");
        assert!(q.groups[2][0].prefix);
        assert!(q.groups[3][0].title_only);
        assert_eq!(q.excluded[0].text, "exam");
        assert_eq!(q.tags, ["bio/cell"]);
        assert_eq!(q.paths, ["courses/biology"]);
        assert_eq!(q.kinds, [ItemKind::Note]);
        assert_eq!(
            fts_match(&q).unwrap(),
            r#""cell" AND "light reaction" AND "photo"* AND title : "plan""#
        );
        assert_eq!(fts_excluded(&q).unwrap(), r#""exam""#);

        let q = parse("cat OR dog fish");
        assert_eq!(fts_match(&q).unwrap(), r#"("cat" OR "dog") AND "fish""#);
        let q = parse(r##"tag:"#مادة/فصل" ( ) OR -"##);
        assert_eq!(q.tags, ["مادة/فصل"]);
        assert!(q.groups.is_empty());
        let q = parse("unknown:thing type:ink Café");
        assert_eq!(q.kinds, [ItemKind::Notebook]);
        assert_eq!(fts_match(&q).unwrap(), r#""unknown:thing" AND "cafe""#);
        assert!(parse("   ").is_empty());

        let q = parse("kern* in:handwriting in:audio cel");
        assert_eq!(q.sources, [HitSource::Handwriting, HitSource::Transcript]);
        assert_eq!(chunk_match(&q, true).unwrap(), r#""kern"* AND "cel""#);
        assert_eq!(
            chunk_match(&q, false).unwrap(),
            r#"text : "kern"* AND text : "cel""#
        );
        assert_eq!(trigram_match(&q).unwrap(), r#""kern" AND "cel""#);
        assert_eq!(trigram_match(&parse("ab cde")), None);
        assert_eq!(chunk_match(&parse("title:plan"), true), None);
        assert_eq!(
            fts_match_in(&parse("cell OR wall"), "body").unwrap(),
            r#"(body : "cell" OR body : "wall")"#
        );
        assert_eq!(chunk_excluded(&parse("a -exam")).unwrap(), r#""exam""#);
        // An unknown source is searched as a word.
        let q = parse("in:nowhere");
        assert!(q.sources.is_empty());
        assert_eq!(fts_match(&q).unwrap(), r#""in:nowhere""#);
    }
}
