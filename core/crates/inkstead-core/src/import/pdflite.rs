// SPDX-License-Identifier: GPL-3.0-or-later

//! A small PDF reader and writer in pure Rust, for recovering ink from the
//! PDF exports of other note apps (ORG-19 step 5, [`super::pdfink`]). It
//! works where PDFium is not built in (HarmonyOS) and in the core's tests.
//!
//! It reads what ink recovery needs and nothing more: the cross-reference
//! data (tables, streams, hybrid files, object streams), objects, the page
//! tree with inherited attributes, and streams with the filters PDF writers
//! use for content (Flate with PNG predictors, ASCIIHex, ASCII85). Files it
//! cannot read are left as they are by the caller.
//!
//! Changes are written as an incremental update (ISO 32000-1, 7.5.6): new
//! versions of a few objects and a cross-reference section after the end
//! of the file, so everything else stays byte for byte as it was.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::io::{Read as _, Write as _};

/// An object reference: number and generation.
pub(crate) type Ref = (u32, u16);

#[derive(Clone, Debug, PartialEq)]
pub(crate) enum Obj {
    Null,
    Bool(bool),
    Int(i64),
    Real(f64),
    Str(Vec<u8>),
    Name(String),
    Array(Vec<Obj>),
    Dict(Dict),
    Ref(Ref),
    /// A stream: its dictionary and its raw (still encoded) bytes.
    Stream(Dict, Vec<u8>),
}

pub(crate) type Dict = BTreeMap<String, Obj>;

impl Obj {
    pub fn as_f64(&self) -> Option<f64> {
        match self {
            Obj::Int(i) => Some(*i as f64),
            Obj::Real(r) => Some(*r),
            _ => None,
        }
    }

    pub fn as_i64(&self) -> Option<i64> {
        match self {
            Obj::Int(i) => Some(*i),
            Obj::Real(r) => Some(*r as i64),
            _ => None,
        }
    }

    pub fn as_name(&self) -> Option<&str> {
        match self {
            Obj::Name(n) => Some(n),
            _ => None,
        }
    }

    pub fn as_dict(&self) -> Option<&Dict> {
        match self {
            Obj::Dict(d) | Obj::Stream(d, _) => Some(d),
            _ => None,
        }
    }

    pub fn as_array(&self) -> Option<&[Obj]> {
        match self {
            Obj::Array(a) => Some(a),
            _ => None,
        }
    }
}

// ------------------------------------------------------------------ lexer

fn is_white(b: u8) -> bool {
    matches!(b, 0 | 9 | 10 | 12 | 13 | 32)
}

fn is_delim(b: u8) -> bool {
    matches!(
        b,
        b'(' | b')' | b'<' | b'>' | b'[' | b']' | b'{' | b'}' | b'/' | b'%'
    )
}

/// A token of the object syntax or of a content stream.
#[derive(Clone, Debug, PartialEq)]
pub(crate) enum Tok {
    Obj(Obj),
    /// A bare keyword: `obj`, `R`, `stream`, or a content operator.
    Word(String),
    ArrayStart,
    ArrayEnd,
    DictStart,
    DictEnd,
}

/// Reads tokens and objects from bytes.
pub(crate) struct Lexer<'a> {
    pub buf: &'a [u8],
    pub pos: usize,
}

impl<'a> Lexer<'a> {
    pub fn new(buf: &'a [u8], pos: usize) -> Self {
        Lexer { buf, pos }
    }

    pub fn skip_white(&mut self) {
        while self.pos < self.buf.len() {
            let b = self.buf[self.pos];
            if is_white(b) {
                self.pos += 1;
            } else if b == b'%' {
                while self.pos < self.buf.len() && !matches!(self.buf[self.pos], 10 | 13) {
                    self.pos += 1;
                }
            } else {
                break;
            }
        }
    }

    /// The next token, or `None` at the end.
    pub fn token(&mut self) -> Option<Tok> {
        self.skip_white();
        let b = *self.buf.get(self.pos)?;
        match b {
            b'[' => {
                self.pos += 1;
                Some(Tok::ArrayStart)
            }
            b']' => {
                self.pos += 1;
                Some(Tok::ArrayEnd)
            }
            b'<' if self.buf.get(self.pos + 1) == Some(&b'<') => {
                self.pos += 2;
                Some(Tok::DictStart)
            }
            b'>' if self.buf.get(self.pos + 1) == Some(&b'>') => {
                self.pos += 2;
                Some(Tok::DictEnd)
            }
            b'<' => Some(Tok::Obj(Obj::Str(self.hex_string()))),
            b'(' => Some(Tok::Obj(Obj::Str(self.literal_string()))),
            b'/' => {
                self.pos += 1;
                let start = self.pos;
                while self.pos < self.buf.len()
                    && !is_white(self.buf[self.pos])
                    && !is_delim(self.buf[self.pos])
                {
                    self.pos += 1;
                }
                Some(Tok::Obj(Obj::Name(decode_name(&self.buf[start..self.pos]))))
            }
            b'{' | b'}' | b')' | b'>' => {
                // PostScript calculator braces and stray closers: skipped.
                self.pos += 1;
                Some(Tok::Word((b as char).to_string()))
            }
            _ => {
                let start = self.pos;
                while self.pos < self.buf.len()
                    && !is_white(self.buf[self.pos])
                    && !is_delim(self.buf[self.pos])
                {
                    self.pos += 1;
                }
                if self.pos == start {
                    self.pos += 1;
                    return Some(Tok::Word(String::new()));
                }
                let word = &self.buf[start..self.pos];
                Some(match parse_number(word) {
                    Some(n) => Tok::Obj(n),
                    None => match word {
                        b"true" => Tok::Obj(Obj::Bool(true)),
                        b"false" => Tok::Obj(Obj::Bool(false)),
                        b"null" => Tok::Obj(Obj::Null),
                        _ => Tok::Word(String::from_utf8_lossy(word).into_owned()),
                    },
                })
            }
        }
    }

    fn hex_string(&mut self) -> Vec<u8> {
        self.pos += 1;
        let mut digits = Vec::new();
        while self.pos < self.buf.len() && self.buf[self.pos] != b'>' {
            let b = self.buf[self.pos];
            if b.is_ascii_hexdigit() {
                digits.push(hex_val(b));
            }
            self.pos += 1;
        }
        self.pos += 1;
        if digits.len() % 2 == 1 {
            digits.push(0);
        }
        digits.chunks(2).map(|c| (c[0] << 4) | c[1]).collect()
    }

    fn literal_string(&mut self) -> Vec<u8> {
        self.pos += 1;
        let mut out = Vec::new();
        let mut depth = 1;
        while self.pos < self.buf.len() {
            let b = self.buf[self.pos];
            self.pos += 1;
            match b {
                b'(' => {
                    depth += 1;
                    out.push(b);
                }
                b')' => {
                    depth -= 1;
                    if depth == 0 {
                        break;
                    }
                    out.push(b);
                }
                b'\\' => {
                    let Some(&e) = self.buf.get(self.pos) else {
                        break;
                    };
                    self.pos += 1;
                    match e {
                        b'n' => out.push(b'\n'),
                        b'r' => out.push(b'\r'),
                        b't' => out.push(b'\t'),
                        b'b' => out.push(8),
                        b'f' => out.push(12),
                        b'\r' => {
                            if self.buf.get(self.pos) == Some(&b'\n') {
                                self.pos += 1;
                            }
                        }
                        b'\n' => {}
                        b'0'..=b'7' => {
                            let mut v = u32::from(e - b'0');
                            for _ in 0..2 {
                                match self.buf.get(self.pos) {
                                    Some(&d @ b'0'..=b'7') => {
                                        v = v * 8 + u32::from(d - b'0');
                                        self.pos += 1;
                                    }
                                    _ => break,
                                }
                            }
                            out.push((v & 0xff) as u8);
                        }
                        other => out.push(other),
                    }
                }
                _ => out.push(b),
            }
        }
        out
    }

    /// One whole object: arrays and dictionaries with their contents, and
    /// `N G R` as a reference. A stream's bytes are not read here.
    pub fn object(&mut self) -> Option<Obj> {
        let tok = self.token()?;
        self.object_from(tok, 0)
    }

    fn object_from(&mut self, tok: Tok, depth: u32) -> Option<Obj> {
        if depth > 64 {
            return None;
        }
        match tok {
            Tok::Obj(Obj::Int(n)) => {
                // `N G R`?
                let save = self.pos;
                if let Some(Tok::Obj(Obj::Int(g))) = self.token() {
                    let save2 = self.pos;
                    if let Some(Tok::Word(w)) = self.token()
                        && w == "R"
                        && n >= 0
                        && (0..=65535).contains(&g)
                    {
                        return Some(Obj::Ref((n as u32, g as u16)));
                    }
                    self.pos = save2;
                }
                self.pos = save;
                Some(Obj::Int(n))
            }
            Tok::Obj(o) => Some(o),
            Tok::ArrayStart => {
                let mut items = Vec::new();
                loop {
                    match self.token()? {
                        Tok::ArrayEnd => break,
                        t => {
                            if let Some(o) = self.object_from(t, depth + 1) {
                                items.push(o);
                            }
                        }
                    }
                }
                Some(Obj::Array(items))
            }
            Tok::DictStart => {
                let mut dict = Dict::new();
                loop {
                    match self.token()? {
                        Tok::DictEnd => break,
                        Tok::Obj(Obj::Name(key)) => {
                            let t = self.token()?;
                            if t == Tok::DictEnd {
                                break;
                            }
                            if let Some(v) = self.object_from(t, depth + 1) {
                                dict.insert(key, v);
                            }
                        }
                        _ => {}
                    }
                }
                Some(Obj::Dict(dict))
            }
            Tok::Word(_) | Tok::ArrayEnd | Tok::DictEnd => Some(Obj::Null),
        }
    }
}

fn hex_val(b: u8) -> u8 {
    match b {
        b'0'..=b'9' => b - b'0',
        b'a'..=b'f' => b - b'a' + 10,
        b'A'..=b'F' => b - b'A' + 10,
        _ => 0,
    }
}

fn decode_name(raw: &[u8]) -> String {
    let mut out = Vec::with_capacity(raw.len());
    let mut i = 0;
    while i < raw.len() {
        if raw[i] == b'#'
            && i + 2 < raw.len()
            && raw[i + 1].is_ascii_hexdigit()
            && raw[i + 2].is_ascii_hexdigit()
        {
            out.push((hex_val(raw[i + 1]) << 4) | hex_val(raw[i + 2]));
            i += 3;
        } else {
            out.push(raw[i]);
            i += 1;
        }
    }
    String::from_utf8_lossy(&out).into_owned()
}

fn parse_number(word: &[u8]) -> Option<Obj> {
    let first = *word.first()?;
    if !(first.is_ascii_digit() || matches!(first, b'+' | b'-' | b'.')) {
        return None;
    }
    let s = std::str::from_utf8(word).ok()?;
    if !s.contains('.')
        && let Ok(i) = s.parse::<i64>()
    {
        return Some(Obj::Int(i));
    }
    // Writers sometimes leave "-.5", "5." or a double minus ("--5").
    let cleaned = s.trim_start_matches('+');
    let cleaned = if cleaned.starts_with("--") {
        &cleaned[1..]
    } else {
        cleaned
    };
    cleaned
        .parse::<f64>()
        .ok()
        .filter(|v| v.is_finite())
        .map(Obj::Real)
}

fn find(hay: &[u8], needle: &[u8], from: usize) -> Option<usize> {
    if from >= hay.len() || needle.is_empty() {
        return None;
    }
    hay[from..]
        .windows(needle.len())
        .position(|w| w == needle)
        .map(|i| i + from)
}

fn rfind(hay: &[u8], needle: &[u8]) -> Option<usize> {
    hay.windows(needle.len()).rposition(|w| w == needle)
}

// --------------------------------------------------------------- filters

/// The most a single stream may decode to.
const MAX_DECODED: u64 = 256 * 1024 * 1024;

/// Decodes a stream's bytes, or `None` for a filter this reader does not
/// know (images in DCT or JBIG2 are never needed here).
pub(crate) fn decode(dict: &Dict, raw: &[u8], doc: &Doc) -> Option<Vec<u8>> {
    let filters: Vec<String> = match dict.get("Filter").map(|f| doc.resolve(f)) {
        None | Some(Obj::Null) => Vec::new(),
        Some(Obj::Name(n)) => vec![n],
        Some(Obj::Array(a)) => a
            .iter()
            .filter_map(|f| doc.resolve(f).as_name().map(str::to_owned))
            .collect(),
        Some(_) => return None,
    };
    let parms: Vec<Option<Dict>> = match dict.get("DecodeParms").map(|p| doc.resolve(p)) {
        Some(Obj::Dict(d)) => vec![Some(d)],
        Some(Obj::Array(a)) => a
            .iter()
            .map(|p| doc.resolve(p).as_dict().cloned())
            .collect(),
        _ => Vec::new(),
    };
    let mut data = raw.to_vec();
    for (i, f) in filters.iter().enumerate() {
        data = match f.as_str() {
            "FlateDecode" | "Fl" => {
                let inflated = inflate(&data)?;
                match parms.get(i).cloned().flatten() {
                    Some(p) => unpredict(&inflated, &p)?,
                    None => inflated,
                }
            }
            "ASCIIHexDecode" | "AHx" => ascii_hex(&data),
            "ASCII85Decode" | "A85" => ascii85(&data)?,
            _ => return None,
        };
    }
    Some(data)
}

fn inflate(data: &[u8]) -> Option<Vec<u8>> {
    let mut out = Vec::new();
    let zlib = flate2::read::ZlibDecoder::new(data)
        .take(MAX_DECODED)
        .read_to_end(&mut out);
    if zlib.is_ok() {
        return Some(out);
    }
    // A truncated or raw stream: keep what was read, or try raw deflate.
    if !out.is_empty() {
        return Some(out);
    }
    out.clear();
    flate2::read::DeflateDecoder::new(data)
        .take(MAX_DECODED)
        .read_to_end(&mut out)
        .ok()
        .map(|_| out)
}

/// Undoes a PNG (10 to 15) or TIFF (2) predictor.
fn unpredict(data: &[u8], parms: &Dict) -> Option<Vec<u8>> {
    let predictor = parms.get("Predictor").and_then(Obj::as_i64).unwrap_or(1);
    if predictor < 2 {
        return Some(data.to_vec());
    }
    let colors = parms
        .get("Colors")
        .and_then(Obj::as_i64)
        .unwrap_or(1)
        .max(1) as usize;
    let bits = parms
        .get("BitsPerComponent")
        .and_then(Obj::as_i64)
        .unwrap_or(8)
        .max(1) as usize;
    let columns = parms
        .get("Columns")
        .and_then(Obj::as_i64)
        .unwrap_or(1)
        .max(1) as usize;
    // The sizes are the file's word: a row longer than the data, or one
    // whose size doesn't fit, is not a real one.
    let bpp = colors.checked_mul(bits)?.div_ceil(8).max(1);
    let row = colors.checked_mul(bits)?.checked_mul(columns)?.div_ceil(8);
    if data.is_empty() {
        return Some(Vec::new());
    }
    if row == 0 || row > data.len() {
        return None;
    }
    if predictor == 2 {
        if bits != 8 {
            return None;
        }
        let mut out = data.to_vec();
        for line in out.chunks_mut(row) {
            for i in bpp..line.len() {
                line[i] = line[i].wrapping_add(line[i - bpp]);
            }
        }
        return Some(out);
    }
    let mut out = Vec::with_capacity(data.len());
    let mut prev = vec![0u8; row];
    for chunk in data.chunks(row + 1) {
        if chunk.len() < 2 {
            break;
        }
        let kind = chunk[0];
        let mut line = chunk[1..].to_vec();
        line.resize(row, 0);
        for i in 0..row {
            let left = if i >= bpp { line[i - bpp] } else { 0 };
            let up = prev[i];
            let up_left = if i >= bpp { prev[i - bpp] } else { 0 };
            line[i] = match kind {
                0 => line[i],
                1 => line[i].wrapping_add(left),
                2 => line[i].wrapping_add(up),
                3 => line[i].wrapping_add(((u16::from(left) + u16::from(up)) / 2) as u8),
                4 => line[i].wrapping_add(paeth(left, up, up_left)),
                _ => return None,
            };
        }
        out.extend_from_slice(&line);
        prev = line;
    }
    Some(out)
}

fn paeth(a: u8, b: u8, c: u8) -> u8 {
    let p = i16::from(a) + i16::from(b) - i16::from(c);
    let (pa, pb, pc) = (
        (p - i16::from(a)).abs(),
        (p - i16::from(b)).abs(),
        (p - i16::from(c)).abs(),
    );
    if pa <= pb && pa <= pc {
        a
    } else if pb <= pc {
        b
    } else {
        c
    }
}

fn ascii_hex(data: &[u8]) -> Vec<u8> {
    let mut digits = Vec::new();
    for &b in data {
        if b == b'>' {
            break;
        }
        if b.is_ascii_hexdigit() {
            digits.push(hex_val(b));
        }
    }
    if digits.len() % 2 == 1 {
        digits.push(0);
    }
    digits.chunks(2).map(|c| (c[0] << 4) | c[1]).collect()
}

fn ascii85(data: &[u8]) -> Option<Vec<u8>> {
    let mut out = Vec::new();
    let mut group = [0u32; 5];
    let mut n = 0;
    let body = data.strip_prefix(b"<~").unwrap_or(data);
    for &b in body {
        match b {
            b'~' => break,
            b'z' if n == 0 => out.extend_from_slice(&[0, 0, 0, 0]),
            b'!'..=b'u' => {
                group[n] = u32::from(b - b'!');
                n += 1;
                if n == 5 {
                    let v = group.iter().fold(0u64, |acc, &d| acc * 85 + u64::from(d));
                    out.extend_from_slice(&(u32::try_from(v).ok()?).to_be_bytes());
                    n = 0;
                }
            }
            _ if is_white(b) => {}
            _ => return None,
        }
    }
    if n > 1 {
        for d in group.iter_mut().skip(n) {
            *d = 84;
        }
        let v = group.iter().fold(0u64, |acc, &d| acc * 85 + u64::from(d));
        let bytes = (v as u32).to_be_bytes();
        out.extend_from_slice(&bytes[..n - 1]);
    }
    Some(out)
}

/// Flate-compresses `data` for a new stream.
pub(crate) fn deflate(data: &[u8]) -> Vec<u8> {
    let mut enc = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::default());
    let _ = enc.write_all(data);
    enc.finish().unwrap_or_default()
}

// ------------------------------------------------------------- the file

/// Where an object is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Loc {
    /// At this byte offset, with this generation.
    At(usize, u16),
    /// Number `index` in the object stream `stream`.
    InStream(u32, u32),
}

/// What kind of cross-reference data the newest section of the file is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum XrefKind {
    Table,
    Stream,
    /// The cross-reference data was damaged; objects were found by
    /// scanning, so the file cannot be updated incrementally.
    Rebuilt,
}

/// An opened PDF.
pub(crate) struct Doc {
    pub bytes: Vec<u8>,
    locs: HashMap<u32, Loc>,
    pub trailer: Dict,
    pub kind: XrefKind,
    /// Offset of the newest cross-reference section.
    pub startxref: usize,
    cache: std::cell::RefCell<HashMap<u32, Obj>>,
    /// How deep `get` is in itself now: a `/Length` or an object stream
    /// that leads to another object, and so on (bounded by `MAX_NESTING`).
    nesting: std::cell::Cell<u32>,
    /// Page-tree nodes visited by the current `pages` call.
    visits: std::cell::Cell<u32>,
    /// The object stream read last, decoded with its offsets: objects are usually read one
    /// after the other from the same stream, and each one inflated the whole stream again (up
    /// to 256 MB, for every object in it).
    object_stream: std::cell::RefCell<Option<(u32, std::rc::Rc<ObjectStream>)>>,
    /// Where each `endstream` is, found once: a stream without a usable `/Length` looked for it
    /// from its start to the end of the file, for every object of a rebuilt file.
    endstreams: std::cell::OnceCell<Vec<usize>>,
    /// Each /Resources object the page tree names, read once: pages that each name the same
    /// object share one copy of it (a deep copy per page was the blowup of inherited resources
    /// again, #542).
    resources: std::cell::RefCell<HashMap<u32, std::rc::Rc<Dict>>>,
}

/// A decoded object stream: its data, where the objects start, and each object's number and
/// offset.
struct ObjectStream {
    data: Vec<u8>,
    first: usize,
    offsets: Vec<(i64, i64)>,
}

/// How deep one object may lead to others while it is read.
const MAX_NESTING: u32 = 32;
/// The most page-tree nodes one `pages` call visits.
const MAX_TREE_NODES: u32 = 200_000;
/// The most one page's content streams may decode to together.
pub(crate) const MAX_PAGE_CONTENT: usize = 64 * 1024 * 1024;

/// One page of the page tree, with its inherited attributes resolved.
#[derive(Clone, Debug)]
pub(crate) struct PageInfo {
    pub r: Ref,
    pub dict: Dict,
    /// Shared with the other pages that inherit it: one deep copy per page of a large
    /// inherited dictionary, for 200,000 small pages, was hundreds of gigabytes.
    pub resources: std::rc::Rc<Dict>,
    /// The visible box (crop box within the media box), PDF units.
    pub bbox: [f64; 4],
    /// 0, 90, 180 or 270.
    pub rotate: i64,
}

impl PageInfo {
    /// Size as shown, pt.
    pub fn visible_size(&self) -> (f64, f64) {
        let w = (self.bbox[2] - self.bbox[0]).abs();
        let h = (self.bbox[3] - self.bbox[1]).abs();
        if self.rotate % 180 == 0 {
            (w, h)
        } else {
            (h, w)
        }
    }

    /// From PDF user space to the page as shown: pt from the top left,
    /// y down.
    pub fn to_visible(&self, x: f64, y: f64) -> (f64, f64) {
        let [x0, y0, x1, y1] = self.bbox;
        match self.rotate {
            90 => (y - y0, x - x0),
            180 => (x1 - x, y - y0),
            270 => (y1 - y, x1 - x),
            _ => (x - x0, y1 - y),
        }
    }
}

impl Doc {
    /// Opens a PDF, or `None` when it is not one or is too damaged.
    pub fn open(bytes: Vec<u8>) -> Option<Doc> {
        let head = find(&bytes[..bytes.len().min(1024)], b"%PDF-", 0)?;
        let _ = head;
        let mut doc = Doc {
            bytes,
            locs: HashMap::new(),
            trailer: Dict::new(),
            kind: XrefKind::Table,
            startxref: 0,
            cache: Default::default(),
            nesting: Default::default(),
            visits: Default::default(),
            object_stream: Default::default(),
            endstreams: Default::default(),
            resources: Default::default(),
        };
        if !doc.read_xref() {
            doc.rebuild()?;
        }
        doc.trailer.get("Root")?;
        Some(doc)
    }

    fn read_xref(&mut self) -> bool {
        let tail_from = self.bytes.len().saturating_sub(2048);
        let Some(at) = rfind(&self.bytes[tail_from..], b"startxref").map(|i| i + tail_from) else {
            return false;
        };
        let mut lx = Lexer::new(&self.bytes, at + 9);
        let Some(Tok::Obj(Obj::Int(offset))) = lx.token() else {
            return false;
        };
        let Ok(offset) = usize::try_from(offset) else {
            return false;
        };
        self.startxref = offset;
        let mut seen = HashSet::new();
        let mut next = Some(offset);
        let mut first = true;
        while let Some(off) = next.take() {
            if off >= self.bytes.len() || !seen.insert(off) || seen.len() > 512 {
                break;
            }
            let Some((kind, trailer)) = self.read_section(off) else {
                return false;
            };
            if first {
                self.kind = kind;
                self.trailer = trailer.clone();
                first = false;
            }
            // A hybrid file's stream section, for readers that know them.
            if let Some(stm) = trailer.get("XRefStm").and_then(Obj::as_i64)
                && let Ok(stm) = usize::try_from(stm)
                && seen.insert(stm)
            {
                let _ = self.read_section(stm);
            }
            next = trailer
                .get("Prev")
                .and_then(Obj::as_i64)
                .and_then(|p| usize::try_from(p).ok());
        }
        !first
    }

    /// Reads one cross-reference section at `off`; entries already known
    /// (from a newer section) are kept.
    fn read_section(&mut self, off: usize) -> Option<(XrefKind, Dict)> {
        // An offset past the end (a hostile `/XRefStm`) is no section.
        if off >= self.bytes.len() {
            return None;
        }
        let mut lx = Lexer::new(&self.bytes, off);
        lx.skip_white();
        if self
            .bytes
            .get(lx.pos..)
            .is_some_and(|rest| rest.starts_with(b"xref"))
        {
            lx.pos += 4;
            loop {
                let save = lx.pos;
                match lx.token()? {
                    Tok::Word(w) if w == "trailer" => break,
                    Tok::Obj(Obj::Int(start)) => {
                        let Some(Tok::Obj(Obj::Int(count))) = lx.token() else {
                            return None;
                        };
                        for k in 0..count.max(0) {
                            let (
                                Some(Tok::Obj(Obj::Int(o))),
                                Some(Tok::Obj(Obj::Int(g))),
                                Some(Tok::Word(t)),
                            ) = (lx.token(), lx.token(), lx.token())
                            else {
                                return None;
                            };
                            let num = u32::try_from(start + k).ok()?;
                            if t == "n" && o > 0 {
                                self.locs
                                    .entry(num)
                                    .or_insert(Loc::At(o as usize, g.clamp(0, 65535) as u16));
                            } else {
                                // Free: a newer section's free entry hides
                                // older versions too.
                                self.locs.entry(num).or_insert(Loc::At(usize::MAX, 0));
                            }
                        }
                    }
                    _ => {
                        let _ = save;
                        return None;
                    }
                }
            }
            let trailer = match lx.object()? {
                Obj::Dict(d) => d,
                _ => return None,
            };
            Some((XrefKind::Table, trailer))
        } else {
            // An xref stream: "N G obj << /Type /XRef ... >> stream".
            let (_, obj) = self.object_at(off)?;
            let Obj::Stream(dict, raw) = obj else {
                return None;
            };
            if dict.get("Type").and_then(Obj::as_name) != Some("XRef") {
                return None;
            }
            let data = decode(&dict, &raw, self)?;
            let w: Vec<usize> = dict
                .get("W")?
                .as_array()?
                .iter()
                .map(|v| v.as_i64().unwrap_or(0).max(0) as usize)
                .collect();
            if w.len() != 3 || w.iter().sum::<usize>() == 0 || w.iter().any(|&n| n > 8) {
                return None;
            }
            let size = dict.get("Size").and_then(Obj::as_i64).unwrap_or(0);
            let index: Vec<i64> = match dict.get("Index").and_then(Obj::as_array) {
                Some(a) => a.iter().filter_map(Obj::as_i64).collect(),
                None => vec![0, size],
            };
            let entry = w.iter().sum::<usize>();
            let mut at = 0;
            for pair in index.chunks(2) {
                let [start, count] = pair else { break };
                for k in 0..(*count).max(0) {
                    if at + entry > data.len() {
                        break;
                    }
                    let field = |from: usize, len: usize| -> u64 {
                        data[from..from + len]
                            .iter()
                            .fold(0u64, |a, &b| (a << 8) | u64::from(b))
                    };
                    let t = if w[0] == 0 { 1 } else { field(at, w[0]) };
                    let f2 = field(at + w[0], w[1]);
                    let f3 = field(at + w[0] + w[1], w[2]);
                    at += entry;
                    let Ok(num) = u32::try_from(start + k) else {
                        continue;
                    };
                    let loc = match t {
                        1 => Loc::At(f2 as usize, f3.min(65535) as u16),
                        2 => Loc::InStream(f2 as u32, f3 as u32),
                        _ => Loc::At(usize::MAX, 0),
                    };
                    self.locs.entry(num).or_insert(loc);
                }
            }
            Some((XrefKind::Stream, dict))
        }
    }

    /// Finds objects by scanning for "N G obj" when the cross-reference
    /// data is damaged.
    fn rebuild(&mut self) -> Option<()> {
        self.locs.clear();
        self.kind = XrefKind::Rebuilt;
        let mut pos = 0;
        while let Some(at) = find(&self.bytes, b" obj", pos) {
            pos = at + 4;
            // Walk back over "N G".
            let mut s = at;
            let mut fields = 0;
            while s > 0 && fields < 2 {
                let mut e = s;
                while e > 0 && self.bytes[e - 1] == b' ' {
                    e -= 1;
                }
                let mut b = e;
                while b > 0 && self.bytes[b - 1].is_ascii_digit() {
                    b -= 1;
                }
                if b == e {
                    break;
                }
                s = b;
                fields += 1;
            }
            if fields != 2 {
                continue;
            }
            let mut lx = Lexer::new(&self.bytes, s);
            if let (Some(Tok::Obj(Obj::Int(n))), Some(Tok::Obj(Obj::Int(g)))) =
                (lx.token(), lx.token())
                && let Ok(n) = u32::try_from(n)
            {
                // Later definitions win, as in an updated file.
                self.locs.insert(n, Loc::At(s, g.clamp(0, 65535) as u16));
            }
        }
        // The trailer: the last "trailer" dictionary, or an xref stream's.
        if let Some(at) = rfind(&self.bytes, b"trailer") {
            let mut lx = Lexer::new(&self.bytes, at + 7);
            if let Some(Obj::Dict(d)) = lx.object() {
                self.trailer = d;
            }
        }
        if !self.trailer.contains_key("Root") {
            let nums: Vec<u32> = self.locs.keys().copied().collect();
            for n in nums {
                if let Some(d) = self.get(n).as_dict()
                    && d.get("Type").and_then(Obj::as_name) == Some("Catalog")
                {
                    self.trailer.insert("Root".into(), Obj::Ref((n, 0)));
                    break;
                }
            }
        }
        (!self.locs.is_empty()).then_some(())
    }

    /// Reads "N G obj ... endobj" at `off`.
    /// The first `endstream` at or after `from`.
    fn endstream_after(&self, from: usize) -> Option<usize> {
        let all = self.endstreams.get_or_init(|| {
            let mut out = Vec::new();
            let mut at = 0;
            while let Some(e) = find(&self.bytes, b"endstream", at) {
                out.push(e);
                at = e + 1;
            }
            out
        });
        all.get(all.partition_point(|&e| e < from)).copied()
    }

    fn object_at(&self, off: usize) -> Option<(Ref, Obj)> {
        let mut lx = Lexer::new(&self.bytes, off);
        let (Some(Tok::Obj(Obj::Int(n))), Some(Tok::Obj(Obj::Int(g))), Some(Tok::Word(w))) =
            (lx.token(), lx.token(), lx.token())
        else {
            return None;
        };
        if w != "obj" {
            return None;
        }
        let r = (u32::try_from(n).ok()?, g.clamp(0, 65535) as u16);
        let obj = lx.object()?;
        if let Obj::Dict(dict) = &obj
            && let Some(Tok::Word(w)) = lx.token()
            && w == "stream"
        {
            // The data starts after the end of line.
            let mut start = lx.pos;
            if self.bytes.get(start) == Some(&b'\r') {
                start += 1;
            }
            if self.bytes.get(start) == Some(&b'\n') {
                start += 1;
            }
            let declared = dict
                .get("Length")
                .map(|l| self.resolve(l))
                .and_then(|l| l.as_i64())
                .and_then(|l| usize::try_from(l).ok());
            let end = match declared {
                Some(len)
                    if start
                        .checked_add(len)
                        .is_some_and(|e| e <= self.bytes.len())
                        && self
                            .endstream_after(start + len)
                            .is_some_and(|e| e <= start + len + 4) =>
                {
                    start + len
                }
                _ => {
                    let mut e = self.endstream_after(start)?;
                    while e > start && matches!(self.bytes[e - 1], b'\r' | b'\n') {
                        e -= 1;
                    }
                    e
                }
            };
            return Some((
                r,
                Obj::Stream(dict.clone(), self.bytes[start..end].to_vec()),
            ));
        }
        Some((r, obj))
    }

    /// The object numbered `num`, or `Null`.
    pub fn get(&self, num: u32) -> Obj {
        if let Some(o) = self.cache.borrow().get(&num) {
            return o.clone();
        }
        let depth = self.nesting.get();
        if depth >= MAX_NESTING {
            return Obj::Null;
        }
        // While it is read, the object reads as `Null` to itself: a
        // `/Length` or an object stream that leads back to it ends there.
        self.cache.borrow_mut().insert(num, Obj::Null);
        self.nesting.set(depth + 1);
        let obj = match self.locs.get(&num) {
            Some(Loc::At(off, _)) if *off != usize::MAX => self
                .object_at(*off)
                .filter(|(r, _)| r.0 == num)
                .map(|(_, o)| o)
                .unwrap_or(Obj::Null),
            Some(Loc::InStream(stream, index)) => self
                .read_in_object_stream(*stream, *index, num)
                .unwrap_or(Obj::Null),
            _ => Obj::Null,
        };
        self.nesting.set(depth);
        self.cache.borrow_mut().insert(num, obj.clone());
        obj
    }

    fn read_in_object_stream(&self, stream: u32, index: u32, num: u32) -> Option<Obj> {
        if stream == num {
            return None;
        }
        let cached = self
            .object_stream
            .borrow()
            .as_ref()
            .filter(|(n, _)| *n == stream)
            .map(|(_, s)| std::rc::Rc::clone(s));
        let objects = match cached {
            Some(objects) => objects,
            None => {
                let Obj::Stream(dict, raw) = self.get(stream) else {
                    return None;
                };
                let data = decode(&dict, &raw, self)?;
                let n = dict.get("N").and_then(Obj::as_i64)?.max(0) as usize;
                let first = dict.get("First").and_then(Obj::as_i64)?.max(0) as usize;
                let mut lx = Lexer::new(&data, 0);
                // `/N` is the file's word: the list grows with what is really there.
                let mut offsets = Vec::with_capacity(n.min(data.len() / 4 + 1));
                for _ in 0..n {
                    let (Some(Tok::Obj(Obj::Int(o))), Some(Tok::Obj(Obj::Int(off)))) =
                        (lx.token(), lx.token())
                    else {
                        break;
                    };
                    offsets.push((o, off));
                }
                let objects = std::rc::Rc::new(ObjectStream {
                    data,
                    first,
                    offsets,
                });
                *self.object_stream.borrow_mut() = Some((stream, std::rc::Rc::clone(&objects)));
                objects
            }
        };
        // By index, but trust the number when they disagree.
        let (_, off) = objects
            .offsets
            .get(index as usize)
            .filter(|(o, _)| *o == i64::from(num))
            .or_else(|| objects.offsets.iter().find(|(o, _)| *o == i64::from(num)))?;
        let mut lx = Lexer::new(&objects.data, objects.first + (*off).max(0) as usize);
        lx.object()
    }

    /// Follows a reference; anything else is returned as it is.
    pub fn resolve(&self, obj: &Obj) -> Obj {
        let mut cur = obj.clone();
        for _ in 0..16 {
            match cur {
                Obj::Ref((n, _)) => cur = self.get(n),
                other => return other,
            }
        }
        Obj::Null
    }

    /// A dictionary entry, resolved.
    pub fn entry(&self, dict: &Dict, key: &str) -> Obj {
        dict.get(key).map(|v| self.resolve(v)).unwrap_or(Obj::Null)
    }

    /// The generation of object `num` in the newest section.
    pub fn generation(&self, num: u32) -> u16 {
        match self.locs.get(&num) {
            Some(Loc::At(_, g)) => *g,
            _ => 0,
        }
    }

    /// The highest object number in use, plus one.
    pub fn size(&self) -> u32 {
        let declared = self
            .trailer
            .get("Size")
            .and_then(Obj::as_i64)
            .unwrap_or(0)
            .clamp(0, i64::from(u32::MAX)) as u32;
        let known = self.locs.keys().max().map(|n| n + 1).unwrap_or(0);
        declared.max(known)
    }

    /// True when the file is encrypted: its streams cannot be read here.
    pub fn encrypted(&self) -> bool {
        self.trailer.contains_key("Encrypt")
    }

    /// The pages in order, at most `limit`.
    pub fn pages(&self, limit: usize) -> Vec<PageInfo> {
        self.visits.set(0);
        let mut out = Vec::new();
        let root = self.entry(&self.trailer, "Root");
        let Some(root) = root.as_dict() else {
            return out;
        };
        let Some(Obj::Ref(r)) = root.get("Pages").cloned() else {
            if let Some(d) = self.entry(root, "Pages").as_dict() {
                self.walk(
                    None,
                    d,
                    &Inherited::default(),
                    &mut out,
                    limit,
                    &mut HashSet::new(),
                    0,
                );
            }
            return out;
        };
        let node = self.get(r.0);
        if let Some(d) = node.as_dict() {
            self.walk(
                Some(r),
                d,
                &Inherited::default(),
                &mut out,
                limit,
                &mut HashSet::new(),
                0,
            );
        }
        out
    }

    #[allow(clippy::too_many_arguments)]
    fn walk(
        &self,
        r: Option<Ref>,
        node: &Dict,
        inherited: &Inherited,
        out: &mut Vec<PageInfo>,
        limit: usize,
        seen: &mut HashSet<u32>,
        depth: u32,
    ) {
        // Kids written in place have no number to remember, so the nodes
        // visited are counted too: a tree that repeats itself ends.
        let visits = self.visits.get();
        if depth > 64 || out.len() >= limit || visits >= MAX_TREE_NODES {
            return;
        }
        self.visits.set(visits + 1);
        if let Some(r) = r
            && !seen.insert(r.0)
        {
            return;
        }
        let mut here = inherited.clone();
        if let Some(res) = self.resources_of(node) {
            here.resources = Some(res);
        }
        if let Some(b) = self.rect(node, "MediaBox") {
            here.media = Some(b);
        }
        if let Some(b) = self.rect(node, "CropBox") {
            here.crop = Some(b);
        }
        if let Some(rot) = self.entry(node, "Rotate").as_i64() {
            here.rotate = Some(rot);
        }
        let kind = node.get("Type").and_then(Obj::as_name);
        let kids = self.entry(node, "Kids");
        if kind == Some("Pages") || (kind.is_none() && kids.as_array().is_some()) {
            for kid in kids.as_array().unwrap_or_default() {
                let kid_ref = match kid {
                    Obj::Ref(k) => Some(*k),
                    _ => None,
                };
                let kid = self.resolve(kid);
                if let Some(d) = kid.as_dict() {
                    self.walk(kid_ref, d, &here, out, limit, seen, depth + 1);
                }
            }
            return;
        }
        let Some(r) = r else { return };
        let media = here.media.unwrap_or([0.0, 0.0, 612.0, 792.0]);
        let mut bbox = match here.crop {
            Some(c) => [
                c[0].max(media[0]),
                c[1].max(media[1]),
                c[2].min(media[2]),
                c[3].min(media[3]),
            ],
            None => media,
        };
        if bbox[2] - bbox[0] < 1.0 || bbox[3] - bbox[1] < 1.0 {
            bbox = media;
        }
        let rotate = here.rotate.unwrap_or(0).rem_euclid(360) / 90 * 90;
        out.push(PageInfo {
            r,
            dict: node.clone(),
            resources: here.resources.unwrap_or_default(),
            bbox,
            rotate,
        });
    }

    /// A node's /Resources, shared: written in place it is the node's own; as an object it is
    /// read once and shared by every node that names it.
    fn resources_of(&self, node: &Dict) -> Option<std::rc::Rc<Dict>> {
        let Some(Obj::Ref((num, _))) = node.get("Resources") else {
            return self
                .entry(node, "Resources")
                .as_dict()
                .map(|d| std::rc::Rc::new(d.clone()));
        };
        if let Some(res) = self.resources.borrow().get(num) {
            return Some(res.clone());
        }
        let res = std::rc::Rc::new(self.entry(node, "Resources").as_dict()?.clone());
        self.resources.borrow_mut().insert(*num, res.clone());
        Some(res)
    }

    fn rect(&self, dict: &Dict, key: &str) -> Option<[f64; 4]> {
        let v = self.entry(dict, key);
        let a = v.as_array()?;
        if a.len() != 4 {
            return None;
        }
        let n: Vec<f64> = a.iter().filter_map(|o| self.resolve(o).as_f64()).collect();
        if n.len() != 4 {
            return None;
        }
        Some([
            n[0].min(n[2]),
            n[1].min(n[3]),
            n[0].max(n[2]),
            n[1].max(n[3]),
        ])
    }

    /// The page's content, all streams joined by a line break; `None` past
    /// `MAX_PAGE_CONTENT` in all.
    #[cfg(test)]
    pub fn page_content(&self, page: &PageInfo) -> Option<Vec<u8>> {
        self.page_content_counted(page).0
    }

    /// The page's content as [`Doc::page_content`] gives it, and how many bytes were decoded on
    /// the way, also when the content is then too big: a budget over many pages counts those too.
    pub fn page_content_counted(&self, page: &PageInfo) -> (Option<Vec<u8>>, usize) {
        let Some(contents) = page.dict.get("Contents") else {
            return (None, 0);
        };
        let parts: Vec<Obj> = match self.resolve(contents) {
            Obj::Array(a) => a,
            Obj::Stream(..) => vec![contents.clone()],
            _ => return (None, 0),
        };
        let mut out = Vec::new();
        let mut used = 0usize;
        for part in parts {
            let Obj::Stream(d, raw) = self.resolve(&part) else {
                continue;
            };
            let Some(part) = decode(&d, &raw, self) else {
                return (None, used);
            };
            used = used.saturating_add(part.len());
            out.extend_from_slice(&part);
            out.push(b'\n');
            if out.len() > MAX_PAGE_CONTENT {
                return (None, used);
            }
        }
        (Some(out), used)
    }
}

#[derive(Clone, Default)]
struct Inherited {
    resources: Option<std::rc::Rc<Dict>>,
    media: Option<[f64; 4]>,
    crop: Option<[f64; 4]>,
    rotate: Option<i64>,
}

// ------------------------------------------------------------- writing

/// Writes an object in PDF syntax.
pub(crate) fn write_obj(out: &mut Vec<u8>, obj: &Obj) {
    match obj {
        Obj::Null => out.extend_from_slice(b"null"),
        Obj::Bool(b) => out.extend_from_slice(if *b { b"true" } else { b"false" }),
        Obj::Int(i) => out.extend_from_slice(i.to_string().as_bytes()),
        Obj::Real(r) => {
            let mut s = format!("{r:.6}");
            while s.contains('.') && (s.ends_with('0') || s.ends_with('.')) {
                s.pop();
            }
            if s.is_empty() || s == "-" {
                s = "0".into();
            }
            out.extend_from_slice(s.as_bytes());
        }
        Obj::Str(bytes) => {
            out.push(b'<');
            for b in bytes {
                out.extend_from_slice(format!("{b:02X}").as_bytes());
            }
            out.push(b'>');
        }
        Obj::Name(n) => {
            out.push(b'/');
            for b in n.bytes() {
                if b.is_ascii_graphic() && !is_delim(b) && b != b'#' {
                    out.push(b);
                } else {
                    out.extend_from_slice(format!("#{b:02X}").as_bytes());
                }
            }
        }
        Obj::Array(items) => {
            out.push(b'[');
            for (i, it) in items.iter().enumerate() {
                if i > 0 {
                    out.push(b' ');
                }
                write_obj(out, it);
            }
            out.push(b']');
        }
        Obj::Dict(d) => write_dict(out, d),
        Obj::Ref((n, g)) => out.extend_from_slice(format!("{n} {g} R").as_bytes()),
        Obj::Stream(d, data) => {
            let mut d = d.clone();
            d.insert("Length".into(), Obj::Int(data.len() as i64));
            write_dict(out, &d);
            out.extend_from_slice(b"\nstream\n");
            out.extend_from_slice(data);
            out.extend_from_slice(b"\nendstream");
        }
    }
}

fn write_dict(out: &mut Vec<u8>, d: &Dict) {
    out.extend_from_slice(b"<<");
    for (k, v) in d {
        write_obj(out, &Obj::Name(k.clone()));
        out.push(b' ');
        write_obj(out, v);
    }
    out.extend_from_slice(b">>");
}

/// Appends new versions of objects to the file as an incremental update.
/// `objects` maps object numbers (existing ones are replaced) to objects.
/// Returns `None` when the file cannot be updated this way.
pub(crate) fn incremental_update(doc: &Doc, objects: &BTreeMap<u32, Obj>) -> Option<Vec<u8>> {
    if doc.kind == XrefKind::Rebuilt || doc.encrypted() {
        return None;
    }
    let mut out = doc.bytes.clone();
    if !out.ends_with(b"\n") {
        out.push(b'\n');
    }
    let mut offsets: BTreeMap<u32, (usize, u16)> = BTreeMap::new();
    for (num, obj) in objects {
        let generation = doc.generation(*num);
        offsets.insert(*num, (out.len(), generation));
        out.extend_from_slice(format!("{num} {generation} obj\n").as_bytes());
        write_obj(&mut out, obj);
        out.extend_from_slice(b"\nendobj\n");
    }
    let mut size = doc
        .size()
        .max(objects.keys().max().map(|n| n + 1).unwrap_or(0));
    let mut trailer = Dict::new();
    for key in ["Root", "Info", "ID"] {
        if let Some(v) = doc.trailer.get(key) {
            trailer.insert(key.into(), v.clone());
        }
    }
    trailer.insert("Prev".into(), Obj::Int(doc.startxref as i64));
    let xref_at = out.len();
    match doc.kind {
        XrefKind::Table => {
            out.extend_from_slice(b"xref\n");
            for (num, (off, generation)) in &offsets {
                out.extend_from_slice(
                    format!("{num} 1\n{off:010} {generation:05} n\r\n").as_bytes(),
                );
            }
            trailer.insert("Size".into(), Obj::Int(i64::from(size)));
            out.extend_from_slice(b"trailer\n");
            write_dict(&mut out, &trailer);
            out.push(b'\n');
        }
        XrefKind::Stream => {
            let own = size;
            size += 1;
            offsets.insert(own, (xref_at, 0));
            let mut data = Vec::new();
            let mut index = Vec::new();
            for (num, (off, generation)) in &offsets {
                index.push(Obj::Int(i64::from(*num)));
                index.push(Obj::Int(1));
                data.push(1u8);
                data.extend_from_slice(&(u32::try_from(*off).ok()?).to_be_bytes());
                data.extend_from_slice(&generation.to_be_bytes());
            }
            trailer.insert("Type".into(), Obj::Name("XRef".into()));
            trailer.insert("Size".into(), Obj::Int(i64::from(size)));
            trailer.insert(
                "W".into(),
                Obj::Array(vec![Obj::Int(1), Obj::Int(4), Obj::Int(2)]),
            );
            trailer.insert("Index".into(), Obj::Array(index));
            out.extend_from_slice(format!("{own} 0 obj\n").as_bytes());
            write_obj(&mut out, &Obj::Stream(trailer, data));
            out.extend_from_slice(b"\nendobj\n");
        }
        XrefKind::Rebuilt => return None,
    }
    out.extend_from_slice(format!("startxref\n{xref_at}\n%%EOF\n").as_bytes());
    Some(out)
}

#[cfg(test)]
pub(crate) mod tests_support {
    /// A PDF of `objs` (numbered from 1) without a cross-reference table: it is read by scanning.
    pub(crate) fn scanned(objs: &[impl AsRef<str>]) -> Vec<u8> {
        let mut out = b"%PDF-1.4\n".to_vec();
        for (i, o) in objs.iter().enumerate() {
            out.extend_from_slice(format!("{} 0 obj\n{}\nendobj\n", i + 1, o.as_ref()).as_bytes());
        }
        out.extend_from_slice(b"trailer\n<< /Root 1 0 R >>\n%%EOF\n");
        out
    }

    /// A one-page PDF with a classic cross-reference table.
    pub(crate) fn tiny(content: &str) -> Vec<u8> {
        build_pdf(&[content], None)
    }

    /// A PDF with one page per content string; `annots` adds an Ink
    /// annotation to page 1.
    pub(crate) fn build_pdf(contents: &[&str], annots: Option<&str>) -> Vec<u8> {
        let mut objs: Vec<String> = Vec::new();
        let n = contents.len();
        // 1 catalog, 2 pages, then per page: page, content.
        objs.push("<< /Type /Catalog /Pages 2 0 R >>".into());
        let kids: Vec<String> = (0..n).map(|i| format!("{} 0 R", 3 + 2 * i)).collect();
        objs.push(format!(
            "<< /Type /Pages /Kids [{}] /Count {n} /MediaBox [0 0 600 800] >>",
            kids.join(" ")
        ));
        let annot_num = 3 + 2 * n;
        for (i, c) in contents.iter().enumerate() {
            let annots = if i == 0 && annots.is_some() {
                format!(" /Annots [{annot_num} 0 R]")
            } else {
                String::new()
            };
            objs.push(format!(
                "<< /Type /Page /Parent 2 0 R /Contents {} 0 R{annots} >>",
                4 + 2 * i
            ));
            objs.push(format!("<< /Length {} >>\nstream\n{c}\nendstream", c.len()));
        }
        if let Some(a) = annots {
            objs.push(a.to_owned());
        }
        with_xref(&objs)
    }

    /// A PDF of `objs` (numbered from 1) with a classic cross-reference table, so it can be
    /// updated incrementally.
    pub(crate) fn with_xref(objs: &[impl AsRef<str>]) -> Vec<u8> {
        let mut out = b"%PDF-1.4\n".to_vec();
        let mut offsets = Vec::new();
        for (i, o) in objs.iter().enumerate() {
            offsets.push(out.len());
            out.extend_from_slice(format!("{} 0 obj\n{}\nendobj\n", i + 1, o.as_ref()).as_bytes());
        }
        let xref = out.len();
        out.extend_from_slice(
            format!("xref\n0 {}\n0000000000 65535 f\r\n", objs.len() + 1).as_bytes(),
        );
        for o in offsets {
            out.extend_from_slice(format!("{o:010} 00000 n\r\n").as_bytes());
        }
        out.extend_from_slice(
            format!(
                "trailer\n<< /Size {} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n",
                objs.len() + 1
            )
            .as_bytes(),
        );
        out
    }
}

#[cfg(test)]
mod tests {
    use super::tests_support::tiny;
    use super::*;

    /// A PDF without a cross-reference table, so it is rebuilt by scanning.
    use super::tests_support::scanned;

    const TREE: [&str; 3] = [
        "<< /Type /Catalog /Pages 2 0 R >>",
        "<< /Type /Pages /Kids [3 0 R] >>",
        "<< /Type /Page /Contents 4 0 R >>",
    ];

    /// Runs `f` on another thread and fails when it takes longer than
    /// `secs` (a hang in a hostile file).
    fn within<T: Send + 'static>(secs: u64, f: impl FnOnce() -> T + Send + 'static) -> T {
        let (tx, rx) = std::sync::mpsc::channel();
        std::thread::Builder::new()
            .stack_size(8 << 20)
            .spawn(move || {
                let _ = tx.send(f());
            })
            .unwrap();
        rx.recv_timeout(std::time::Duration::from_secs(secs))
            .expect("did not finish: it hangs or crashed")
    }

    /// A hybrid file's `/XRefStm` past the end of the file was sliced without a check and
    /// panicked; it is ignored and the classic table still opens the file.
    #[test]
    fn an_xref_stream_offset_past_the_end_is_ignored() {
        let pdf = super::tests_support::build_pdf(&["0 0 m 10 10 l S"], None);
        let text = String::from_utf8(pdf).unwrap();
        for stm in ["999999999", "18446744073709551615"] {
            let hostile = text.replacen(
                "/Root 1 0 R >>",
                &format!("/Root 1 0 R /XRefStm {stm} >>"),
                1,
            );
            assert_ne!(hostile, text);
            let pages = within(10, move || {
                Doc::open(hostile.into_bytes()).map(|d| d.pages(10).len())
            });
            assert_eq!(pages, Some(1), "/XRefStm {stm}");
        }
    }

    #[test]
    fn a_length_that_points_at_itself_or_in_a_circle_is_not_followed() {
        let mut objs = TREE.to_vec();
        objs.push("<< /Length 4 0 R >>\nstream\nq Q\nendstream");
        let content = within(10, move || {
            let doc = Doc::open(scanned(&objs)).unwrap();
            let pages = doc.pages(5);
            doc.page_content(&pages[0])
        });
        assert!(content.unwrap().starts_with(b"q Q"));

        let mut objs = TREE.to_vec();
        objs.push("<< /Length 5 0 R >>\nstream\nq Q\nendstream");
        objs.push("<< /Length 4 0 R >>\nstream\nQ\nendstream");
        let pages = within(10, move || {
            Doc::open(scanned(&objs)).unwrap().pages(5).len()
        });
        assert_eq!(pages, 1);
    }

    #[test]
    fn object_streams_in_a_circle_or_with_a_huge_count_give_nothing() {
        let mut objs = TREE.to_vec();
        objs.push("<< /Length 3 >>\nstream\nq Q\nendstream");
        // 5: an object stream that says it holds 2^63 objects.
        objs.push(
            "<< /Type /ObjStm /N 9223372036854775807 /First 4 /Length 6 >>\nstream\n9 0 42\nendstream",
        );
        let found = within(10, move || {
            let mut doc = Doc::open(scanned(&objs)).unwrap();
            doc.locs.insert(9, Loc::InStream(5, 0));
            // 20 and 21 each in the other's stream.
            doc.locs.insert(20, Loc::InStream(21, 0));
            doc.locs.insert(21, Loc::InStream(20, 0));
            (doc.get(9), doc.get(20))
        });
        assert_eq!(found, (Obj::Int(42), Obj::Null));
    }

    /// Objects read one after the other from one object stream: each read inflated the whole
    /// stream again (here 16 MB, 4,000 times); the stream read last is kept.
    #[test]
    fn objects_from_one_object_stream_inflate_it_once() {
        let n = 4000u32;
        let mut table = String::new();
        let mut body = String::new();
        for i in 0..n {
            table.push_str(&format!("{} {} ", 100 + i, body.len()));
            body.push_str(&format!("{i} "));
        }
        let first = table.len();
        let mut data = format!("{table}{body}").into_bytes();
        data.resize(16 << 20, b' ');
        let packed = deflate(&data);
        let mut pdf = b"%PDF-1.4\n".to_vec();
        for (i, o) in TREE.iter().enumerate() {
            pdf.extend_from_slice(format!("{} 0 obj\n{o}\nendobj\n", i + 1).as_bytes());
        }
        pdf.extend_from_slice(b"4 0 obj\n<< /Length 3 >>\nstream\nq Q\nendstream\nendobj\n");
        pdf.extend_from_slice(
            format!(
                "5 0 obj\n<< /Type /ObjStm /N {n} /First {first} /Filter /FlateDecode /Length {} >>\nstream\n",
                packed.len()
            )
            .as_bytes(),
        );
        pdf.extend_from_slice(&packed);
        pdf.extend_from_slice(b"\nendstream\nendobj\ntrailer\n<< /Root 1 0 R >>\n%%EOF\n");
        let sum = within(10, move || {
            let mut doc = Doc::open(pdf).unwrap();
            for i in 0..n {
                doc.locs.insert(100 + i, Loc::InStream(5, i));
            }
            (0..n)
                .filter_map(|i| doc.get(100 + i).as_i64())
                .sum::<i64>()
        });
        assert_eq!(sum, i64::from(n) * i64::from(n - 1) / 2);
    }

    /// A rebuilt file (no cross-reference table) of many streams without `endstream`: each one
    /// was looked for from its start to the end of the file.
    #[test]
    fn streams_without_an_end_are_found_once() {
        // No `/Root` in the trailer, so the catalog is looked for in every object, and the
        // catalog comes last.
        let mut pdf = b"%PDF-1.4\n".to_vec();
        for i in 0..30_000u32 {
            pdf.extend_from_slice(
                format!(
                    "{} 0 obj\n<< /N {i} >>\nstream\nno end here\nendobj\n",
                    i + 3
                )
                .as_bytes(),
            );
        }
        pdf.extend_from_slice(b"2 0 obj\n<< /Type /Pages /Kids [] /Count 0 >>\nendobj\n");
        pdf.extend_from_slice(b"1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");
        pdf.extend_from_slice(b"trailer\n<< >>\n%%EOF\n");
        let opened = within(10, move || Doc::open(pdf).is_some());
        assert!(opened);
    }

    /// Pages that inherit their resources from the Pages node share one copy of them.
    #[test]
    fn inherited_resources_are_shared_by_the_pages() {
        let objs = [
            "<< /Type /Catalog /Pages 2 0 R >>",
            "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 /Resources << /Font << /F1 5 0 R >> >> >>",
            "<< /Type /Page /Parent 2 0 R >>",
            "<< /Type /Page /Parent 2 0 R >>",
            "<< /Type /Font >>",
        ];
        let doc = Doc::open(scanned(&objs)).unwrap();
        let pages = doc.pages(10);
        assert_eq!(pages.len(), 2);
        assert!(pages[0].resources.get("Font").is_some());
        assert!(std::rc::Rc::ptr_eq(
            &pages[0].resources,
            &pages[1].resources
        ));
    }

    /// Pages that each name the same /Resources object share one copy of it too: an indirect
    /// /Resources on the page was resolved and deep-copied for every page (#542 review).
    #[test]
    fn indirect_resources_are_shared_by_the_pages() {
        let objs = [
            "<< /Type /Catalog /Pages 2 0 R >>",
            "<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>",
            "<< /Type /Page /Parent 2 0 R /Resources 5 0 R >>",
            "<< /Type /Page /Parent 2 0 R /Resources 5 0 R >>",
            "<< /Font << /F1 6 0 R >> >>",
            "<< /Type /Font >>",
        ];
        let doc = Doc::open(scanned(&objs)).unwrap();
        let pages = doc.pages(10);
        assert_eq!(pages.len(), 2);
        assert!(pages[0].resources.get("Font").is_some());
        assert!(std::rc::Rc::ptr_eq(
            &pages[0].resources,
            &pages[1].resources
        ));
    }

    #[test]
    fn predictor_sizes_from_the_file_are_checked() {
        let mut parms = Dict::new();
        parms.insert("Predictor".into(), Obj::Int(2));
        parms.insert("Colors".into(), Obj::Int(1 << 32));
        parms.insert("Columns".into(), Obj::Int(1 << 29));
        assert_eq!(unpredict(&[1, 2, 3], &parms), None);
        let mut parms = Dict::new();
        parms.insert("Predictor".into(), Obj::Int(12));
        parms.insert("Columns".into(), Obj::Int(1 << 40));
        assert_eq!(unpredict(&[0, 1, 2, 3], &parms), None);
    }

    #[test]
    fn a_page_tree_that_repeats_itself_ends() {
        let objs = [
            "<< /Type /Catalog /Pages 2 0 R >>",
            "<< /Type /Pages /Kids 3 0 R >>",
            "[ << /Type /Pages /Kids 3 0 R >> << /Type /Pages /Kids 3 0 R >> ]",
        ];
        let n = within(20, move || {
            Doc::open(scanned(&objs)).unwrap().pages(5).len()
        });
        assert_eq!(n, 0);
    }

    #[test]
    fn page_content_has_a_total_limit() {
        // 1 MB of spaces, packed small, used 100 times by one page.
        let packed = deflate(&vec![b' '; 1 << 20]);
        let mut pdf = b"%PDF-1.4\n".to_vec();
        let refs = vec!["4 0 R"; 100].join(" ");
        for (i, o) in [
            "<< /Type /Catalog /Pages 2 0 R >>".to_owned(),
            "<< /Type /Pages /Kids [3 0 R] >>".to_owned(),
            format!("<< /Type /Page /Contents [{refs}] >>"),
        ]
        .iter()
        .enumerate()
        {
            pdf.extend_from_slice(format!("{} 0 obj\n{o}\nendobj\n", i + 1).as_bytes());
        }
        pdf.extend_from_slice(
            format!(
                "4 0 obj\n<< /Filter /FlateDecode /Length {} >>\nstream\n",
                packed.len()
            )
            .as_bytes(),
        );
        pdf.extend_from_slice(&packed);
        pdf.extend_from_slice(b"\nendstream\nendobj\ntrailer\n<< /Root 1 0 R >>\n%%EOF\n");
        let doc = Doc::open(pdf).unwrap();
        let pages = doc.pages(5);
        assert_eq!(doc.page_content(&pages[0]), None);
    }

    #[test]
    fn reads_objects_and_pages() {
        let pdf = tiny("1 0 0 RG 2 w 10 10 m 100 100 l S");
        let doc = Doc::open(pdf).unwrap();
        assert_eq!(doc.kind, XrefKind::Table);
        let pages = doc.pages(10);
        assert_eq!(pages.len(), 1);
        assert_eq!(pages[0].visible_size(), (600.0, 800.0));
        let content = doc.page_content(&pages[0]).unwrap();
        assert!(content.starts_with(b"1 0 0 RG"));
    }

    #[test]
    fn strings_names_and_numbers() {
        let mut lx = Lexer::new(br"(a\(b\)\101) <414> /A#20B -.5 3. [1 2 0 R] <</K (x)>>", 0);
        assert_eq!(lx.object(), Some(Obj::Str(b"a(b)A".to_vec())));
        assert_eq!(lx.object(), Some(Obj::Str(vec![0x41, 0x40])));
        assert_eq!(lx.object(), Some(Obj::Name("A B".into())));
        assert_eq!(lx.object(), Some(Obj::Real(-0.5)));
        assert_eq!(lx.object(), Some(Obj::Real(3.0)));
        assert_eq!(
            lx.object(),
            Some(Obj::Array(vec![Obj::Int(1), Obj::Ref((2, 0))]))
        );
        let Some(Obj::Dict(d)) = lx.object() else {
            panic!()
        };
        assert_eq!(d.get("K"), Some(&Obj::Str(b"x".to_vec())));
    }

    #[test]
    fn flate_with_png_predictor() {
        // Two rows of 3 bytes, "Up" filtered.
        let raw = [2u8, 1, 2, 3, 2, 1, 1, 1];
        let mut parms = Dict::new();
        parms.insert("Predictor".into(), Obj::Int(12));
        parms.insert("Columns".into(), Obj::Int(3));
        assert_eq!(unpredict(&raw, &parms).unwrap(), vec![1, 2, 3, 2, 3, 4]);
        let doc = Doc::open(tiny("")).unwrap();
        let mut d = Dict::new();
        d.insert("Filter".into(), Obj::Name("FlateDecode".into()));
        assert_eq!(decode(&d, &deflate(b"hello"), &doc).unwrap(), b"hello");
        assert_eq!(ascii85(b"<~9jqo^~>").unwrap(), b"Man ");
        assert_eq!(ascii85(b"<~9jn~>").unwrap(), b"Ma");
    }

    #[test]
    fn updates_are_appended_and_read_back() {
        let pdf = tiny("0 0 1 RG 5 5 m 50 50 l S");
        let doc = Doc::open(pdf.clone()).unwrap();
        let mut objs = BTreeMap::new();
        let mut d = Dict::new();
        d.insert("Filter".into(), Obj::Name("FlateDecode".into()));
        objs.insert(4, Obj::Stream(d, deflate(b"% nothing\n")));
        let updated = incremental_update(&doc, &objs).unwrap();
        assert!(updated.starts_with(&pdf));
        let again = Doc::open(updated).unwrap();
        let page = &again.pages(1)[0];
        assert_eq!(again.page_content(page).unwrap(), b"% nothing\n\n");
    }

    #[test]
    fn a_file_without_cross_references_is_rebuilt() {
        let mut pdf = tiny("1 w 0 0 m 1 1 l S");
        let at = rfind(&pdf, b"\nxref").unwrap() + 1;
        pdf.truncate(at);
        let doc = Doc::open(pdf).unwrap();
        assert_eq!(doc.kind, XrefKind::Rebuilt);
        assert_eq!(doc.pages(5).len(), 1);
        assert!(incremental_update(&doc, &BTreeMap::new()).is_none());
    }
}
