// SPDX-License-Identifier: GPL-3.0-or-later

//! Cleaning free text before it goes into a crash report (PLT-14): panic
//! messages, exception reasons and stack frames. Quoted text, paths, web
//! addresses, email addresses and long identifiers are replaced, so note
//! content, file names, user ids and device ids stay on the device.
//!
//! Log lines don't come through here: they are built from event names and
//! error codes only (see [`event_name`] and [`error_code`]).

/// The longest text kept from one message or frame.
pub const MAX_LINE: usize = 300;

/// File extensions of source code. A path to one of these in a stack frame
/// keeps its base name and line (`library.rs:120`), which is ours, not the
/// user's; every other path becomes a hash.
const CODE_EXTENSIONS: &[&str] = &[
    "rs", "swift", "kt", "java", "ets", "ts", "js", "c", "cc", "cpp", "h", "hpp", "m", "mm",
];

/// Cleans one line of free text.
pub fn scrub(text: &str) -> String {
    let unquoted = scrub_quotes(text);
    let words: Vec<&str> = unquoted.split(' ').collect();
    let mut out = String::with_capacity(unquoted.len());
    let mut i = 0;
    while i < words.len() {
        if i > 0 {
            out.push(' ');
        }
        // A path may hold spaces (`/Notes/My Diary.md`): it runs on to the
        // last word within reach that still looks like part of it.
        let end = if starts_path(words[i]) {
            path_end(&words, i)
        } else {
            i
        };
        out.push_str(&scrub_word(&words[i..=end].join(" ")));
        i = end + 1;
    }
    truncate(out.trim(), MAX_LINE)
}

fn starts_path(word: &str) -> bool {
    (word.contains('/') || word.contains('\\')) && !word.contains("://")
}

/// The last word of a path that starts at `start`: the furthest of the next
/// eight words that has a slash or a file extension, or that closes the
/// bracket the path opened with.
fn path_end(words: &[&str], start: usize) -> usize {
    let opener = words[start].chars().next().and_then(|c| match c {
        '(' => Some(')'),
        '[' => Some(']'),
        '{' => Some('}'),
        _ => None,
    });
    let mut end = start;
    for (k, w) in words.iter().enumerate().skip(start + 1).take(8) {
        if w.contains("://") {
            break;
        }
        if let Some(close) = opener
            && !words[start].contains(close)
            && w.contains(close)
        {
            return k;
        }
        if w.contains('/') || w.contains('\\') || looks_like_file(w) {
            end = k;
        }
    }
    end
}

/// `Diary.md`, `Diary.md:12`, `scan.pdf),`: a name with a short extension.
fn looks_like_file(word: &str) -> bool {
    let w = word.trim_end_matches([')', ']', '}', ',', ';', '\'', '`']);
    let w = w.trim_end_matches(|c: char| c == ':' || c.is_ascii_digit());
    match w.rsplit_once('.') {
        Some((stem, ext)) => {
            !stem.is_empty()
                && (1..=5).contains(&ext.len())
                && ext.bytes().all(|b| b.is_ascii_alphanumeric())
                && ext.bytes().any(|b| b.is_ascii_alphabetic())
        }
        None => false,
    }
}

/// An event name for the log: letters, digits, `.`, `_`, `-` and `:`, at
/// most 64 of them. It ends at the first other character, so a log line
/// can't carry text after it.
pub fn event_name(event: &str) -> String {
    let clean: String = event
        .chars()
        .take_while(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-' | ':'))
        .take(64)
        .collect();
    if clean.is_empty() {
        "event".to_owned()
    } else {
        scrub_word(&clean)
    }
}

/// A short device fact (OS version, device model): letters, digits, spaces
/// and `,._()+-`, at most 64 of them. No id rule here: `sdk_gphone64_arm64`
/// or `iPad14,1` is a model name, and nothing personal fits in it.
pub fn plain(text: &str) -> String {
    text.chars()
        .filter(|c| {
            c.is_ascii_alphanumeric() || matches!(c, ' ' | ',' | '.' | '_' | '(' | ')' | '+' | '-')
        })
        .take(64)
        .collect::<String>()
        .trim()
        .to_owned()
}

/// An error code (UI-17) such as `SYNC-003`: two to eight capitals, a dash
/// and three digits. Anything else is not a code.
pub fn error_code(code: &str) -> Option<String> {
    let (head, tail) = code.trim().split_once('-')?;
    let ok = (2..=8).contains(&head.len())
        && head.bytes().all(|b| b.is_ascii_uppercase())
        && tail.len() == 3
        && tail.bytes().all(|b| b.is_ascii_digit());
    ok.then(|| format!("{head}-{tail}"))
}

/// A short, stable stand-in for a path: the first eight hex digits of its
/// BLAKE3 hash. The same path gives the same hash within one report.
pub fn path_hash(path: &str) -> String {
    let hash = blake3::hash(path.as_bytes());
    format!("<path:{}>", crate::util::hex(&hash.as_bytes()[..4]))
}

fn truncate(text: &str, max: usize) -> String {
    if text.len() <= max {
        return text.to_owned();
    }
    let mut end = max;
    while !text.is_char_boundary(end) {
        end -= 1;
    }
    format!("{}…", &text[..end])
}

/// Replaces everything between double quotes (straight, curly or
/// guillemets). A quoted path becomes its hash, other quoted text `<text>`.
fn scrub_quotes(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut chars = text.chars().peekable();
    while let Some(c) = chars.next() {
        let close = match c {
            '"' => '"',
            '“' => '”',
            '«' => '»',
            '„' => '“',
            _ => {
                out.push(c);
                continue;
            }
        };
        let mut inner = String::new();
        let mut closed = false;
        while let Some(d) = chars.next() {
            if d == '\\' {
                if let Some(e) = chars.next() {
                    inner.push(e);
                }
                continue;
            }
            if d == close || (close == '“' && d == '”') {
                closed = true;
                break;
            }
            inner.push(d);
        }
        out.push(c);
        if looks_like_path(&inner) {
            out.push_str(&path_hash(&inner));
        } else if !inner.is_empty() {
            out.push_str("<text>");
        }
        if closed {
            out.push(close);
        }
    }
    out
}

fn looks_like_path(text: &str) -> bool {
    text.starts_with('/')
        || text.starts_with('~')
        || text.starts_with("./")
        || text.starts_with("../")
        || text.contains('\\')
        || text.as_bytes().get(1) == Some(&b':') && text.as_bytes().get(2) == Some(&b'\\')
        || (text.contains('/') && !text.contains(' '))
}

/// Cleans one space-separated word.
fn scrub_word(word: &str) -> String {
    if word.is_empty() || word.starts_with('<') && word.ends_with('>') {
        return word.to_owned();
    }
    // Keep punctuation around the word, as in `(at /a/b.rs:1)` or `x,`.
    let start = word
        .find(|c: char| !matches!(c, '(' | '[' | '{' | '`' | '\''))
        .unwrap_or(word.len());
    let end = word
        .rfind(|c: char| !matches!(c, ')' | ']' | '}' | ',' | ';' | '`' | '\''))
        .map_or(start, |i| {
            i + word[i..].chars().next().map_or(1, char::len_utf8)
        });
    if start >= end {
        return word.to_owned();
    }
    let (pre, core, post) = (&word[..start], &word[start..end], &word[end..]);
    let core = if core.contains("://") {
        "<url>".to_owned()
    } else if core.contains('@') && core.contains('.') && !core.starts_with('@') {
        "<email>".to_owned()
    } else if core.contains('/') || core.contains('\\') {
        source_file(core).unwrap_or_else(|| path_hash(core))
    } else if is_mangled(core) {
        // A mangled symbol (`$s8Inkstead…`, `_ZN…`, `_R…`) is code, and the
        // server demangles it.
        core.to_owned()
    } else {
        scrub_ids(core)
    };
    format!("{pre}{core}{post}")
}

fn is_mangled(word: &str) -> bool {
    ["$s", "_$s", "$S", "_$S", "_ZN", "_ZL", "_R"]
        .iter()
        .any(|p| word.starts_with(p))
        && word
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'$' | b'_' | b'.'))
}

/// `…/src/library.rs:120:5` → `library.rs:120:5` for source code.
fn source_file(path: &str) -> Option<String> {
    let name = path.rsplit(['/', '\\']).next()?;
    let file = name.split(':').next()?;
    let ext = file.rsplit_once('.')?.1;
    let rest = &name[file.len()..];
    let line_ok = rest
        .split(':')
        .skip(1)
        .all(|n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit()));
    (CODE_EXTENSIONS.contains(&ext) && line_ok).then(|| name.to_owned())
}

/// Replaces runs of letters and digits that look like identifiers: 16 or
/// more characters with both letters and digits (ULIDs, UUIDs, hashes,
/// keys), and Inkstead's prefixed ids such as `d-01J…`. Hex addresses with
/// `0x` stay, the server needs them to symbolicate.
fn scrub_ids(word: &str) -> String {
    let mut out = String::with_capacity(word.len());
    let mut run = String::new();
    let flush = |run: &mut String, out: &mut String| {
        if is_identifier(run) {
            out.push_str("<id>");
        } else {
            out.push_str(run);
        }
        run.clear();
    };
    for c in word.chars() {
        if c.is_ascii_alphanumeric() || c == '-' || c == '_' {
            run.push(c);
        } else {
            flush(&mut run, &mut out);
            out.push(c);
        }
    }
    flush(&mut run, &mut out);
    out
}

fn is_identifier(run: &str) -> bool {
    if run.starts_with("0x") {
        return false;
    }
    let body: String = run.chars().filter(char::is_ascii_alphanumeric).collect();
    let letters = body.bytes().any(|b| b.is_ascii_alphabetic());
    let digits = body.bytes().filter(u8::is_ascii_digit).count();
    // Inkstead's ids: one letter, a dash and a ULID (`d-01J…`).
    let prefixed = run.len() > 2 && run.as_bytes()[1] == b'-' && body.len() >= 17;
    prefixed || (body.len() >= 16 && letters && digits >= 2)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn quoted_text_and_paths_go() {
        let s = scrub(r#"called `Result::unwrap()` on an `Err` value: NotFound("Zebra diary")"#);
        assert!(!s.contains("Zebra"), "{s}");
        assert!(s.contains("NotFound(\"<text>\")"), "{s}");
        let s = scrub(r#"Io { path: "/Users/kim/Notes/Plan.md", source: Os { code: 2 } }"#);
        assert!(!s.contains("Plan") && !s.contains("kim"), "{s}");
        assert!(s.contains("<path:"), "{s}");
        let s = scrub("could not open /var/mobile/Containers/Data/Secret.md now");
        assert!(!s.contains("Secret"), "{s}");
        let s = scrub("“Zebra” and «Zebra» and „Zebra“");
        assert!(!s.contains("Zebra"), "{s}");
    }

    #[test]
    fn code_frames_keep_their_line() {
        assert_eq!(
            scrub("at /Users/ali/src/inkstead-core/src/library.rs:120:5"),
            "at library.rs:120:5"
        );
        assert_eq!(
            scrub("org.inkstead.app.MainActivity.onCreate(MainActivity.kt:12)"),
            "org.inkstead.app.MainActivity.onCreate(MainActivity.kt:12)"
        );
        let s = scrub("at /a/b/My Secret Notes.md:1 then");
        assert!(s.starts_with("at <path:") && s.ends_with(" then"), "{s}");
        assert!(!s.contains("Secret"), "{s}");
        let s = scrub("Inkstead + 12 (/Users/kim/My Library) done");
        assert!(!s.contains("Library") && s.ends_with(") done"), "{s}");
    }

    #[test]
    fn ids_addresses_and_mail_go() {
        let s =
            scrub("device d-01JABCDEFGHJKMNPQRSTVWXYZ0 user 3f2a9c1e-77aa-4b1c-9d2e-0a1b2c3d4e5f");
        assert_eq!(s, "device <id> user <id>");
        assert_eq!(
            scrub("0x0000000104a8c000 Inkstead + 1234"),
            "0x0000000104a8c000 Inkstead + 1234"
        );
        assert_eq!(
            scrub("mail kim@example.org or https://sync.example.org/x"),
            "mail <email> or <url>"
        );
        assert_eq!(
            scrub("inkstead_core::crash::tests"),
            "inkstead_core::crash::tests"
        );
    }

    #[test]
    fn log_parts_are_names_and_codes() {
        assert_eq!(event_name("sync.started"), "sync.started");
        assert_eq!(event_name("open My Diary.md"), "open");
        assert_eq!(event_name(""), "event");
        assert_eq!(error_code("SYNC-003").as_deref(), Some("SYNC-003"));
        assert_eq!(error_code("sync-003"), None);
        assert_eq!(error_code("Zebra"), None);
        assert_eq!(
            plain("Google sdk_gphone64_arm64"),
            "Google sdk_gphone64_arm64"
        );
        assert_eq!(plain("iPad14,1 /Users/kim"), "iPad14,1 Userskim");
    }

    #[test]
    fn long_text_is_cut() {
        let s = scrub(&"word ".repeat(200));
        assert!(s.len() <= MAX_LINE + 3);
    }
}
