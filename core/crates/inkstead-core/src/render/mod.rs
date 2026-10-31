// SPDX-License-Identifier: GPL-3.0-or-later

//! The render side of rich blocks (Q-MD-3). KaTeX and Mermaid run in one
//! hidden system web view per platform (see `tools/render-service/`); the
//! core decides the cache keys, keeps the results in app-private storage
//! and puts them into the reading view, which stays free of JavaScript.
//! Mermaid's SVG becomes a bitmap for the live editor through resvg.

pub mod cache;
pub mod settings;

use std::sync::{Arc, OnceLock};

use resvg::{tiny_skia, usvg};

/// Version of the render service and its pinned libraries. It is part of
/// every key, so new KaTeX or Mermaid output never mixes with old.
pub const RENDER_VERSION: &str = "katex-0.19.1+mermaid-12.2.0+1";

/// The largest bitmap [`svg_to_png`] makes, in pixels.
const MAX_PIXELS: f32 = 64.0 * 1024.0 * 1024.0;

/// What is rendered.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RenderKind {
    /// Inline math (`$x$`).
    InlineMath,
    /// Display math (`$$x$$` and `math` blocks).
    DisplayMath,
    Mermaid,
}

impl RenderKind {
    pub fn as_str(&self) -> &'static str {
        match self {
            RenderKind::InlineMath => "math-inline",
            RenderKind::DisplayMath => "math-display",
            RenderKind::Mermaid => "mermaid",
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        match s {
            "math-inline" | "math" | "inline" => Some(RenderKind::InlineMath),
            "math-display" | "display" => Some(RenderKind::DisplayMath),
            "mermaid" => Some(RenderKind::Mermaid),
            _ => None,
        }
    }
}

/// The cache key of one render: a hash of the kind, the source (trimmed),
/// the KaTeX macros (math only) and the theme (Mermaid only, `light`,
/// `dark` or `contrast`; KaTeX output takes the text color). 32 lowercase
/// hex digits after a letter for the kind (`m`, `d`).
pub fn render_key(kind: RenderKind, source: &str, macros: &str, theme: &str) -> String {
    let mut h = blake3::Hasher::new();
    h.update(RENDER_VERSION.as_bytes());
    h.update(&[0]);
    h.update(kind.as_str().as_bytes());
    h.update(&[0]);
    h.update(source.trim().as_bytes());
    h.update(&[0]);
    match kind {
        RenderKind::Mermaid => {
            h.update(theme.as_bytes());
        }
        _ => {
            h.update(macros.trim().as_bytes());
        }
    }
    let hex = crate::util::hex(&h.finalize().as_bytes()[..16]);
    let prefix = if kind == RenderKind::Mermaid {
        'd'
    } else {
        'm'
    };
    format!("{prefix}{hex}")
}

/// True for a key [`cache::Library::render_cache_get`] accepts: letters,
/// digits, `-` and `_`, at most 128 characters.
pub fn valid_key(key: &str) -> bool {
    !key.is_empty()
        && key.len() <= 128
        && key
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
}

fn fonts() -> Arc<usvg::fontdb::Database> {
    static DB: OnceLock<Arc<usvg::fontdb::Database>> = OnceLock::new();
    Arc::clone(DB.get_or_init(|| {
        let mut db = usvg::fontdb::Database::new();
        db.load_system_fonts();
        // Android keeps its fonts here; fontdb does not look there.
        for dir in ["/system/fonts", "/system/fonts/ohos"] {
            if std::path::Path::new(dir).is_dir() {
                db.load_fonts_dir(dir);
            }
        }
        db.set_sans_serif_family("Roboto");
        let fallback = db
            .faces()
            .all(|f| f.families.iter().all(|(n, _)| n != "Roboto"))
            .then(|| {
                db.faces()
                    .find(|f| f.families.iter().any(|(n, _)| n.contains("Sans")))
                    .and_then(|f| f.families.first().map(|(n, _)| n.clone()))
            })
            .flatten();
        if let Some(first) = fallback {
            db.set_sans_serif_family(first);
        }
        Arc::new(db)
    }))
}

/// Draws an SVG (a Mermaid diagram) to a PNG at `scale` (1 = one pixel per
/// SVG unit). Images that point outside the SVG are not loaded. Empty when
/// the SVG cannot be read or the bitmap would be too large.
pub fn svg_to_png(svg: &str, scale: f32) -> Vec<u8> {
    svg_to_png_in(svg, scale, None)
}

/// [`svg_to_png`] for a page SVG whose pictures are files next to it:
/// relative hrefs are loaded from `base` (an ink page's notebook folder),
/// but only when they stay inside it.
pub(crate) fn svg_to_png_in(svg: &str, scale: f32, base: Option<&std::path::Path>) -> Vec<u8> {
    svg_to_png_on(svg, scale, base, None)
}

/// [`svg_to_png_in`] with a picture (PNG) laid over the whole SVG in
/// multiply mode, stretched to its `(width, height)` in SVG units: white
/// paper takes the picture, and ink and the picture's dark parts both stay
/// visible. Used for an ink page on its PDF page. A picture that cannot be
/// read is left out.
pub(crate) fn svg_to_png_on(
    svg: &str,
    scale: f32,
    base: Option<&std::path::Path>,
    backdrop: Option<(&[u8], f64, f64)>,
) -> Vec<u8> {
    let base = base.map(std::path::Path::to_path_buf);
    let scale = if scale.is_finite() && scale > 0.0 {
        scale.min(16.0)
    } else {
        1.0
    };
    let options = usvg::Options {
        font_family: "sans-serif".to_owned(),
        fontdb: fonts(),
        image_href_resolver: usvg::ImageHrefResolver {
            resolve_data: usvg::ImageHrefResolver::default_data_resolver(),
            resolve_string: Box::new(move |href, opts| {
                let base = base.as_ref()?;
                let rel = crate::paths::normalize(href).ok()?;
                let path = crate::paths::fs_path(base, &rel);
                let bytes = crate::vault::files::read(&path).ok()?;
                let mime = match crate::paths::split_ext(&rel).1.map(str::to_lowercase) {
                    Some(e) if e == "png" => "image/png",
                    Some(e) if e == "jpg" || e == "jpeg" => "image/jpeg",
                    Some(e) if e == "gif" => "image/gif",
                    Some(e) if e == "webp" => "image/webp",
                    Some(e) if e == "svg" => "image/svg+xml",
                    _ => "",
                };
                (usvg::ImageHrefResolver::default_data_resolver())(mime, Arc::new(bytes), opts)
            }),
        },
        ..usvg::Options::default()
    };
    let Ok(tree) = usvg::Tree::from_str(svg, &options) else {
        return Vec::new();
    };
    let size = tree.size();
    let w = (size.width() * scale).ceil();
    let h = (size.height() * scale).ceil();
    if !(w >= 1.0 && h >= 1.0) || w * h > MAX_PIXELS {
        return Vec::new();
    }
    let Some(mut pixmap) = tiny_skia::Pixmap::new(w as u32, h as u32) else {
        return Vec::new();
    };
    resvg::render(
        &tree,
        tiny_skia::Transform::from_scale(scale, scale),
        &mut pixmap.as_mut(),
    );
    if let Some((png, width, height)) = backdrop
        && let Ok(picture) = tiny_skia::Pixmap::decode_png(png)
        && width > 0.0
        && height > 0.0
    {
        let sx = (width as f32 * scale) / picture.width() as f32;
        let sy = (height as f32 * scale) / picture.height() as f32;
        let paint = tiny_skia::PixmapPaint {
            blend_mode: tiny_skia::BlendMode::Multiply,
            quality: tiny_skia::FilterQuality::Bilinear,
            ..tiny_skia::PixmapPaint::default()
        };
        pixmap.draw_pixmap(
            0,
            0,
            picture.as_ref(),
            &paint,
            tiny_skia::Transform::from_scale(sx, sy),
            None,
        );
    }
    pixmap.encode_png().unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn keys_are_stable_and_distinct() {
        let a = render_key(RenderKind::InlineMath, "x^2", "", "light");
        assert_eq!(a, render_key(RenderKind::InlineMath, " x^2 ", "", "dark"));
        assert_ne!(a, render_key(RenderKind::DisplayMath, "x^2", "", "light"));
        assert_ne!(
            a,
            render_key(RenderKind::InlineMath, "x^2", "{\"\\\\R\":\"x\"}", "")
        );
        let d = render_key(RenderKind::Mermaid, "graph TD; A-->B", "", "light");
        assert_ne!(
            d,
            render_key(RenderKind::Mermaid, "graph TD; A-->B", "", "dark")
        );
        assert!(valid_key(&a) && valid_key(&d));
        assert_eq!(a.len(), 33);
        assert!(!valid_key("../x") && !valid_key(""));
    }

    #[test]
    fn svg_becomes_png() {
        let svg = r##"<svg xmlns="http://www.w3.org/2000/svg" width="20" height="10"><rect width="20" height="10" fill="#08B94E"/><image href="/etc/passwd" width="5" height="5"/></svg>"##;
        let png = svg_to_png(svg, 2.0);
        assert_eq!(&png[1..4], b"PNG");
        // Width 40, height 20 in the IHDR chunk.
        assert_eq!(u32::from_be_bytes(png[16..20].try_into().unwrap()), 40);
        assert_eq!(u32::from_be_bytes(png[20..24].try_into().unwrap()), 20);
        assert!(svg_to_png("not svg", 1.0).is_empty());
        let huge = r#"<svg xmlns="http://www.w3.org/2000/svg" width="100000" height="100000"/>"#;
        assert!(svg_to_png(huge, 1.0).is_empty());
    }
}
