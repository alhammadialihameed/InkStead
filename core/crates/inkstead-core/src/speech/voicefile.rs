// SPDX-License-Identifier: GPL-3.0-or-later

//! The Markdown of a voice notes conversation (AUD-07): one block per
//! message, each starting with an HTML comment that other editors do not
//! show.
//!
//! ```markdown
//! <!-- inkstead:voice id=v_01JBA2M7… at=2026-10-25T09:14:02.120Z dur=42.3 lang=nl model=small-q5_1 -->
//! ### Oct 25, 2026, 09:14
//! ![[audio/2026-10-25 091402.m4a]]
//!
//! Don't forget: the biology report is due Friday.
//! ```
//!
//! Only `std` is used here.

/// Start of a message comment.
const OPEN: &str = "<!-- inkstead:";
const CLOSE: &str = "-->";

/// One message block as it is in the file.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Block {
    /// `voice`, `text` or `photo` (others are kept as they are).
    pub kind: String,
    /// The comment's `key=value` pairs, in order.
    pub attrs: Vec<(String, String)>,
    /// The `###` line without the hashes.
    pub heading: String,
    /// The target of the `![[…]]` line after the heading.
    pub embed: Option<String>,
    /// Everything after that, trimmed: the transcript or the typed text.
    pub text: String,
    /// Byte range of the block in the file, from its comment to the next
    /// block (or the end).
    pub start: usize,
    pub end: usize,
}

impl Block {
    pub fn attr(&self, key: &str) -> Option<&str> {
        self.attrs
            .iter()
            .find(|(k, _)| k == key)
            .map(|(_, v)| v.as_str())
    }

    pub fn id(&self) -> &str {
        self.attr("id").unwrap_or_default()
    }

    pub fn set_attr(&mut self, key: &str, value: &str) {
        match self.attrs.iter_mut().find(|(k, _)| k == key) {
            Some((_, v)) => *v = value.to_owned(),
            None => self.attrs.push((key.to_owned(), value.to_owned())),
        }
    }

    /// The block's Markdown, ending with a newline.
    pub fn to_markdown(&self) -> String {
        let mut out = String::from(OPEN);
        out.push_str(&self.kind);
        for (k, v) in &self.attrs {
            out.push(' ');
            out.push_str(k);
            out.push('=');
            out.push_str(&quote(v));
        }
        out.push(' ');
        out.push_str(CLOSE);
        out.push('\n');
        if !self.heading.is_empty() {
            out.push_str("### ");
            out.push_str(&self.heading);
            out.push('\n');
        }
        if let Some(e) = &self.embed {
            out.push_str("![[");
            out.push_str(e);
            out.push_str("]]\n");
        }
        if !self.text.is_empty() {
            out.push('\n');
            out.push_str(&self.text);
            out.push('\n');
        }
        out
    }
}

fn quote(v: &str) -> String {
    if v.is_empty() || v.contains(|c: char| c.is_whitespace() || c == '"') || v.contains("--") {
        // `--` is broken up so a value can never close the comment.
        format!("\"{}\"", v.replace('"', "'").replace("--", "- -"))
    } else {
        v.to_owned()
    }
}

fn parse_attrs(text: &str) -> Vec<(String, String)> {
    let mut out = Vec::new();
    let mut rest = text.trim();
    while !rest.is_empty() {
        let Some(eq) = rest.find('=') else { break };
        let key = rest[..eq].trim().to_owned();
        let after = &rest[eq + 1..];
        let (value, next) = if let Some(q) = after.strip_prefix('"') {
            match q.find('"') {
                Some(end) => (q[..end].to_owned(), &q[end + 1..]),
                None => (q.to_owned(), ""),
            }
        } else {
            match after.find(char::is_whitespace) {
                Some(end) => (after[..end].to_owned(), &after[end..]),
                None => (after.to_owned(), ""),
            }
        };
        if !key.is_empty() && !key.contains(char::is_whitespace) {
            out.push((key, value));
        }
        rest = next.trim_start();
    }
    out
}

/// The comment of a line that starts a message: (kind, attributes).
fn comment(line: &str) -> Option<(String, Vec<(String, String)>)> {
    let inner = line.trim_end().strip_prefix(OPEN)?.strip_suffix(CLOSE)?;
    let (kind, rest) = inner.split_once(char::is_whitespace).unwrap_or((inner, ""));
    if kind.is_empty() || !kind.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-') {
        return None;
    }
    Some((kind.to_owned(), parse_attrs(rest)))
}

/// Byte offsets of the lines of `text`, with each line without its end.
fn lines(text: &str) -> Vec<(usize, &str)> {
    let mut out = Vec::new();
    let mut pos = 0;
    for line in text.split_inclusive('\n') {
        out.push((pos, line.trim_end_matches(['\n', '\r'])));
        pos += line.len();
    }
    out
}

/// The message blocks of a conversation, in file order. Text before the
/// first block (a title, front matter) belongs to no block.
pub fn parse(text: &str) -> Vec<Block> {
    let ls = lines(text);
    let starts: Vec<usize> = ls
        .iter()
        .enumerate()
        .filter(|(_, (_, l))| comment(l).is_some())
        .map(|(i, _)| i)
        .collect();
    let mut out = Vec::new();
    for (n, &first) in starts.iter().enumerate() {
        let last = starts.get(n + 1).copied().unwrap_or(ls.len());
        let (kind, attrs) = comment(ls[first].1).unwrap_or_default();
        let mut i = first + 1;
        let mut heading = String::new();
        if let Some((_, l)) = ls.get(i).filter(|_| i < last)
            && let Some(h) = l.strip_prefix("### ")
        {
            heading = h.trim().to_owned();
            i += 1;
        }
        let mut embed = None;
        if let Some((_, l)) = ls.get(i).filter(|_| i < last) {
            let t = l.trim();
            if let Some(target) = t.strip_prefix("![[").and_then(|r| r.strip_suffix("]]")) {
                embed = Some(target.to_owned());
                i += 1;
            }
        }
        let body: Vec<&str> = ls[i.min(last)..last].iter().map(|(_, l)| *l).collect();
        let end = ls.get(last).map_or(text.len(), |(p, _)| *p);
        out.push(Block {
            kind,
            attrs,
            heading,
            embed,
            text: body.join("\n").trim().to_owned(),
            start: ls[first].0,
            end,
        });
    }
    out
}

/// Puts a block's Markdown at `start..end` of `text`, with one blank line
/// before it (unless it opens the file) and after it (unless it ends the
/// file).
fn splice(text: &str, start: usize, end: usize, block: &str) -> String {
    let before = text[..start].trim_end_matches(['\n', '\r', ' ', '\t']);
    let after = text[end..].trim_start_matches(['\n', '\r']);
    let mut out = String::with_capacity(text.len() + block.len() + 4);
    out.push_str(before);
    if !before.is_empty() {
        out.push_str("\n\n");
    }
    out.push_str(block.trim_end_matches('\n'));
    out.push('\n');
    if !after.is_empty() {
        out.push('\n');
        out.push_str(after);
    }
    out
}

/// Adds `block` at its place by time: before the first block whose `at` is
/// later. Blocks without `at` are passed over.
pub fn insert(text: &str, block: &Block) -> String {
    let at = block.attr("at").unwrap_or_default();
    let blocks = parse(text);
    let pos = blocks
        .iter()
        .find(|b| b.attr("at").is_some_and(|a| !at.is_empty() && a > at))
        .map_or(text.len(), |b| b.start);
    splice(text, pos, pos, &block.to_markdown())
}

/// Replaces the block with `id`. `None` when there is none.
pub fn replace(text: &str, id: &str, block: &Block) -> Option<String> {
    let old = parse(text).into_iter().find(|b| b.id() == id)?;
    Some(splice(text, old.start, old.end, &block.to_markdown()))
}

/// Removes the block with `id`. `None` when there is none.
pub fn remove(text: &str, id: &str) -> Option<String> {
    let old = parse(text).into_iter().find(|b| b.id() == id)?;
    let before = text[..old.start].trim_end_matches(['\n', '\r', ' ', '\t']);
    let after = text[old.end..].trim_start_matches(['\n', '\r']);
    let mut out = before.to_owned();
    if !before.is_empty() && !after.is_empty() {
        out.push_str("\n\n");
    }
    out.push_str(after);
    if !out.is_empty() && !out.ends_with('\n') {
        out.push('\n');
    }
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn voice(id: &str, at: &str, text: &str) -> Block {
        Block {
            kind: "voice".into(),
            attrs: vec![
                ("id".into(), id.into()),
                ("at".into(), at.into()),
                ("dur".into(), "42.3".into()),
            ],
            heading: "Oct 25, 2026, 09:14".into(),
            embed: Some("audio/2026-10-25 091402.m4a".into()),
            text: text.into(),
            start: 0,
            end: 0,
        }
    }

    #[test]
    fn blocks_round_trip() {
        let b = voice(
            "v_1",
            "2026-10-25T09:14:02.000Z",
            "Don't forget: the report.",
        );
        let md = b.to_markdown();
        assert_eq!(
            md,
            "<!-- inkstead:voice id=v_1 at=2026-10-25T09:14:02.000Z dur=42.3 -->\n### Oct 25, 2026, 09:14\n![[audio/2026-10-25 091402.m4a]]\n\nDon't forget: the report.\n"
        );
        let file = format!("# Inbox\n\n{md}");
        let parsed = parse(&file);
        assert_eq!(parsed.len(), 1);
        let p = &parsed[0];
        assert_eq!(p.kind, "voice");
        assert_eq!(p.id(), "v_1");
        assert_eq!(p.heading, b.heading);
        assert_eq!(p.embed, b.embed);
        assert_eq!(p.text, b.text);
        assert_eq!(&file[p.start..p.end], md);
    }

    #[test]
    fn inserts_by_time_and_edits() {
        let mut text = String::from("# Inbox\n");
        text = insert(&text, &voice("v_b", "2026-10-25T10:00:00.000Z", "second"));
        text = insert(&text, &voice("v_c", "2026-10-25T11:00:00.000Z", ""));
        text = insert(
            &text,
            &voice("v_a", "2026-10-25T09:00:00.000Z", "first\n\nmore"),
        );
        let ids: Vec<String> = parse(&text).iter().map(|b| b.id().to_owned()).collect();
        assert_eq!(ids, ["v_a", "v_b", "v_c"]);
        assert!(text.starts_with("# Inbox\n\n<!-- inkstead:voice id=v_a"));
        assert!(text.contains("first\n\nmore\n\n<!-- inkstead:voice id=v_b"));
        assert_eq!(parse(&text)[0].text, "first\n\nmore");
        let mut c = parse(&text)[2].clone();
        c.text = "third".into();
        c.set_attr("lang", "nl");
        text = replace(&text, "v_c", &c).unwrap();
        assert_eq!(parse(&text)[2].text, "third");
        assert_eq!(parse(&text)[2].attr("lang"), Some("nl"));
        assert!(text.ends_with("third\n"));
        text = remove(&text, "v_b").unwrap();
        let ids: Vec<String> = parse(&text).iter().map(|b| b.id().to_owned()).collect();
        assert_eq!(ids, ["v_a", "v_c"]);
        assert!(!text.contains("\n\n\n"));
        assert!(remove(&text, "v_x").is_none());
        text = remove(&text, "v_a").unwrap();
        text = remove(&text, "v_c").unwrap();
        assert_eq!(text, "# Inbox\n");
    }

    #[test]
    fn odd_input() {
        // A text message with no heading or embed, quoted values, and an
        // ordinary comment that is not a message.
        let text =
            "<!-- not a message -->\n<!-- inkstead:text id=v_t note=\"a b\" -->\nJust text\n";
        let blocks = parse(text);
        assert_eq!(blocks.len(), 1);
        assert_eq!(blocks[0].attr("note"), Some("a b"));
        assert_eq!(blocks[0].text, "Just text");
        assert_eq!(blocks[0].heading, "");
        let mut b = blocks[0].clone();
        b.set_attr("x", "a--b");
        assert!(!b.to_markdown().contains("a--b"));
        assert_eq!(
            insert("", &b).lines().next().unwrap(),
            b.to_markdown().lines().next().unwrap()
        );
    }
}
