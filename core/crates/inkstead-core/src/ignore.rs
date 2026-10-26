// SPDX-License-Identifier: GPL-3.0-or-later

//! `.inksteadignore`: names and paths the library hides, in a small subset
//! of the `.gitignore` syntax. See `docs/formats/library-format.md`.

use std::fs;
use std::path::Path;

use crate::library::INKSTEAD_DIR;
use crate::text::nfc;

/// Name of the ignore file, read from the library root and from
/// `.inkstead/`.
pub const IGNORE_FILE: &str = ".inksteadignore";

/// Patterns that always apply.
const DEFAULTS: &[&str] = &["Thumbs.db", "desktop.ini", "*.inkstead-tmp"];

#[derive(Clone, Debug)]
struct Pattern {
    glob: Vec<char>,
    /// Contains a `/`: matched against the whole path from the root.
    anchored: bool,
    dir_only: bool,
}

/// The ignore rules of one library.
#[derive(Clone, Debug, Default)]
pub struct IgnoreRules {
    patterns: Vec<Pattern>,
}

impl IgnoreRules {
    /// Reads `<root>/.inksteadignore` and `<root>/.inkstead/.inksteadignore`
    /// (both optional) on top of the defaults.
    pub fn load(root: &Path) -> Self {
        let mut text = DEFAULTS.join("\n");
        for path in [
            root.join(IGNORE_FILE),
            root.join(INKSTEAD_DIR).join(IGNORE_FILE),
        ] {
            if let Ok(more) = fs::read_to_string(&path) {
                text.push('\n');
                text.push_str(&more);
            }
        }
        Self::parse(&text)
    }

    pub fn parse(text: &str) -> Self {
        let patterns = text
            .lines()
            .map(str::trim)
            .filter(|l| !l.is_empty() && !l.starts_with('#') && !l.starts_with('!'))
            .map(|line| {
                let dir_only = line.ends_with('/');
                let line = line.trim_end_matches('/');
                let anchored = line.contains('/');
                Pattern {
                    glob: nfc(line.trim_start_matches('/')).chars().collect(),
                    anchored,
                    dir_only,
                }
            })
            .filter(|p| !p.glob.is_empty())
            .collect();
        IgnoreRules { patterns }
    }

    /// True when the item at `rel` (an item path) is hidden. Callers check
    /// each folder on the way down, so a hidden folder hides its contents.
    pub fn is_ignored(&self, rel: &str, is_dir: bool) -> bool {
        let name: Vec<char> = crate::paths::name(rel).chars().collect();
        let full: Vec<char> = rel.chars().collect();
        self.patterns.iter().any(|p| {
            (!p.dir_only || is_dir)
                && if p.anchored {
                    glob_match(&p.glob, &full)
                } else {
                    glob_match(&p.glob, &name)
                }
        })
    }
}

/// `*` matches within one path component, `**` across components, `?` one
/// character other than `/`.
fn glob_match(pattern: &[char], text: &[char]) -> bool {
    match pattern.first() {
        None => text.is_empty(),
        Some('*') if pattern.get(1) == Some(&'*') => {
            let rest = pattern[2..].strip_prefix(&['/']).unwrap_or(&pattern[2..]);
            (0..=text.len()).any(|i| glob_match(rest, &text[i..]))
        }
        Some('*') => {
            let rest = &pattern[1..];
            let mut i = 0;
            loop {
                if glob_match(rest, &text[i..]) {
                    return true;
                }
                if i == text.len() || text[i] == '/' {
                    return false;
                }
                i += 1;
            }
        }
        Some('?') => !text.is_empty() && text[0] != '/' && glob_match(&pattern[1..], &text[1..]),
        Some(&c) => !text.is_empty() && text[0] == c && glob_match(&pattern[1..], &text[1..]),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn patterns() {
        let rules = IgnoreRules::parse("# comment\n*.tmp\nbuild/\nnotes/private/*.md\n**/cache\n");
        assert!(rules.is_ignored("a/b/x.tmp", false));
        assert!(!rules.is_ignored("a/b/x.tmpl", false));
        assert!(rules.is_ignored("x/build", true));
        assert!(!rules.is_ignored("x/build", false));
        assert!(rules.is_ignored("notes/private/a.md", false));
        assert!(!rules.is_ignored("notes/private/sub/a.md", false));
        assert!(!rules.is_ignored("other/notes/private/a.md", false));
        assert!(rules.is_ignored("a/b/cache", true));
        assert!(rules.is_ignored("cache", true));
        let defaults = IgnoreRules::parse(&DEFAULTS.join("\n"));
        assert!(defaults.is_ignored("x/Thumbs.db", false));
    }
}
