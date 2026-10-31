// SPDX-License-Identifier: GPL-3.0-or-later

//! The schedule comment of the Obsidian Spaced Repetition plugin,
//! `<!--SR:!2026-10-29,4,270-->`: due date, interval in days and ease (SM-2,
//! in percent), one `!` block per card of a block (LRN-03, LRN-04).
//!
//! Inkstead writes it only in vaults where that plugin is installed and
//! enabled; elsewhere the comment is read once to import the schedule.

use std::ops::Range;
use std::path::Path;

/// One `!date,interval,ease` block.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SrSchedule {
    /// `YYYY-MM-DD`.
    pub due: String,
    pub interval: u32,
    /// SM-2 ease in percent (250 is 2.5).
    pub ease: u32,
}

/// The plugin's folder and id.
pub const PLUGIN_ID: &str = "obsidian-spaced-repetition";

/// Reads a whole `<!--SR:…-->` comment. Blocks that cannot be read are
/// skipped.
pub fn parse_comment(comment: &str) -> Vec<SrSchedule> {
    let Some(inner) = comment
        .trim()
        .strip_prefix("<!--SR:")
        .and_then(|s| s.strip_suffix("-->"))
    else {
        return Vec::new();
    };
    inner
        .split('!')
        .filter(|b| !b.trim().is_empty())
        .filter_map(|b| {
            let mut parts = b.trim().split(',');
            let due = parts.next()?.trim();
            chrono::NaiveDate::parse_from_str(due, "%Y-%m-%d").ok()?;
            let interval = parts.next()?.trim().parse().ok()?;
            let ease = parts.next()?.trim().parse().ok()?;
            Some(SrSchedule {
                due: due.to_owned(),
                interval,
                ease,
            })
        })
        .collect()
}

/// Writes the comment for `schedules`.
pub fn format_comment(schedules: &[SrSchedule]) -> String {
    let mut out = String::from("<!--SR:");
    for s in schedules {
        out.push_str(&format!("!{},{},{}", s.due, s.interval, s.ease));
    }
    out.push_str("-->");
    out
}

/// The SM-2 ease written for an FSRS difficulty (1 to 10):
/// `round(130 + (10 − difficulty) × 20)`, 130 to 350 (LRN-04 step 8).
pub fn ease_from_difficulty(difficulty: f64) -> u32 {
    (130.0 + (10.0 - difficulty) * 20.0)
        .round()
        .clamp(130.0, 350.0) as u32
}

/// The edit that puts `comment` in place of a block's schedule: the
/// existing comment's range, or an insertion on a new line after the
/// block. Returns the byte range to replace and the new text.
pub fn comment_edit(
    block_end: usize,
    existing: Option<&Range<usize>>,
    comment: &str,
) -> (Range<usize>, String) {
    match existing {
        Some(r) => (r.clone(), comment.to_owned()),
        None => (block_end..block_end, format!("\n{comment}")),
    }
}

/// True when the library is an Obsidian vault with the Spaced Repetition
/// plugin installed and enabled.
pub fn plugin_present(root: &Path) -> bool {
    let obsidian = root.join(".obsidian");
    if !obsidian.join("plugins").join(PLUGIN_ID).is_dir() {
        return false;
    }
    std::fs::read_to_string(obsidian.join("community-plugins.json"))
        .ok()
        .and_then(|s| serde_json::from_str::<Vec<String>>(&s).ok())
        .is_some_and(|ids| ids.iter().any(|id| id == PLUGIN_ID))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_and_writes_comments() {
        let c = "<!--SR:!2026-10-28,3,250!2026-11-02,8,270-->";
        let s = parse_comment(c);
        assert_eq!(
            s,
            [
                SrSchedule {
                    due: "2026-10-28".into(),
                    interval: 3,
                    ease: 250
                },
                SrSchedule {
                    due: "2026-11-02".into(),
                    interval: 8,
                    ease: 270
                }
            ]
        );
        assert_eq!(format_comment(&s), c);
        assert!(parse_comment("<!--SR:!bad,1,2-->").is_empty());
        assert!(parse_comment("<!-- other -->").is_empty());
    }

    #[test]
    fn ease_follows_difficulty() {
        assert_eq!(ease_from_difficulty(10.0), 130);
        assert_eq!(ease_from_difficulty(1.0), 310);
        assert_eq!(ease_from_difficulty(5.5), 220);
        assert_eq!(ease_from_difficulty(-20.0), 350);
    }

    #[test]
    fn finds_the_plugin() {
        let dir = tempfile::tempdir().unwrap();
        assert!(!plugin_present(dir.path()));
        std::fs::create_dir_all(dir.path().join(".obsidian/plugins").join(PLUGIN_ID)).unwrap();
        assert!(!plugin_present(dir.path()));
        std::fs::write(
            dir.path().join(".obsidian/community-plugins.json"),
            r#"["dataview","obsidian-spaced-repetition"]"#,
        )
        .unwrap();
        assert!(plugin_present(dir.path()));
    }
}
