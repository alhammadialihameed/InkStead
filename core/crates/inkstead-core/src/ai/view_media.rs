// SPDX-License-Identifier: GPL-3.0-or-later

//! Recordings and pictures as sources of a note's views (flow 14, S5):
//! "Recording · Transcript on this device" and "2 pictures · Text read
//! from them".
//!
//! A notebook's recordings give their transcripts, each passage anchored
//! at its moment. Pictures give the text read from them (the OCR file next
//! to the picture), else their alt text: image objects on a notebook's
//! pages, anchored at the page and the picture's box, and pictures embedded
//! in a Markdown note (`![alt](_media/x.png)`, `![[x.png]]`), anchored at
//! their line. A note without recordings or pictures reads as before, so
//! its views keep their version.

use super::Assistant;
use super::lock;
use super::sources::{Anchor, Segment, SourceKind};
use crate::ids::NotebookId;
use crate::library::Library;
use crate::objects::{self as obj, ObjectKind};
use crate::paths;
use crate::recognize::files;
use crate::tree::{ItemKind, LibraryItem};

/// What a media source is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum MediaKind {
    Recording,
    Picture,
}

/// A recording or picture of a note, with its text for the views.
pub(super) struct Media {
    pub kind: MediaKind,
    /// `recording:<audio path>` or `picture:<picture path>`.
    pub id: String,
    pub title: String,
    /// The recording's or picture's own item path.
    pub file: String,
    /// The path the passages point into: the recording, or the note
    /// (its page or line) for a picture.
    pub path: String,
    pub page_id: Option<String>,
    pub segments: Vec<Segment>,
}

const PICTURE_EXTS: [&str; 8] = [
    ".png", ".jpg", ".jpeg", ".heic", ".webp", ".tif", ".tiff", ".gif",
];

fn is_picture(path: &str) -> bool {
    let p = path.to_lowercase();
    PICTURE_EXTS.iter().any(|e| p.ends_with(e))
}

/// The text read from a picture file, all its pages joined; empty when it
/// was not read.
fn ocr_text(lib: &Library, picture: &str) -> String {
    let abs = paths::fs_path(lib.root(), picture);
    let Ok(Some(ocr)) = files::read_ocr(&files::ocr_path(&abs)) else {
        return String::new();
    };
    ocr.pages
        .iter()
        .map(|p| {
            p.words
                .iter()
                .map(|w| w.text.as_str())
                .collect::<Vec<_>>()
                .join(" ")
        })
        .filter(|t| !t.trim().is_empty())
        .collect::<Vec<_>>()
        .join("\n")
}

/// The pictures a Markdown text embeds: (line from 0, target, alt).
pub(super) fn markdown_pictures(text: &str) -> Vec<(u32, String, String)> {
    let mut out = markdown_embeds(text);
    out.retain(|(_, t, _)| is_picture(t));
    out
}

/// The recordings a Markdown text embeds (a voice note's `![[audio/…m4a]]`):
/// (line from 0, target).
pub(super) fn markdown_recordings(text: &str) -> Vec<(u32, String)> {
    markdown_embeds(text)
        .into_iter()
        .filter(|(_, t, _)| {
            let t = t.to_lowercase();
            t.ends_with(".m4a") || t.ends_with(".aac")
        })
        .map(|(n, t, _)| (n, t))
        .collect()
}

/// Every `![alt](target)` and `![[target|alt]]` of a Markdown text that is
/// not a web address: (line from 0, target, alt).
fn markdown_embeds(text: &str) -> Vec<(u32, String, String)> {
    let mut out = Vec::new();
    for (i, line) in text.lines().enumerate() {
        let n = u32::try_from(i).unwrap_or(u32::MAX);
        let mut rest = line;
        while let Some(start) = rest.find("![") {
            let after = &rest[start + 2..];
            if let Some(inner) = after.strip_prefix('[') {
                // `![[x.png]]` or `![[x.png|alt]]`
                let Some(end) = inner.find("]]") else { break };
                let (target, alt) = inner[..end].split_once('|').unwrap_or((&inner[..end], ""));
                out.push((n, target.trim().to_owned(), alt.trim().to_owned()));
                rest = &inner[end + 2..];
                continue;
            }
            let Some(close) = after.find("](") else { break };
            let alt = &after[..close];
            let tail = &after[close + 2..];
            let Some(end) = tail.find(')') else { break };
            let target = tail[..end]
                .trim()
                .trim_start_matches('<')
                .trim_end_matches('>');
            out.push((n, target.to_owned(), alt.trim().to_owned()));
            rest = &tail[end + 1..];
        }
    }
    out.retain(|(_, t, _)| !t.contains("://"));
    out
}

/// A picture link in a note at `note` resolved to an item path: relative
/// to the note's folder, else from the library's root.
fn resolve(lib: &Library, note: &str, target: &str) -> Option<String> {
    let target = target.replace("%20", " ");
    let near = paths::join(paths::parent(note), &target);
    [near, target]
        .into_iter()
        .filter_map(|p| paths::normalize(&p).ok())
        .find(|p| paths::fs_path(lib.root(), p).is_file())
}

impl Assistant {
    /// A recording as a source: its transcript, one segment per cue,
    /// anchored at its moment. No transcript yet gives no segments.
    fn recording_media(&self, audio: String, title: String) -> Media {
        let segments: Vec<Segment> = match self.lib.transcript(&audio) {
            Ok(Some(stored)) => stored
                .transcript
                .cues
                .iter()
                .map(|c| (c.start_ms, c.text()))
                .filter(|(_, t)| !t.trim().is_empty())
                .map(|(ms, text)| Segment {
                    text,
                    kind: SourceKind::Transcript,
                    anchor: Anchor::Time {
                        recording: audio.clone(),
                        ms: i64::try_from(ms).unwrap_or(i64::MAX),
                    },
                })
                .collect(),
            _ => Vec::new(),
        };
        Media {
            kind: MediaKind::Recording,
            id: format!("recording:{audio}"),
            title,
            file: audio.clone(),
            path: audio,
            page_id: None,
            segments,
        }
    }

    /// The recordings and pictures of the note at `item`, in that order.
    pub(super) fn media_of(&self, item: &LibraryItem) -> Vec<Media> {
        match item.kind {
            ItemKind::Notebook => self.notebook_media(item),
            ItemKind::Note | ItemKind::Text => self.markdown_media(item),
            _ => Vec::new(),
        }
    }

    fn notebook_media(&self, item: &LibraryItem) -> Vec<Media> {
        let Some(id) = item
            .notebook_id
            .as_deref()
            .and_then(|i| NotebookId::parse(i).ok())
        else {
            return Vec::new();
        };
        let Ok(book) = self.lib.open_notebook_shared(&id) else {
            return Vec::new();
        };
        let (recordings, pages) = {
            let b = lock(&book);
            (b.recordings(), b.pages())
        };
        let mut out = Vec::new();
        for (i, rec) in recordings.iter().enumerate() {
            let audio = paths::join(&paths::join(&item.path, crate::audio::DIR), &rec.file);
            let title = if rec.title.trim().is_empty() {
                format!("Recording {}", i + 1)
            } else {
                rec.title.trim().to_owned()
            };
            out.push(self.recording_media(audio, title));
        }
        for (index, page) in pages.iter().enumerate() {
            let Ok(objects) = lock(&book).open_page(&page.id).map(|p| p.objects()) else {
                continue;
            };
            for o in objects {
                if ObjectKind::of(&o) != ObjectKind::Image {
                    continue;
                }
                let Some(src) = obj::get_str(&o, "src") else {
                    continue;
                };
                let file = paths::join(&item.path, src);
                let mut text = ocr_text(&self.lib, &file);
                if text.trim().is_empty() {
                    text = obj::get_str(&o, "alt")
                        .unwrap_or_default()
                        .trim()
                        .to_owned();
                }
                let f = |k: &str| obj::get_f64(&o, k).unwrap_or(0.0);
                let bbox = [f("x"), f("y"), f("x") + f("w"), f("y") + f("h").max(0.0)];
                let page_id = page.id.as_str().to_owned();
                out.push(Media {
                    kind: MediaKind::Picture,
                    id: format!("picture:{file}"),
                    title: paths::name(src).to_owned(),
                    file,
                    path: item.path.clone(),
                    page_id: Some(page_id.clone()),
                    segments: if text.is_empty() {
                        Vec::new()
                    } else {
                        vec![Segment {
                            text,
                            kind: SourceKind::Ocr,
                            anchor: Anchor::Page {
                                page_id,
                                index: u32::try_from(index).unwrap_or(u32::MAX),
                                bbox: Some(bbox),
                            },
                        }]
                    },
                });
            }
        }
        out
    }

    fn markdown_media(&self, item: &LibraryItem) -> Vec<Media> {
        let Ok(note) = self.lib.open_note(&item.path) else {
            return Vec::new();
        };
        let text = note.text();
        let mut out: Vec<Media> = Vec::new();
        // Recordings first (a voice note's audio), as in a notebook.
        for (_, target) in markdown_recordings(&text) {
            let Some(file) = resolve(&self.lib, &item.path, &target) else {
                continue;
            };
            if !crate::speech::is_recording_path(&file) || out.iter().any(|m| m.file == file) {
                continue;
            }
            let n = out.len() + 1;
            out.push(self.recording_media(file, format!("Recording {n}")));
        }
        for (line, target, alt) in markdown_pictures(&text) {
            let Some(file) = resolve(&self.lib, &item.path, &target) else {
                continue;
            };
            if out.iter().any(|m| m.file == file) {
                continue;
            }
            let mut text = ocr_text(&self.lib, &file);
            if text.trim().is_empty() {
                text = alt;
            }
            out.push(Media {
                kind: MediaKind::Picture,
                id: format!("picture:{file}"),
                title: paths::name(&file).to_owned(),
                file,
                path: item.path.clone(),
                page_id: None,
                segments: if text.is_empty() {
                    Vec::new()
                } else {
                    vec![Segment {
                        text,
                        kind: SourceKind::Ocr,
                        anchor: Anchor::Line {
                            line,
                            heading: None,
                        },
                    }]
                },
            });
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pictures_in_markdown_are_found() {
        let text = "# Cells\n\n![A cell](_media/cell.png) and ![[scan.jpg|Lab sheet]]\n![web](https://x.example/a.png)\n![[Other note]]\n![x](<_media/my pic.webp>)\n";
        assert_eq!(
            markdown_pictures(text),
            vec![
                (2, "_media/cell.png".to_owned(), "A cell".to_owned()),
                (2, "scan.jpg".to_owned(), "Lab sheet".to_owned()),
                (5, "_media/my pic.webp".to_owned(), "x".to_owned()),
            ]
        );
    }
}
