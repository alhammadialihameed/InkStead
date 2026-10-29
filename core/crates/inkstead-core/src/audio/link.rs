// SPDX-License-Identifier: GPL-3.0-or-later

//! Time links (AUD-02): `[[Biology.ink/audio/r_….m4a#t=754|12:34]]`, a
//! wikilink to a recording with a W3C Media Fragments time, so other
//! programs can read it too.

use crate::error::{Error, Result};

/// A link to a moment in a recording.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TimeLink {
    /// Library path of the notebook, `Courses/Biology.ink`.
    pub notebook: String,
    pub rec: String,
    /// `m4a`, or `aac` for an imported ADTS file.
    pub ext: String,
    /// The moment, whole seconds in the link.
    pub at_ms: u64,
}

/// `12:34`, or `1:02:03` from an hour on.
pub fn clock_label(ms: u64) -> String {
    let s = ms / 1000;
    if s >= 3600 {
        format!("{}:{:02}:{:02}", s / 3600, s / 60 % 60, s % 60)
    } else {
        format!("{}:{:02}", s / 60, s % 60)
    }
}

fn bad() -> Error {
    Error::InvalidArgument("not a link to a moment in a recording".into())
}

/// Seconds in Media Fragments time: `754`, `754.5`, `npt:754`,
/// `12:34`, `0:12:34.5`. A range (`754,800`) counts from its start.
fn parse_time(text: &str) -> Option<u64> {
    let text = text.split(',').next()?;
    let text = text.strip_prefix("npt:").unwrap_or(text);
    let (whole, frac) = text.split_once('.').unwrap_or((text, ""));
    if frac.len() > 3 || !frac.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    let mut seconds: u64 = 0;
    let parts: Vec<&str> = whole.split(':').collect();
    if parts.len() > 3 {
        return None;
    }
    for (i, part) in parts.iter().enumerate() {
        if part.is_empty() || !part.bytes().all(|b| b.is_ascii_digit()) {
            return None;
        }
        let n: u64 = part.parse().ok()?;
        if i > 0 && n >= 60 {
            return None;
        }
        seconds = seconds.checked_mul(60)?.checked_add(n)?;
    }
    let ms = if frac.is_empty() {
        0
    } else {
        format!("{frac:0<3}").parse::<u64>().ok()?
    };
    seconds.checked_mul(1000)?.checked_add(ms)
}

impl TimeLink {
    /// The file's library path, `Courses/Biology.ink/audio/r_….m4a`.
    pub fn file_path(&self) -> String {
        format!("{}/{}/{}.{}", self.notebook, super::DIR, self.rec, self.ext)
    }

    /// The wikilink, with the time in whole seconds and a `m:ss` label.
    pub fn to_markdown(&self) -> Result<String> {
        super::check_id(&self.rec)?;
        if !self.notebook.ends_with(".ink")
            || crate::paths::normalize(&self.notebook).ok().as_deref() != Some(&self.notebook)
            || self.notebook.contains(['|', '[', ']', '#'])
            || !matches!(self.ext.as_str(), "m4a" | "aac")
        {
            return Err(bad());
        }
        Ok(format!(
            "[[{}#t={}|{}]]",
            self.file_path(),
            self.at_ms / 1000,
            clock_label(self.at_ms)
        ))
    }

    /// Reads a time link: the whole `[[…]]`, or just its target
    /// (`Biology.ink/audio/r_….m4a#t=754`).
    pub fn parse(link: &str) -> Result<Self> {
        let link = link.trim();
        let inner = match link.strip_prefix("[[") {
            Some(rest) => rest.strip_suffix("]]").ok_or_else(bad)?,
            None => link,
        };
        let target = inner.split_once('|').map_or(inner, |(t, _)| t);
        let (path, fragment) = target.split_once('#').ok_or_else(bad)?;
        let time = fragment
            .split('&')
            .find_map(|p| p.strip_prefix("t="))
            .ok_or_else(bad)?;
        let at_ms = parse_time(time).ok_or_else(bad)?;
        let (notebook, file) = path.rsplit_once("/audio/").ok_or_else(bad)?;
        let (rec, ext) = file.rsplit_once('.').ok_or_else(bad)?;
        let out = TimeLink {
            notebook: notebook.to_owned(),
            rec: rec.to_owned(),
            ext: ext.to_owned(),
            at_ms,
        };
        out.to_markdown()?;
        Ok(out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const REC: &str = "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E";

    #[test]
    fn builds_and_parses() {
        let link = TimeLink {
            notebook: "Biology.ink".into(),
            rec: REC.into(),
            ext: "m4a".into(),
            at_ms: 754_120,
        };
        let text = link.to_markdown().unwrap();
        assert_eq!(text, format!("[[Biology.ink/audio/{REC}.m4a#t=754|12:34]]"));
        let back = TimeLink::parse(&text).unwrap();
        assert_eq!(back.at_ms, 754_000);
        assert_eq!(back.notebook, "Biology.ink");
        assert_eq!(back.file_path(), format!("Biology.ink/audio/{REC}.m4a"));
        let deep = TimeLink {
            notebook: "Courses/Year 1/Biology.ink".into(),
            at_ms: 3_723_000,
            ..link
        };
        let text = deep.to_markdown().unwrap();
        assert!(text.ends_with("#t=3723|1:02:03]]"), "{text}");
        assert_eq!(TimeLink::parse(&text).unwrap(), deep);
    }

    #[test]
    fn reads_media_fragment_times() {
        let at = |t: &str| {
            TimeLink::parse(&format!("Bio.ink/audio/{REC}.m4a#t={t}"))
                .map(|l| l.at_ms)
                .ok()
        };
        assert_eq!(at("754.5"), Some(754_500));
        assert_eq!(at("npt:12:34"), Some(754_000));
        assert_eq!(at("0:12:34.25"), Some(754_250));
        assert_eq!(at("754,800"), Some(754_000));
        assert_eq!(at("12:75"), None);
        assert_eq!(at("-3"), None);
        assert_eq!(at("1.2345"), None);
        assert!(TimeLink::parse(&format!("[[Bio.ink/audio/{REC}.mp3#t=1]]")).is_err());
        assert!(TimeLink::parse(&format!("[[Bio/audio/{REC}.m4a#t=1]]")).is_err());
        assert!(TimeLink::parse("[[Bio.ink/audio/r_1.m4a#t=1]]").is_err());
        assert!(TimeLink::parse(&format!("[[../Bio.ink/audio/{REC}.m4a#t=1]]")).is_err());
    }
}
