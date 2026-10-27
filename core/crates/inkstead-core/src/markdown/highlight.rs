// SPDX-License-Identifier: GPL-3.0-or-later

//! Code highlighting (MD-15) with syntect (pure-Rust regex) and the extra
//! grammars of two-face. The editor gets typed color ranges; the reading
//! view gets HTML with classes and one style sheet for the light theme
//! ("InspiredGitHub") and the dark one ("base16-ocean.dark").

use std::sync::OnceLock;

use syntect::easy::HighlightLines;
use syntect::highlighting::{FontStyle, Theme, ThemeSet};
use syntect::html::{ClassStyle, ClassedHTMLGenerator, css_for_theme_with_class_style};
use syntect::parsing::{SyntaxReference, SyntaxSet};
use syntect::util::LinesWithEndings;

/// Light theme name.
pub const LIGHT_THEME: &str = "InspiredGitHub";
/// Dark theme name.
pub const DARK_THEME: &str = "base16-ocean.dark";
/// Class prefix in the reading view.
const CLASS_PREFIX: &str = "hl-";

/// A colored range of a code block, in UTF-16 code units from the start
/// of the code. `color` is `#RRGGBB` (or `#RRGGBBAA`).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CodeSpan {
    pub start: u32,
    pub end: u32,
    pub color: String,
    pub bold: bool,
    pub italic: bool,
}

fn syntaxes() -> &'static SyntaxSet {
    static SET: OnceLock<SyntaxSet> = OnceLock::new();
    SET.get_or_init(two_face::syntax::extra_newlines)
}

fn themes() -> &'static ThemeSet {
    static SET: OnceLock<ThemeSet> = OnceLock::new();
    SET.get_or_init(ThemeSet::load_defaults)
}

fn theme(dark: bool) -> &'static Theme {
    let set = themes();
    let name = if dark { DARK_THEME } else { LIGHT_THEME };
    set.themes
        .get(name)
        .or_else(|| set.themes.values().next())
        .expect("syntect ships default themes")
}

/// Names people write after the fence that the grammars do not know by
/// that token.
const ALIASES: &[(&str, &str)] = &[
    ("js", "JavaScript"),
    ("javascript", "JavaScript"),
    ("jsx", "JavaScript (Babel)"),
    ("ts", "TypeScript"),
    ("typescript", "TypeScript"),
    ("tsx", "TypeScriptReact"),
    ("arkts", "TypeScript"),
    ("ets", "TypeScript"),
    ("py", "Python"),
    ("python3", "Python"),
    ("sh", "Bourne Again Shell (bash)"),
    ("bash", "Bourne Again Shell (bash)"),
    ("shell", "Bourne Again Shell (bash)"),
    ("zsh", "Bourne Again Shell (bash)"),
    ("console", "Bourne Again Shell (bash)"),
    ("c++", "C++"),
    ("cpp", "C++"),
    ("c#", "C#"),
    ("csharp", "C#"),
    ("cs", "C#"),
    ("kt", "Kotlin"),
    ("kotlin", "Kotlin"),
    ("rs", "Rust"),
    ("rust", "Rust"),
    ("golang", "Go"),
    ("objc", "Objective-C"),
    ("objective-c", "Objective-C"),
    ("yml", "YAML"),
    ("md", "Markdown"),
    ("asm", "x86_64 Assembly"),
    ("assembly", "x86_64 Assembly"),
    ("nasm", "x86_64 Assembly"),
    ("rb", "Ruby"),
    ("tex", "LaTeX"),
    ("latex", "LaTeX"),
    ("dockerfile", "Dockerfile"),
    ("make", "Makefile"),
    ("vue", "Vue Component"),
    ("svelte", "Svelte"),
    ("sql", "SQL"),
    ("html", "HTML"),
    ("xml", "XML"),
    ("json", "JSON"),
    ("diff", "Diff"),
];

/// The grammar for a fence language, or `None` for plain text.
fn syntax_for(lang: &str) -> Option<&'static SyntaxReference> {
    let set = syntaxes();
    let lang = lang.trim().trim_start_matches('{').trim_end_matches('}');
    let lang = lang.trim_start_matches('.');
    if lang.is_empty() {
        return None;
    }
    let lower = lang.to_lowercase();
    if let Some((_, name)) = ALIASES.iter().find(|(a, _)| *a == lower)
        && let Some(s) = set.find_syntax_by_name(name)
    {
        return Some(s);
    }
    set.find_syntax_by_token(&lower)
        .or_else(|| set.find_syntax_by_token(lang))
        .or_else(|| {
            set.syntaxes()
                .iter()
                .find(|s| s.name.to_lowercase() == lower)
        })
        .filter(|s| s.name != "Plain Text")
}

/// True when the fence language has a grammar.
pub fn has_language(lang: &str) -> bool {
    syntax_for(lang).is_some()
}

/// Names of every grammar, sorted, for the language picker.
pub fn languages() -> Vec<String> {
    let mut names: Vec<String> = syntaxes()
        .syntaxes()
        .iter()
        .filter(|s| !s.hidden && s.name != "Plain Text")
        .map(|s| s.name.clone())
        .collect();
    names.sort_by_key(|n| n.to_lowercase());
    names.dedup();
    names
}

fn hex(c: syntect::highlighting::Color) -> String {
    if c.a == 0xFF {
        format!("#{:02X}{:02X}{:02X}", c.r, c.g, c.b)
    } else {
        format!("#{:02X}{:02X}{:02X}{:02X}", c.r, c.g, c.b, c.a)
    }
}

/// Color ranges for `code` in the language `lang`. Lines `first_line` to
/// `last_line` (from 0, both included) get ranges; `last_line` below
/// `first_line` means to the end. Earlier lines are parsed for state but
/// give no ranges, so a very long block can be done in parts. Unknown
/// languages give no ranges.
pub fn highlight(
    lang: &str,
    code: &str,
    dark: bool,
    first_line: u32,
    last_line: u32,
) -> Vec<CodeSpan> {
    let Some(syntax) = syntax_for(lang) else {
        return Vec::new();
    };
    let theme = theme(dark);
    let default_fg = theme.settings.foreground;
    let mut h = HighlightLines::new(syntax, theme);
    let set = syntaxes();
    let mut out: Vec<CodeSpan> = Vec::new();
    let mut units: u32 = 0;
    let to_end = last_line < first_line;
    for (n, line) in LinesWithEndings::from(code).enumerate() {
        let n = n as u32;
        if !to_end && n > last_line {
            break;
        }
        let Ok(regions) = h.highlight_line(line, set) else {
            return out;
        };
        if n < first_line {
            units += line.encode_utf16().count() as u32;
            continue;
        }
        for (style, piece) in regions {
            let len = piece.encode_utf16().count() as u32;
            let start = units;
            units += len;
            if piece.trim().is_empty() {
                continue;
            }
            let bold = style.font_style.contains(FontStyle::BOLD);
            let italic = style.font_style.contains(FontStyle::ITALIC);
            if Some(style.foreground) == default_fg && !bold && !italic {
                continue;
            }
            let color = hex(style.foreground);
            match out.last_mut() {
                Some(prev)
                    if prev.end == start
                        && prev.color == color
                        && prev.bold == bold
                        && prev.italic == italic =>
                {
                    prev.end = units;
                }
                _ => out.push(CodeSpan {
                    start,
                    end: units,
                    color,
                    bold,
                    italic,
                }),
            }
        }
    }
    out
}

/// The reading view's HTML for a code block: `<pre class="code"
/// data-lang="..."><code>` with classed spans when the language is
/// known, plain escaped text otherwise. Numbers are added per line as
/// `<span class="ln">`, hidden by the app's CSS unless line numbers are on;
/// they are not part of the text a copy gives.
pub fn code_html(lang: &str, code: &str) -> (String, bool) {
    let escaped_lang = super::html::escape(lang);
    let mut body = String::new();
    let highlighted = match syntax_for(lang) {
        Some(syntax) => {
            let mut generator = ClassedHTMLGenerator::new_with_class_style(
                syntax,
                syntaxes(),
                ClassStyle::SpacedPrefixed {
                    prefix: CLASS_PREFIX,
                },
            );
            let mut ok = true;
            for line in LinesWithEndings::from(code) {
                if generator
                    .parse_html_for_line_which_includes_newline(line)
                    .is_err()
                {
                    ok = false;
                    break;
                }
            }
            if ok {
                body = generator.finalize();
            }
            ok
        }
        None => false,
    };
    if !highlighted {
        body = super::html::escape(code);
    }
    let lines = code.lines().count().max(1);
    let mut numbers = String::new();
    for n in 1..=lines {
        numbers.push_str(&format!("<span>{n}</span>"));
    }
    (
        format!(
            "<pre class=\"code\" data-lang=\"{escaped_lang}\" dir=\"ltr\"><span class=\"ln\" aria-hidden=\"true\">{numbers}</span><code>{body}</code></pre>\n"
        ),
        highlighted,
    )
}

/// The style sheet for highlighted code: the light theme, and the dark one
/// under `prefers-color-scheme: dark` or a `.dark` class on an ancestor.
pub fn code_css() -> String {
    static CSS: OnceLock<String> = OnceLock::new();
    CSS.get_or_init(|| {
        let style = ClassStyle::SpacedPrefixed {
            prefix: CLASS_PREFIX,
        };
        let light = css_for_theme_with_class_style(theme(false), style).unwrap_or_default();
        let dark = css_for_theme_with_class_style(theme(true), style).unwrap_or_default();
        let scoped_dark = scope_css(&dark, ".dark ");
        format!(
            "{}\n@media (prefers-color-scheme: dark) {{\n{}\n}}\n{}",
            strip_comments(&light),
            strip_comments(&dark),
            strip_comments(&scoped_dark)
        )
    })
    .clone()
}

fn strip_comments(css: &str) -> String {
    let mut out = String::new();
    let mut rest = css;
    while let Some(i) = rest.find("/*") {
        out.push_str(&rest[..i]);
        match rest[i..].find("*/") {
            Some(j) => rest = &rest[i + j + 2..],
            None => {
                rest = "";
                break;
            }
        }
    }
    out.push_str(rest);
    out.lines()
        .filter(|l| !l.trim().is_empty())
        .collect::<Vec<_>>()
        .join("\n")
}

/// Puts `prefix` before every selector of a flat style sheet.
fn scope_css(css: &str, prefix: &str) -> String {
    let css = strip_comments(css);
    let mut out = String::new();
    for rule in css.split_inclusive('}') {
        match rule.split_once('{') {
            Some((selectors, body)) => {
                let scoped: Vec<String> = selectors
                    .split(',')
                    .map(|s| s.trim())
                    .filter(|s| !s.is_empty())
                    .map(|s| format!("{prefix}{s}"))
                    .collect();
                out.push_str(&scoped.join(", "));
                out.push_str(" {");
                out.push_str(body);
                out.push('\n');
            }
            None => out.push_str(rule),
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The 20 most used languages (Stack Overflow developer survey) and a
    /// small program in each.
    pub(crate) const SAMPLES: &[(&str, &str)] = &[
        (
            "javascript",
            "function add(a, b) { return a + b; } // sum\n",
        ),
        ("html", "<div class=\"x\">Hi</div>\n"),
        ("css", ".a { color: red; }\n"),
        ("sql", "SELECT name FROM users WHERE id = 1;\n"),
        ("python", "def f(x):\n    return x * 2  # double\n"),
        ("bash", "for f in *.md; do echo \"$f\"; done\n"),
        (
            "typescript",
            "const n: number = 1;\ninterface A { b: string }\n",
        ),
        ("java", "public class A { int x = 1; }\n"),
        ("csharp", "public class A { private int x = 1; }\n"),
        ("cpp", "#include <vector>\nint main() { return 0; }\n"),
        ("c", "#include <stdio.h>\nint main(void) { return 0; }\n"),
        ("php", "<?php echo 'hi'; $x = 1; ?>\n"),
        ("go", "package main\nfunc main() { x := 1 }\n"),
        ("rust", "fn main() { let x: u8 = 1; }\n"),
        ("kotlin", "fun main() { val x = 1 }\n"),
        ("ruby", "def hi; puts 'hi'; end\n"),
        ("lua", "local x = 1 -- one\n"),
        ("dart", "void main() { var x = 1; }\n"),
        ("swift", "let x: Int = 1\nfunc f() -> Int { return x }\n"),
        // PowerShell has no grammar in syntect or two-face; Assembly is next.
        ("asm", "mov rax, 1 ; one\nret\n"),
    ];

    #[test]
    fn the_twenty_most_used_languages_highlight() {
        for (lang, code) in SAMPLES {
            assert!(has_language(lang), "no grammar for {lang}");
            let light = highlight(lang, code, false, 0, u32::MAX);
            let dark = highlight(lang, code, true, 0, u32::MAX);
            assert!(!light.is_empty(), "{lang} gives no colors");
            assert!(!dark.is_empty(), "{lang} gives no dark colors");
            let len = code.encode_utf16().count() as u32;
            for s in &light {
                assert!(s.start < s.end && s.end <= len, "{lang}: {s:?}");
                assert!(s.color.starts_with('#'));
            }
        }
    }

    #[test]
    fn line_window_and_unknown() {
        let code = "let a = 1;\nlet b = 2;\nlet c = 3;\n";
        let all = highlight("js", code, false, 0, u32::MAX);
        let part = highlight("js", code, false, 1, 1);
        assert!(!part.is_empty());
        assert!(part.iter().all(|s| s.start >= 11 && s.end <= 22));
        assert!(all.len() > part.len());
        assert!(highlight("no-such-language", code, false, 0, u32::MAX).is_empty());
        assert!(highlight("", code, false, 0, u32::MAX).is_empty());
        assert!(languages().len() >= 60);
    }

    #[test]
    fn reading_view_html() {
        let (html, ok) = code_html("rust", "fn main() {}\n");
        assert!(ok);
        assert!(html.starts_with("<pre class=\"code\" data-lang=\"rust\" dir=\"ltr\">"));
        assert!(html.contains("hl-"));
        let (plain, ok) = code_html("nope", "<b>\n");
        assert!(!ok);
        assert!(plain.contains("&lt;b&gt;"));
        let css = code_css();
        assert!(css.contains("prefers-color-scheme: dark") && css.contains(".dark .hl-"));
    }

    #[test]
    #[ignore = "timing: run with --release -- --ignored"]
    fn a_thousand_lines() {
        let mut code = String::new();
        for i in 0..1000 {
            code.push_str(&format!(
                "    let value_{i}: Vec<u32> = (0..{i}).map(|x| x * 2).collect(); // line {i}\n"
            ));
        }
        // The syntax set loads once, when the app starts.
        highlight("rust", "fn main() {}\n", false, 0, 0);
        let start = std::time::Instant::now();
        let spans = highlight("rust", &code, false, 0, 0);
        let ms = start.elapsed().as_secs_f64() * 1000.0;
        eprintln!("highlight: 1000 lines of Rust in {ms:.1} ms");
        assert!(!spans.is_empty());
        assert!(ms < 30.0, "{ms} ms");
    }
}
