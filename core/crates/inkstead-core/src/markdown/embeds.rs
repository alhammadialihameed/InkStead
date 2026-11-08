// SPDX-License-Identifier: GPL-3.0-or-later

//! Images embedded in a note (`![[photo.png|300]]`, `![alt](img/photo.png)`)
//! by their place in the text, so the editors can drag an image out of a
//! note (M9): to the other side of a split or to another app.

use super::links::{LinkKind, extract};

/// One embedded image. `start` and `end` cover the whole embed, in UTF-16
/// code units (`end` exclusive), like [`super::spans::MdSpan`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImageEmbed {
    /// The link target as written, for `Library::resolve_link`.
    pub target: String,
    pub start: u32,
    pub end: u32,
}

/// The MIME type of an image file by its name, or `None` when it is not
/// an image a note embeds.
pub fn image_mime_type(name: &str) -> Option<&'static str> {
    let ext = name.rsplit_once('.')?.1.to_ascii_lowercase();
    Some(match ext.as_str() {
        "png" => "image/png",
        "jpg" | "jpeg" => "image/jpeg",
        "gif" => "image/gif",
        "webp" => "image/webp",
        "heic" => "image/heic",
        "avif" => "image/avif",
        "bmp" => "image/bmp",
        "svg" => "image/svg+xml",
        _ => return None,
    })
}

fn utf16_len(s: &str) -> u32 {
    s.encode_utf16().count() as u32
}

/// Every embedded image of `text`, in order.
pub fn image_embeds(text: &str) -> Vec<ImageEmbed> {
    let mut out: Vec<ImageEmbed> = Vec::new();
    for link in extract(text).links {
        let Some(range) = link.target_range.clone() else {
            continue;
        };
        if !link.embed || image_mime_type(&link.target).is_none() {
            continue;
        }
        // The whole embed: back to its `![`, on to its `]]` or `)`.
        let Some(open) = text[..range.start].rfind("![") else {
            continue;
        };
        let close = match link.kind {
            LinkKind::Wiki => text[range.end..].find("]]").map(|i| range.end + i + 2),
            LinkKind::Markdown => text[range.end..].find(')').map(|i| range.end + i + 1),
        };
        let Some(close) = close else { continue };
        if text[open..close].contains('\n') {
            continue;
        }
        let start = utf16_len(&text[..open]);
        if out.iter().any(|e| e.start == start) {
            continue;
        }
        out.push(ImageEmbed {
            target: link.target,
            start,
            end: start + utf16_len(&text[open..close]),
        });
    }
    out
}

/// The embedded image the caret at `offset` (UTF-16) is on or touches.
pub fn image_embed_at(text: &str, offset: u32) -> Option<ImageEmbed> {
    image_embeds(text)
        .into_iter()
        .find(|e| e.start <= offset && offset <= e.end)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_wiki_and_markdown_images() {
        let text = "Intro\n\n![[photo.png|300]]\n\nSee ![a sketch](img/Sketch%201.JPG) and [[Other note]].\n![[notes.pdf]]\n";
        let e = image_embeds(text);
        assert_eq!(e.len(), 2, "{e:?}");
        assert_eq!(e[0].target, "photo.png");
        let units: Vec<u16> = text.encode_utf16().collect();
        let slice =
            |x: &ImageEmbed| String::from_utf16(&units[x.start as usize..x.end as usize]).unwrap();
        assert_eq!(slice(&e[0]), "![[photo.png|300]]");
        assert_eq!(e[1].target, "img/Sketch 1.JPG");
        assert_eq!(slice(&e[1]), "![a sketch](img/Sketch%201.JPG)");
    }

    #[test]
    fn finds_the_embed_at_the_caret() {
        let text = "😀 ![[a.webp]] text";
        // The emoji is two UTF-16 units: the embed starts at 3.
        assert_eq!(
            image_embed_at(text, 3).map(|e| e.target),
            Some("a.webp".to_owned())
        );
        assert_eq!(
            image_embed_at(text, 14).map(|e| (e.start, e.end)),
            Some((3, 14))
        );
        assert_eq!(image_embed_at(text, 1), None);
        assert_eq!(image_embed_at(text, 16), None);
        // Links and code are not images.
        assert!(image_embeds("[[a.png]] `![[b.png]]` [x](c.png)").is_empty());
    }

    #[test]
    fn knows_image_types() {
        assert_eq!(image_mime_type("A.PNG"), Some("image/png"));
        assert_eq!(image_mime_type("b.jpeg"), Some("image/jpeg"));
        assert_eq!(image_mime_type("c.svg"), Some("image/svg+xml"));
        assert_eq!(image_mime_type("d.pdf"), None);
        assert_eq!(image_mime_type("noext"), None);
    }
}
