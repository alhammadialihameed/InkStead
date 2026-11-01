// SPDX-License-Identifier: GPL-3.0-or-later

//! Office Open XML (`.docx`, `.xlsx`, `.pptx`): zips of XML parts tied
//! together by relationship files. Elements and attributes are matched by
//! their local names, so the strict variant (other namespaces) reads too.

use std::collections::{BTreeMap, HashMap};
use std::io::{Cursor, Read};

use roxmltree::{Document, Node, ParsingOptions};

use super::{
    DAMAGED, MAX_CELLS, MAX_PART, NOT_SUPPORTED, NumberKind, OfficeText, block, cell_number, err,
    sheet_blocks,
};
use crate::document::web::{Block, BlockKind};
use crate::error::Result;

struct Package<'a> {
    zip: zip::ZipArchive<Cursor<&'a [u8]>>,
}

impl Package<'_> {
    fn has(&self, name: &str) -> bool {
        self.zip.index_for_name(name).is_some()
    }

    /// A part as text; `None` when it is missing or too large.
    fn part(&mut self, name: &str) -> Option<String> {
        let file = self.zip.by_name(name).ok()?;
        if file.size() > MAX_PART {
            return None;
        }
        let mut bytes = Vec::new();
        file.take(MAX_PART).read_to_end(&mut bytes).ok()?;
        // A byte order mark is allowed before the XML declaration.
        let text = String::from_utf8_lossy(&bytes);
        Some(text.trim_start_matches('\u{feff}').to_owned())
    }

    /// The relationships of `part`: id to (type, target part name).
    fn rels(&mut self, part: &str) -> HashMap<String, (String, String)> {
        let (dir, file) = part.rsplit_once('/').unwrap_or(("", part));
        let path = if dir.is_empty() {
            format!("_rels/{file}.rels")
        } else {
            format!("{dir}/_rels/{file}.rels")
        };
        let mut out = HashMap::new();
        let Some(xml) = self.part(&path) else {
            return out;
        };
        let Ok(doc) = parse(&xml) else { return out };
        for rel in doc.descendants().filter(|n| is(n, "Relationship")) {
            if attr(&rel, "TargetMode") == Some("External") {
                continue;
            }
            if let (Some(id), Some(target)) = (attr(&rel, "Id"), attr(&rel, "Target")) {
                let ty = attr(&rel, "Type").unwrap_or_default().to_owned();
                out.insert(id.to_owned(), (ty, resolve(dir, target)));
            }
        }
        out
    }
}

/// A relationship target as a part name: relative to `dir`, or absolute.
fn resolve(dir: &str, target: &str) -> String {
    let mut parts: Vec<&str> = if target.starts_with('/') {
        Vec::new()
    } else {
        dir.split('/').filter(|p| !p.is_empty()).collect()
    };
    for p in target.split('/') {
        match p {
            "" | "." => {}
            ".." => {
                parts.pop();
            }
            p => parts.push(p),
        }
    }
    parts.join("/")
}

fn parse(xml: &str) -> std::result::Result<Document<'_>, roxmltree::Error> {
    Document::parse_with_options(
        xml,
        ParsingOptions {
            allow_dtd: true,
            ..ParsingOptions::default()
        },
    )
}

fn is(n: &Node, name: &str) -> bool {
    n.is_element() && n.tag_name().name() == name
}

/// An attribute by its local name, in any namespace.
fn attr<'a>(n: &Node<'a, '_>, name: &str) -> Option<&'a str> {
    n.attributes().find(|a| a.name() == name).map(|a| a.value())
}

/// The relationship id of an element (`r:id`): in the relationships
/// namespace, since `sldId` also has a plain `id`.
fn rel_id<'a>(n: &Node<'a, '_>) -> Option<&'a str> {
    n.attributes()
        .find(|a| {
            a.name() == "id"
                && a.namespace()
                    .is_some_and(|ns| ns.ends_with("/relationships"))
        })
        .map(|a| a.value())
}

fn child<'a, 'i>(n: &Node<'a, 'i>, name: &str) -> Option<Node<'a, 'i>> {
    n.children().find(|c| is(c, name))
}

fn children<'a, 'i>(n: &Node<'a, 'i>, name: &'static str) -> impl Iterator<Item = Node<'a, 'i>> {
    n.children().filter(move |c| is(c, name))
}

/// Reads a package.
pub(super) fn read(bytes: &[u8]) -> Result<OfficeText> {
    let zip = zip::ZipArchive::new(Cursor::new(bytes)).map_err(|_| err(DAMAGED))?;
    let mut pkg = Package { zip };
    // The main part, from the package relationships; the usual names when
    // those are missing.
    let main = pkg
        .rels("")
        .into_values()
        .find(|(ty, _)| ty.ends_with("/officeDocument"))
        .map(|(_, target)| target);
    let title = pkg
        .part("docProps/core.xml")
        .and_then(|xml| {
            parse(&xml).ok().and_then(|d| {
                d.descendants()
                    .find(|n| is(n, "title"))
                    .and_then(|n| n.text().map(str::to_owned))
            })
        })
        .map(|t| t.trim().to_owned());
    let pick = |pkg: &Package, fallback: &str| -> Option<String> {
        match &main {
            Some(m) if pkg.has(m) => Some(m.clone()),
            _ if pkg.has(fallback) => Some(fallback.to_owned()),
            _ => None,
        }
    };
    let blocks = if pkg.has("word/document.xml")
        || main.as_deref().is_some_and(|m| m.starts_with("word/"))
    {
        let part = pick(&pkg, "word/document.xml").ok_or_else(|| err(DAMAGED))?;
        word(&mut pkg, &part)?
    } else if pkg.has("xl/workbook.xml") || main.as_deref().is_some_and(|m| m.starts_with("xl/")) {
        let part = pick(&pkg, "xl/workbook.xml").ok_or_else(|| err(DAMAGED))?;
        excel(&mut pkg, &part)?
    } else if pkg.has("ppt/presentation.xml")
        || main.as_deref().is_some_and(|m| m.starts_with("ppt/"))
    {
        let part = pick(&pkg, "ppt/presentation.xml").ok_or_else(|| err(DAMAGED))?;
        powerpoint(&mut pkg, &part)?
    } else {
        // OpenDocument, iWork and other zips.
        return Err(err(NOT_SUPPORTED));
    };
    Ok(OfficeText { title, blocks })
}

// MARK: Word

/// What a paragraph style makes of a paragraph.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
struct Style {
    heading: Option<u8>,
    list: bool,
    quote: bool,
}

fn word_styles(pkg: &mut Package, part: &str) -> HashMap<String, Style> {
    let rels = pkg.rels(part);
    let path = rels
        .values()
        .find(|(ty, _)| ty.ends_with("/styles"))
        .map(|(_, t)| t.clone())
        .unwrap_or_else(|| "word/styles.xml".into());
    let mut raw: HashMap<String, (Style, Option<String>)> = HashMap::new();
    if let Some(xml) = pkg.part(&path)
        && let Ok(doc) = parse(&xml)
    {
        for s in doc.descendants().filter(|n| is(n, "style")) {
            if attr(&s, "type").is_some_and(|t| t != "paragraph") {
                continue;
            }
            let Some(id) = attr(&s, "styleId") else {
                continue;
            };
            let name = child(&s, "name")
                .and_then(|n| attr(&n, "val"))
                .unwrap_or(id)
                .to_ascii_lowercase();
            let ppr = child(&s, "pPr");
            let outline = ppr
                .and_then(|p| child(&p, "outlineLvl"))
                .and_then(|o| attr(&o, "val"))
                .and_then(|v| v.parse::<u8>().ok())
                .filter(|l| *l < 9);
            let heading = if name == "title" {
                Some(1)
            } else if let Some(n) = name.strip_prefix("heading ") {
                n.trim().parse::<u8>().ok().map(|l| l.clamp(1, 6))
            } else {
                outline.map(|l| (l + 1).min(6))
            };
            let style = Style {
                heading,
                list: name.contains("list") || ppr.and_then(|p| child(&p, "numPr")).is_some(),
                quote: name.contains("quote"),
            };
            let based = child(&s, "basedOn")
                .and_then(|b| attr(&b, "val"))
                .map(str::to_owned);
            raw.insert(id.to_owned(), (style, based));
        }
    }
    // Styles inherit what they do not set themselves.
    let mut out = HashMap::new();
    for id in raw.keys() {
        let mut style = Style::default();
        let mut cur = Some(id.clone());
        for _ in 0..8 {
            let Some((s, based)) = cur.as_ref().and_then(|c| raw.get(c)) else {
                break;
            };
            style.heading = style.heading.or(s.heading);
            style.list |= s.list;
            style.quote |= s.quote;
            cur = based.clone();
        }
        out.insert(id.clone(), style);
    }
    out
}

fn word(pkg: &mut Package, part: &str) -> Result<Vec<Block>> {
    let styles = word_styles(pkg, part);
    let xml = pkg.part(part).ok_or_else(|| err(DAMAGED))?;
    let doc = parse(&xml).map_err(|_| err(DAMAGED))?;
    let body = doc
        .descendants()
        .find(|n| is(n, "body"))
        .ok_or_else(|| err(DAMAGED))?;
    let mut out = Vec::new();
    word_blocks(&body, &styles, &mut out);
    Ok(out)
}

/// The block-level content of a body, cell, text box or content control.
fn word_blocks(parent: &Node, styles: &HashMap<String, Style>, out: &mut Vec<Block>) {
    for n in parent.children().filter(Node::is_element) {
        match n.tag_name().name() {
            "p" => word_paragraph(&n, styles, out),
            "tbl" => {
                for tr in children(&n, "tr") {
                    let cells: Vec<String> = tr
                        .children()
                        .filter(|c| is(c, "tc") || is(c, "sdt"))
                        .flat_map(|c| {
                            if is(&c, "sdt") {
                                child(&c, "sdtContent")
                                    .map(|sc| children(&sc, "tc").collect::<Vec<_>>())
                                    .unwrap_or_default()
                            } else {
                                vec![c]
                            }
                        })
                        .map(|tc| {
                            let mut inner = Vec::new();
                            word_blocks(&tc, styles, &mut inner);
                            inner
                                .iter()
                                .map(|b| b.text.replace('\t', " "))
                                .collect::<Vec<_>>()
                                .join(" ")
                        })
                        .collect();
                    out.push(block(BlockKind::Cells, cells.join("\t")));
                }
            }
            "sdt" => {
                if let Some(content) = child(&n, "sdtContent") {
                    word_blocks(&content, styles, out);
                }
            }
            "customXml" | "ins" | "smartTag" => word_blocks(&n, styles, out),
            "AlternateContent" => {
                if let Some(choice) = child(&n, "Choice") {
                    word_blocks(&choice, styles, out);
                }
            }
            _ => {}
        }
    }
}

fn word_paragraph(p: &Node, styles: &HashMap<String, Style>, out: &mut Vec<Block>) {
    let ppr = child(p, "pPr");
    let style = ppr
        .and_then(|pr| child(&pr, "pStyle"))
        .and_then(|s| attr(&s, "val"))
        .and_then(|id| styles.get(id))
        .copied()
        .unwrap_or_default();
    let numbered = ppr.and_then(|pr| child(&pr, "numPr")).is_some();
    let outline = ppr
        .and_then(|pr| child(&pr, "outlineLvl"))
        .and_then(|o| attr(&o, "val"))
        .and_then(|v| v.parse::<u8>().ok())
        .filter(|l| *l < 9);
    let mut text = String::new();
    let mut boxes = Vec::new();
    word_runs(p, &mut text, &mut boxes);
    let heading = style
        .heading
        .or(outline.map(|l| (l + 1).min(6)))
        .or_else(|| looks_like_heading(p, &text));
    let kind = if let Some(level) = heading {
        BlockKind::Heading(level)
    } else if numbered || style.list {
        BlockKind::ListItem
    } else if style.quote {
        BlockKind::Quote
    } else {
        BlockKind::Paragraph
    };
    out.push(block(kind, text));
    // Text boxes anchored in the paragraph follow it.
    for b in boxes {
        word_blocks(&b, styles, out);
    }
}

/// A heading made by hand: a short paragraph whose runs are all bold and
/// at least 14 pt (writers such as `textutil` use no styles).
fn looks_like_heading(p: &Node, text: &str) -> Option<u8> {
    let words = text.split_whitespace().count();
    if words == 0 || words > 16 {
        return None;
    }
    let mut smallest: Option<u32> = None;
    for r in p.descendants().filter(|n| is(n, "r")) {
        if !r.descendants().any(|t| is(&t, "t")) {
            continue;
        }
        let rpr = child(&r, "rPr")?;
        let bold = child(&rpr, "b")
            .is_some_and(|b| attr(&b, "val").is_none_or(|v| v != "0" && v != "false"));
        let size: u32 = child(&rpr, "sz").and_then(|s| attr(&s, "val")?.parse().ok())?;
        if !bold {
            return None;
        }
        smallest = Some(smallest.map_or(size, |s| s.min(size)));
    }
    // Half points: 20 pt and more, 16 pt and more, 14 pt and more.
    match smallest? {
        40.. => Some(1),
        32.. => Some(2),
        28.. => Some(3),
        _ => None,
    }
}

/// The text of a paragraph's runs, in order. Deleted text, field codes and
/// the fallback copies of drawings are left out; text boxes are handed
/// back to be read as blocks of their own.
fn word_runs<'a, 'i>(n: &Node<'a, 'i>, text: &mut String, boxes: &mut Vec<Node<'a, 'i>>) {
    for c in n.children().filter(Node::is_element) {
        match c.tag_name().name() {
            "t" => text.push_str(c.text().unwrap_or_default()),
            "tab" | "ptab" => text.push(' '),
            "br" | "cr" => text.push(' '),
            "noBreakHyphen" => text.push('-'),
            "sym" => {
                if let Some(ch) = attr(&c, "char")
                    .and_then(|h| u32::from_str_radix(h, 16).ok())
                    .and_then(char::from_u32)
                    .filter(|ch| !('\u{f000}'..='\u{f0ff}').contains(ch))
                {
                    text.push(ch);
                }
            }
            "txbxContent" => boxes.push(c),
            "del" | "delText" | "instrText" | "delInstrText" | "pPr" | "rPr" | "Fallback"
            | "footnoteReference" | "endnoteReference" | "commentReference" => {}
            _ => word_runs(&c, text, boxes),
        }
    }
}

// MARK: Excel

fn excel(pkg: &mut Package, part: &str) -> Result<Vec<Block>> {
    let xml = pkg.part(part).ok_or_else(|| err(DAMAGED))?;
    let doc = parse(&xml).map_err(|_| err(DAMAGED))?;
    let rels = pkg.rels(part);
    let date1904 = doc
        .descendants()
        .find(|n| is(n, "workbookPr"))
        .and_then(|n| attr(&n, "date1904"))
        .is_some_and(|v| v == "1" || v == "true");
    let shared = rels
        .values()
        .find(|(ty, _)| ty.ends_with("/sharedStrings"))
        .and_then(|(_, t)| pkg.part(t))
        .map(|x| shared_strings(&x))
        .unwrap_or_default();
    let formats = rels
        .values()
        .find(|(ty, _)| ty.ends_with("/styles"))
        .and_then(|(_, t)| pkg.part(t))
        .map(|x| cell_formats(&x))
        .unwrap_or_default();
    let sheets: Vec<(String, String)> = doc
        .descendants()
        .filter(|n| is(n, "sheet"))
        .filter(|n| attr(n, "state").is_none_or(|s| s == "visible"))
        .filter_map(|n| {
            let name = attr(&n, "name")?.to_owned();
            let target = rels.get(rel_id(&n)?)?;
            // Chart sheets and macro sheets have no cells to show.
            target
                .0
                .ends_with("/worksheet")
                .then(|| (name, target.1.clone()))
        })
        .collect();
    let mut out = Vec::new();
    let mut budget = MAX_CELLS;
    for (name, path) in sheets {
        let Some(xml) = pkg.part(&path) else { continue };
        let Ok(sheet) = parse(&xml) else { continue };
        let cells = sheet_cells(&sheet, &shared, &formats, date1904);
        sheet_blocks(&name, &cells, &mut budget, &mut out);
    }
    Ok(out)
}

/// The text of a shared or inline string: its runs, without the phonetic
/// guide.
fn string_text(si: &Node) -> String {
    let mut s = String::new();
    for n in si.descendants().filter(|n| is(n, "t")) {
        if n.ancestors().any(|a| is(&a, "rPh")) {
            continue;
        }
        s.push_str(n.text().unwrap_or_default());
    }
    s
}

fn shared_strings(xml: &str) -> Vec<String> {
    let Ok(doc) = parse(xml) else {
        return Vec::new();
    };
    doc.root_element()
        .children()
        .filter(|n| is(n, "si"))
        .map(|si| string_text(&si))
        .collect()
}

/// For each cell format (`s` index), how its numbers are shown.
fn cell_formats(xml: &str) -> Vec<NumberKind> {
    let Ok(doc) = parse(xml) else {
        return Vec::new();
    };
    let codes: HashMap<u16, String> = doc
        .descendants()
        .filter(|n| is(n, "numFmt"))
        .filter_map(|n| {
            Some((
                attr(&n, "numFmtId")?.parse().ok()?,
                attr(&n, "formatCode")?.to_owned(),
            ))
        })
        .collect();
    let Some(xfs) = doc.descendants().find(|n| is(n, "cellXfs")) else {
        return Vec::new();
    };
    children(&xfs, "xf")
        .map(|xf| {
            let id: u16 = attr(&xf, "numFmtId")
                .and_then(|v| v.parse().ok())
                .unwrap_or(0);
            NumberKind::of(id, codes.get(&id).map(String::as_str))
        })
        .collect()
}

/// `B3` as (row 2, column 1).
fn cell_ref(r: &str) -> Option<(u32, u32)> {
    let split = r.find(|c: char| c.is_ascii_digit())?;
    let (letters, digits) = r.split_at(split);
    let mut col: u32 = 0;
    for c in letters.chars() {
        if !c.is_ascii_alphabetic() {
            return None;
        }
        col = col
            .checked_mul(26)?
            .checked_add(u32::from(c.to_ascii_uppercase() as u8 - b'A' + 1))?;
    }
    let row: u32 = digits.parse().ok()?;
    Some((row.checked_sub(1)?, col.checked_sub(1)?))
}

fn sheet_cells(
    sheet: &Document,
    shared: &[String],
    formats: &[NumberKind],
    date1904: bool,
) -> BTreeMap<(u32, u32), String> {
    let mut out = BTreeMap::new();
    let Some(data) = sheet.descendants().find(|n| is(n, "sheetData")) else {
        return out;
    };
    let mut next_row = 0u32;
    for row in children(&data, "row") {
        let r = attr(&row, "r")
            .and_then(|v| v.parse::<u32>().ok())
            .and_then(|v| v.checked_sub(1))
            .unwrap_or(next_row);
        next_row = r + 1;
        let mut next_col = 0u32;
        for c in children(&row, "c") {
            let (r, col) = attr(&c, "r").and_then(cell_ref).unwrap_or((r, next_col));
            next_col = col + 1;
            let value = child(&c, "v").and_then(|v| v.text()).unwrap_or_default();
            let text = match attr(&c, "t").unwrap_or("n") {
                "s" => value
                    .trim()
                    .parse::<usize>()
                    .ok()
                    .and_then(|i| shared.get(i).cloned())
                    .unwrap_or_default(),
                "inlineStr" => child(&c, "is")
                    .map(|is| string_text(&is))
                    .unwrap_or_default(),
                "b" => match value.trim() {
                    "1" => "TRUE".into(),
                    "0" => "FALSE".into(),
                    v => v.to_owned(),
                },
                "str" | "e" => value.to_owned(),
                _ => match value.trim().parse::<f64>() {
                    Ok(v) => {
                        let kind = attr(&c, "s")
                            .and_then(|s| s.parse::<usize>().ok())
                            .and_then(|s| formats.get(s).copied())
                            .unwrap_or_default();
                        cell_number(v, kind, date1904)
                    }
                    Err(_) => value.to_owned(),
                },
            };
            if !text.trim().is_empty() {
                out.insert((r, col), text);
            }
        }
    }
    out
}

// MARK: PowerPoint

fn powerpoint(pkg: &mut Package, part: &str) -> Result<Vec<Block>> {
    let xml = pkg.part(part).ok_or_else(|| err(DAMAGED))?;
    let doc = parse(&xml).map_err(|_| err(DAMAGED))?;
    let rels = pkg.rels(part);
    let slides: Vec<String> = doc
        .descendants()
        .find(|n| is(n, "sldIdLst"))
        .map(|list| {
            children(&list, "sldId")
                .filter_map(|s| rels.get(rel_id(&s)?).map(|(_, t)| t.clone()))
                .collect()
        })
        .unwrap_or_default();
    let total = slides.len();
    let mut out = Vec::new();
    for (i, path) in slides.iter().enumerate() {
        let Some(xml) = pkg.part(path) else { continue };
        let Ok(slide) = parse(&xml) else { continue };
        if slide
            .root_element()
            .attribute("show")
            .is_some_and(|v| v == "0" || v == "false")
        {
            continue;
        }
        if !out.is_empty() {
            out.push(block(BlockKind::PageBreak, ""));
        }
        out.push(block(BlockKind::Meta, format!("{} / {total}", i + 1)));
        let mut title = Vec::new();
        let mut body = Vec::new();
        if let Some(tree) = slide.descendants().find(|n| is(n, "spTree")) {
            shapes(&tree, &mut title, &mut body);
        }
        out.extend(title);
        out.extend(body);
        // Speaker notes, set apart as quotes.
        let notes = pkg
            .rels(path)
            .into_values()
            .find(|(ty, _)| ty.ends_with("/notesSlide"))
            .and_then(|(_, t)| pkg.part(&t));
        if let Some(xml) = notes
            && let Ok(notes) = parse(&xml)
            && let Some(tree) = notes.descendants().find(|n| is(n, "spTree"))
        {
            for sp in tree.descendants().filter(|n| is(n, "sp")) {
                if placeholder(&sp).is_some_and(|t| t == "body")
                    && let Some(tx) = child(&sp, "txBody")
                {
                    for p in children(&tx, "p") {
                        out.push(block(BlockKind::Quote, drawing_text(&p)));
                    }
                }
            }
        }
    }
    Ok(out)
}

/// The placeholder type of a shape (`body` when it has none, as the
/// format says), or `None` for a shape that is not a placeholder.
fn placeholder<'a>(sp: &Node<'a, '_>) -> Option<&'a str> {
    sp.descendants()
        .find(|n| is(n, "ph"))
        .map(|ph| attr(&ph, "type").unwrap_or("body"))
}

/// The text of the shapes in a shape tree, in order: titles apart, so they
/// come first on the page.
fn shapes(tree: &Node, title: &mut Vec<Block>, body: &mut Vec<Block>) {
    for n in tree.children().filter(Node::is_element) {
        match n.tag_name().name() {
            "sp" => {
                let ph = placeholder(&n);
                let Some(tx) = child(&n, "txBody") else {
                    continue;
                };
                for p in children(&tx, "p") {
                    let text = drawing_text(&p);
                    let bullets_off =
                        child(&p, "pPr").is_some_and(|pr| child(&pr, "buNone").is_some());
                    match ph {
                        Some("title" | "ctrTitle") => {
                            title.push(block(BlockKind::Heading(1), text))
                        }
                        Some("subTitle") => body.push(block(BlockKind::Heading(2), text)),
                        Some("body" | "obj") if !bullets_off => {
                            body.push(block(BlockKind::ListItem, text))
                        }
                        Some("dt" | "ftr" | "sldNum" | "hdr") => {}
                        _ => body.push(block(BlockKind::Paragraph, text)),
                    }
                }
            }
            "grpSp" => shapes(&n, title, body),
            "graphicFrame" => {
                for tbl in n.descendants().filter(|d| is(d, "tbl")) {
                    for tr in children(&tbl, "tr") {
                        let cells: Vec<String> = children(&tr, "tc")
                            .map(|tc| {
                                tc.descendants()
                                    .filter(|d| is(d, "p"))
                                    .map(|p| drawing_text(&p))
                                    .collect::<Vec<_>>()
                                    .join(" ")
                                    .replace('\t', " ")
                            })
                            .collect();
                        body.push(block(BlockKind::Cells, cells.join("\t")));
                    }
                }
            }
            "AlternateContent" => {
                if let Some(choice) = child(&n, "Choice") {
                    shapes(&choice, title, body);
                }
            }
            _ => {}
        }
    }
}

/// The text of a DrawingML paragraph (`a:p`): runs, fields and breaks.
fn drawing_text(p: &Node) -> String {
    let mut s = String::new();
    for n in p.children().filter(Node::is_element) {
        match n.tag_name().name() {
            "r" | "fld" => {
                if let Some(t) = child(&n, "t") {
                    s.push_str(t.text().unwrap_or_default());
                }
            }
            "br" => s.push(' '),
            _ => {}
        }
    }
    s
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn resolves_relationship_targets() {
        assert_eq!(resolve("word", "styles.xml"), "word/styles.xml");
        assert_eq!(
            resolve("ppt/slides", "../notesSlides/n1.xml"),
            "ppt/notesSlides/n1.xml"
        );
        assert_eq!(
            resolve("xl", "/xl/worksheets/sheet1.xml"),
            "xl/worksheets/sheet1.xml"
        );
        assert_eq!(resolve("", "word/document.xml"), "word/document.xml");
    }

    #[test]
    fn reads_cell_references() {
        assert_eq!(cell_ref("A1"), Some((0, 0)));
        assert_eq!(cell_ref("B3"), Some((2, 1)));
        assert_eq!(cell_ref("AA10"), Some((9, 26)));
        assert_eq!(cell_ref("1A"), None);
    }
}
