// SPDX-License-Identifier: GPL-3.0-or-later

//! Database views (MD-19): `.base` files and `base` blocks in notes, in
//! Obsidian's Bases format. Views are tables, kanban boards (grouped by a
//! property), lists and cards. Filters, formulas and sorts use the fixed
//! expression subset in [`expr`]; anything else gives a notice and no rows.
//! The `.base` text is never rewritten by a query, so keys Inkstead does
//! not know survive.

pub mod expr;

use std::cell::OnceCell;
use std::collections::HashMap;
use std::sync::{Arc, Mutex, OnceLock};

use chrono::NaiveDate;
use serde_json::{Map, Value as Json};

use crate::error::{Error, Result};
use crate::library::Library;
use crate::markdown::patch::{self, YamlValue};
use crate::markdown::props;
use crate::paths;
use crate::tree::{ItemKind, LibraryItem};
use expr::{Expr, Row, Unsupported, Value};

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BaseView {
    pub name: String,
    /// `table`, `kanban`, `list` or `cards`.
    pub kind: String,
    pub group_by: Option<String>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BaseRow {
    pub path: String,
    /// One per column, as text (lists as JSON).
    pub cells: Vec<String>,
    pub group: String,
    /// For cards: the image property's value.
    pub cover: Option<String>,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct BaseResult {
    pub views: Vec<BaseView>,
    /// Column properties (`file.name`, `status`, `formula.ppu`).
    pub columns: Vec<String>,
    /// Column titles (`displayName` or the property).
    pub titles: Vec<String>,
    pub rows: Vec<BaseRow>,
    /// Group values in order (kanban columns), `""` for none.
    pub groups: Vec<String>,
    /// Set when the base uses something Inkstead does not support; then
    /// there are no rows.
    pub unsupported: Option<String>,
    pub read_only: bool,
}

/// A note's data for a query.
struct NoteData {
    path: String,
    props: Map<String, Json>,
    text: Arc<String>,
    mtime: i64,
    ctime: i64,
    size: u64,
}

type NoteCache = HashMap<(String, String), (i64, u64, Arc<NoteData>)>;

fn note_cache() -> &'static Mutex<NoteCache> {
    static CACHE: OnceLock<Mutex<NoteCache>> = OnceLock::new();
    CACHE.get_or_init(Mutex::default)
}

/// Kanban columns seen per base view (see [`Library::base_query`]).
fn seen_groups() -> &'static Mutex<HashMap<String, Vec<String>>> {
    static SEEN: OnceLock<Mutex<HashMap<String, Vec<String>>>> = OnceLock::new();
    SEEN.get_or_init(Mutex::default)
}

struct RowCtx<'a> {
    note: &'a NoteData,
    formulas: &'a [(String, Expr)],
    today: NaiveDate,
    tags: OnceCell<Vec<String>>,
    links: OnceCell<Vec<String>>,
    depth: std::cell::Cell<u8>,
}

impl RowCtx<'_> {
    fn tags(&self) -> &Vec<String> {
        self.tags.get_or_init(|| {
            let mut out: Vec<String> = props::tags(&self.note.text)
                .into_iter()
                .map(|t| t.to_lowercase())
                .collect();
            let body_start = props::front_matter(&self.note.text).map_or(0, |(_, b)| b.end);
            for r in crate::markdown::find_tags(&self.note.text, body_start..self.note.text.len()) {
                out.push(self.note.text[r].trim_start_matches('#').to_lowercase());
            }
            out
        })
    }

    fn links(&self) -> &Vec<String> {
        self.links.get_or_init(|| {
            let t = &self.note.text;
            let mut out = Vec::new();
            for (i, _) in t.match_indices("[[") {
                if let Some(end) = t[i + 2..].find("]]") {
                    let inner = &t[i + 2..i + 2 + end];
                    let target = inner.split(['|', '#']).next().unwrap_or(inner);
                    out.push(link_key(target));
                }
            }
            for (i, _) in t.match_indices("](") {
                if let Some(end) = t[i + 2..].find(')') {
                    out.push(link_key(&t[i + 2..i + 2 + end]));
                }
            }
            for v in self.note.props.values() {
                for s in json_strings(v) {
                    if let Some(inner) = s.strip_prefix("[[").and_then(|r| r.strip_suffix("]]")) {
                        out.push(link_key(inner.split(['|', '#']).next().unwrap_or(inner)));
                    }
                }
            }
            out
        })
    }
}

fn json_strings(v: &Json) -> Vec<String> {
    match v {
        Json::String(s) => vec![s.clone()],
        Json::Array(a) => a.iter().flat_map(json_strings).collect(),
        _ => Vec::new(),
    }
}

fn link_key(target: &str) -> String {
    let t = target.trim();
    let name = t.rsplit('/').next().unwrap_or(t);
    name.strip_suffix(".md").unwrap_or(name).to_lowercase()
}

fn file_time(ms: i64) -> Value {
    let dt = crate::templates::local_time(ms);
    Value::Str(dt.format("%Y-%m-%d %H:%M").to_string())
}

impl Row for RowCtx<'_> {
    fn note(&self, key: &str) -> Value {
        if key == "tags" {
            return Value::List(self.tags().iter().map(|t| Value::Str(t.clone())).collect());
        }
        self.note
            .props
            .get(key)
            .map_or(Value::Null, Value::from_json)
    }

    fn file(&self, field: &str) -> Value {
        let path = &self.note.path;
        let name = paths::name(path);
        let (stem, ext) = paths::split_ext(name);
        match field {
            "name" | "basename" => Value::Str(stem.to_owned()),
            "path" => Value::Str(path.clone()),
            "folder" => Value::Str(paths::parent(path).to_owned()),
            "ext" => Value::Str(ext.unwrap_or_default().to_owned()),
            "mtime" => file_time(self.note.mtime),
            "ctime" => file_time(self.note.ctime),
            "size" => Value::Num(self.note.size as f64),
            "tags" => Value::List(self.tags().iter().map(|t| Value::Str(t.clone())).collect()),
            "links" => Value::List(self.links().iter().map(|t| Value::Str(t.clone())).collect()),
            _ => Value::Null,
        }
    }

    fn formula(&self, name: &str) -> Value {
        // Formulas may use other formulas; a cycle gives nothing.
        if self.depth.get() > 8 {
            return Value::Null;
        }
        let Some((_, e)) = self.formulas.iter().find(|(n, _)| n == name) else {
            return Value::Null;
        };
        self.depth.set(self.depth.get() + 1);
        let v = expr::eval(e, self);
        self.depth.set(self.depth.get() - 1);
        v
    }

    fn has_tag(&self, tag: &str) -> bool {
        let tag = tag.to_lowercase();
        self.tags()
            .iter()
            .any(|t| *t == tag || t.starts_with(&format!("{tag}/")))
    }

    fn has_link(&self, target: &str) -> bool {
        let key = link_key(target);
        self.links().contains(&key)
    }

    fn today(&self) -> NaiveDate {
        self.today
    }
}

/// A filter tree: an expression, or `and`/`or`/`not` lists.
#[derive(Clone, Debug)]
enum Filter {
    Expr(Expr),
    And(Vec<Filter>),
    Or(Vec<Filter>),
    Not(Vec<Filter>),
}

fn filter_of(v: &Json) -> std::result::Result<Option<Filter>, Unsupported> {
    Ok(Some(match v {
        Json::Null => return Ok(None),
        Json::String(s) => Filter::Expr(expr::parse(s)?),
        Json::Bool(b) => Filter::Expr(Expr::Lit(Value::Bool(*b))),
        Json::Object(map) => {
            let mut parts = Vec::new();
            for (k, list) in map {
                let items: Vec<Filter> = match list {
                    Json::Array(a) => a
                        .iter()
                        .map(filter_of)
                        .collect::<std::result::Result<Vec<_>, _>>()?
                        .into_iter()
                        .flatten()
                        .collect(),
                    other => filter_of(other)?.into_iter().collect(),
                };
                parts.push(match k.as_str() {
                    "and" => Filter::And(items),
                    "or" => Filter::Or(items),
                    "not" => Filter::Not(items),
                    other => return Err(Unsupported(format!("the filter key {other:?}"))),
                });
            }
            Filter::And(parts)
        }
        Json::Array(a) => Filter::And(
            a.iter()
                .map(filter_of)
                .collect::<std::result::Result<Vec<_>, _>>()?
                .into_iter()
                .flatten()
                .collect(),
        ),
        Json::Number(_) => return Err(Unsupported("a number as a filter".into())),
    }))
}

fn passes(f: &Filter, row: &dyn Row) -> bool {
    match f {
        Filter::Expr(e) => expr::eval(e, row).truthy(),
        Filter::And(items) => items.iter().all(|x| passes(x, row)),
        Filter::Or(items) => items.is_empty() || items.iter().any(|x| passes(x, row)),
        Filter::Not(items) => !items.iter().any(|x| passes(x, row)),
    }
}

/// A property reference (`status`, `note.status`, `file.name`,
/// `formula.x`) as an expression.
fn prop_expr(p: &str) -> std::result::Result<Expr, Unsupported> {
    expr::parse(p.trim())
}

/// A parsed base.
struct Base {
    filters: Option<Filter>,
    formulas: Vec<(String, Expr)>,
    titles: HashMap<String, String>,
    views: Vec<(BaseView, Json)>,
}

fn parse_base(text: &str) -> std::result::Result<Base, Unsupported> {
    let json =
        props::yaml_json(text).ok_or_else(|| Unsupported("YAML that cannot be read".into()))?;
    let empty = Map::new();
    let map = json.as_object().unwrap_or(&empty);
    let filters = match map.get("filters") {
        Some(f) => filter_of(f)?,
        None => None,
    };
    let mut formulas = Vec::new();
    if let Some(Json::Object(f)) = map.get("formulas") {
        for (name, v) in f {
            let src = match v {
                Json::String(s) => s.clone(),
                other => other.to_string(),
            };
            formulas.push((name.clone(), expr::parse(&src)?));
        }
    }
    let mut titles = HashMap::new();
    if let Some(Json::Object(p)) = map.get("properties") {
        for (name, v) in p {
            if let Some(d) = v.get("displayName").and_then(Json::as_str) {
                titles.insert(name.clone(), d.to_owned());
            }
        }
    }
    let mut views = Vec::new();
    if let Some(Json::Array(list)) = map.get("views") {
        for (i, v) in list.iter().enumerate() {
            let kind = v
                .get("type")
                .and_then(Json::as_str)
                .unwrap_or("table")
                .to_lowercase();
            let kind = match kind.as_str() {
                "table" | "kanban" | "list" | "cards" => kind,
                "board" => "kanban".to_owned(),
                other => return Err(Unsupported(format!("the view type {other:?}"))),
            };
            let group_by = match v.get("groupBy").or_else(|| v.get("group_by")) {
                Some(Json::String(s)) => Some(s.clone()),
                Some(Json::Object(g)) => {
                    g.get("property").and_then(Json::as_str).map(str::to_owned)
                }
                _ => None,
            };
            let name = v
                .get("name")
                .and_then(Json::as_str)
                .map_or_else(|| format!("View {}", i + 1), str::to_owned);
            views.push((
                BaseView {
                    name,
                    kind,
                    group_by,
                },
                v.clone(),
            ));
        }
    }
    if views.is_empty() {
        views.push((
            BaseView {
                name: "Table".into(),
                kind: "table".into(),
                group_by: None,
            },
            Json::Null,
        ));
    }
    Ok(Base {
        filters,
        formulas,
        titles,
        views,
    })
}

/// The text of the `index`-th `base` block of a note.
fn base_block(text: &str, index: usize) -> Option<String> {
    base_blocks(text).into_iter().nth(index)
}
fn base_blocks(text: &str) -> Vec<String> {
    let mut blocks = Vec::new();
    let mut lines = text.split_inclusive('\n');
    while let Some(line) = lines.next() {
        let t = line.trim_start();
        let fence = if t.starts_with("```") {
            "```"
        } else if t.starts_with("~~~") {
            "~~~"
        } else {
            continue;
        };
        let lang = t
            .trim_start_matches(fence.chars().next().unwrap_or('`'))
            .trim();
        let mut body = String::new();
        let is_base = lang.split_whitespace().next() == Some("base");
        for inner in lines.by_ref() {
            if inner.trim_start().starts_with(fence)
                && inner
                    .trim()
                    .trim_start_matches(fence.chars().next().unwrap_or('`'))
                    .is_empty()
            {
                break;
            }
            body.push_str(inner);
        }
        if is_base {
            blocks.push(body);
        }
    }
    blocks
}

fn view_props(v: &Json, key: &str) -> Vec<String> {
    match v.get(key) {
        Some(Json::Array(a)) => a
            .iter()
            .filter_map(|x| match x {
                Json::String(s) => Some(s.clone()),
                Json::Object(o) => o.get("property").and_then(Json::as_str).map(str::to_owned),
                _ => None,
            })
            .collect(),
        Some(Json::String(s)) => vec![s.clone()],
        _ => Vec::new(),
    }
}

impl Library {
    /// Front matter and file data of every note (cached while files stay).
    fn base_notes(&self) -> Result<Vec<Arc<NoteData>>> {
        let mut out = Vec::new();
        let mut cache = note_cache().lock().unwrap_or_else(|e| e.into_inner());
        for s in self.walk("")? {
            if s.kind != ItemKind::Note {
                continue;
            }
            let key = (self.id().to_owned(), s.path.clone());
            if let Some((m, z, d)) = cache.get(&key)
                && *m == s.mtime
                && *z == s.size
            {
                out.push(Arc::clone(d));
                continue;
            }
            let abs = paths::fs_path(self.root(), &s.path);
            let Ok(text) = std::fs::read_to_string(&abs) else {
                continue;
            };
            let ctime = std::fs::metadata(&abs)
                .ok()
                .and_then(|m| m.created().ok())
                .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                .map_or(s.mtime, |d| d.as_millis() as i64);
            let data = Arc::new(NoteData {
                path: s.path.clone(),
                props: props::front_matter_json(&text),
                text: Arc::new(text),
                mtime: s.mtime,
                ctime,
                size: s.size,
            });
            cache.insert(key, (s.mtime, s.size, Arc::clone(&data)));
            out.push(data);
        }
        Ok(out)
    }

    fn base_text(&self, source: &str) -> Result<(String, String)> {
        match source.rsplit_once('#') {
            Some((note, index))
                if note.ends_with(".md") || crate::vault::is_encrypted_path(note) =>
            {
                let rel = paths::normalize(note)?;
                let i: usize = index.parse().map_err(|_| {
                    Error::InvalidArgument(format!("{source:?} is not a base source"))
                })?;
                let text = if crate::vault::is_encrypted_path(&rel) {
                    let _guard = self.lock_tree();
                    let tree = self.tree();
                    let id = tree
                        .id_at(&rel)
                        .ok_or_else(|| Error::NotFound("note".into()))?;
                    self.note_snapshot(id, &rel)?
                } else {
                    self.read_text(&rel)?
                };
                let block = base_block(&text, i)
                    .ok_or_else(|| Error::NotFound(format!("base block {i} in {rel}")))?;
                Ok((rel, block))
            }
            _ => {
                let rel = paths::normalize(source)?;
                Ok((rel.clone(), self.read_text(&rel)?))
            }
        }
    }

    /// Runs a view (`""` for the first) of a base (`x.base`, or
    /// `note.md#<index>` for the index-th `base` block of a note). Rows
    /// `offset` to `offset + limit` (0 for all).
    pub fn base_query(
        &self,
        source: &str,
        view: &str,
        offset: u32,
        limit: u32,
    ) -> Result<BaseResult> {
        let (_rel, text) = self.base_text(source)?;
        let base = match parse_base(&text) {
            Ok(b) => b,
            Err(Unsupported(what)) => {
                return Ok(BaseResult {
                    unsupported: Some(format!(
                        "This view uses {what}, which Inkstead doesn't support yet."
                    )),
                    read_only: true,
                    ..BaseResult::default()
                });
            }
        };
        let views: Vec<BaseView> = base.views.iter().map(|(v, _)| v.clone()).collect();
        let (chosen, raw) = base
            .views
            .iter()
            .find(|(v, _)| view.is_empty() || v.name == view)
            .cloned()
            .ok_or_else(|| Error::NotFound(format!("view {view:?}")))?;
        let prepared = (|| -> std::result::Result<_, Unsupported> {
            let view_filter = match raw.get("filters") {
                Some(f) => filter_of(f)?,
                None => None,
            };
            let mut columns = view_props(&raw, "order");
            if columns.is_empty() {
                columns.push("file.name".to_owned());
            }
            let col_exprs = columns
                .iter()
                .map(|c| prop_expr(c))
                .collect::<std::result::Result<Vec<_>, _>>()?;
            let mut sorts = Vec::new();
            if let Some(Json::Array(list)) = raw.get("sort") {
                for s in list {
                    let (p, dir) = match s {
                        Json::String(p) => (p.clone(), "ASC".to_owned()),
                        Json::Object(o) => (
                            o.get("property")
                                .and_then(Json::as_str)
                                .unwrap_or_default()
                                .to_owned(),
                            o.get("direction")
                                .and_then(Json::as_str)
                                .unwrap_or("ASC")
                                .to_uppercase(),
                        ),
                        _ => continue,
                    };
                    sorts.push((prop_expr(&p)?, dir == "DESC"));
                }
            }
            let group = chosen.group_by.as_deref().map(prop_expr).transpose()?;
            let group_desc = raw
                .get("groupBy")
                .and_then(|g| g.get("direction"))
                .and_then(Json::as_str)
                .is_some_and(|d| d.eq_ignore_ascii_case("DESC"));
            let cover = raw
                .get("image")
                .and_then(Json::as_str)
                .map(prop_expr)
                .transpose()?;
            let limit_view = raw.get("limit").and_then(Json::as_u64);
            Ok((
                view_filter,
                columns,
                col_exprs,
                sorts,
                group,
                group_desc,
                cover,
                limit_view,
            ))
        })();
        let (view_filter, columns, col_exprs, sorts, group, group_desc, cover, limit_view) =
            match prepared {
                Ok(p) => p,
                Err(Unsupported(what)) => {
                    return Ok(BaseResult {
                        views,
                        unsupported: Some(format!(
                            "This view uses {what}, which Inkstead doesn't support yet."
                        )),
                        read_only: true,
                        ..BaseResult::default()
                    });
                }
            };
        let titles = columns
            .iter()
            .map(|c| {
                let key = c.strip_prefix("note.").unwrap_or(c);
                base.titles
                    .get(c)
                    .or_else(|| base.titles.get(key))
                    .cloned()
                    .unwrap_or_else(|| match c.as_str() {
                        "file.name" => "Name".to_owned(),
                        _ => key.strip_prefix("formula.").unwrap_or(key).to_owned(),
                    })
            })
            .collect();
        let today = crate::templates::local_time(0).date_naive();
        let notes = self.base_notes()?;
        struct Hit {
            path: String,
            cells: Vec<Value>,
            sort: Vec<Value>,
            group: Value,
            cover: Option<String>,
        }
        let mut hits: Vec<Hit> = Vec::new();
        for n in &notes {
            let row = RowCtx {
                note: n,
                formulas: &base.formulas,
                today,
                tags: OnceCell::new(),
                links: OnceCell::new(),
                depth: std::cell::Cell::new(0),
            };
            if let Some(f) = &base.filters
                && !passes(f, &row)
            {
                continue;
            }
            if let Some(f) = &view_filter
                && !passes(f, &row)
            {
                continue;
            }
            hits.push(Hit {
                path: n.path.clone(),
                cells: col_exprs.iter().map(|e| expr::eval(e, &row)).collect(),
                sort: sorts.iter().map(|(e, _)| expr::eval(e, &row)).collect(),
                group: group.as_ref().map_or(Value::Null, |g| expr::eval(g, &row)),
                cover: cover
                    .as_ref()
                    .map(|c| expr::eval(c, &row).text())
                    .filter(|s| !s.is_empty()),
            });
        }
        let group_text = |v: &Value| match v {
            Value::List(l) => l.first().map(Value::text).unwrap_or_default(),
            other => other.text(),
        };
        hits.sort_by(|a, b| {
            let mut o = std::cmp::Ordering::Equal;
            if group.is_some() {
                o = expr::compare(
                    &Value::Str(group_text(&a.group)),
                    &Value::Str(group_text(&b.group)),
                );
                if group_desc {
                    o = o.reverse();
                }
            }
            for (i, (_, desc)) in sorts.iter().enumerate() {
                if o.is_ne() {
                    break;
                }
                o = expr::compare(&a.sort[i], &b.sort[i]);
                if *desc {
                    o = o.reverse();
                }
            }
            o.then_with(|| crate::text::natural_cmp(&a.path, &b.path))
        });
        if let Some(l) = limit_view {
            hits.truncate(l as usize);
        }
        let mut groups: Vec<String> = Vec::new();
        if group.is_some() {
            for h in &hits {
                let g = group_text(&h.group);
                if !groups.contains(&g) {
                    groups.push(g);
                }
            }
            // A column whose last card moved out stays, so the card can
            // go back (M6): the columns seen for this view while the app
            // runs are kept until the base itself changes.
            let key = format!(
                "{}\u{1f}{source}\u{1f}{}\u{1f}{}",
                self.root().display(),
                chosen.name,
                blake3::hash(text.as_bytes()).to_hex()
            );
            let mut seen = seen_groups().lock().unwrap_or_else(|e| e.into_inner());
            let known = seen.entry(key).or_default();
            for g in known.iter() {
                if !groups.contains(g) {
                    groups.push(g.clone());
                }
            }
            groups.sort_by(|a, b| {
                let o = expr::compare(&Value::Str(a.clone()), &Value::Str(b.clone()));
                if group_desc { o.reverse() } else { o }
            });
            known.clone_from(&groups);
        }
        let rows = hits
            .into_iter()
            .skip(offset as usize)
            .take(if limit == 0 {
                usize::MAX
            } else {
                limit as usize
            })
            .map(|h| BaseRow {
                group: group_text(&h.group),
                path: h.path,
                cells: h.cells.iter().map(Value::text).collect(),
                cover: h.cover,
            })
            .collect();
        Ok(BaseResult {
            views,
            columns,
            titles,
            rows,
            groups,
            unsupported: None,
            read_only: false,
        })
    }

    /// Sets a note property (`""` removes it; a JSON array becomes a
    /// list). Only that key's lines change.
    pub fn set_note_property(&self, path: &str, key: &str, value: &str) -> Result<()> {
        let rel = paths::normalize(path)?;
        let key = key
            .trim()
            .strip_prefix("note.")
            .unwrap_or(key.trim())
            .to_owned();
        if key.is_empty() || key.starts_with("file.") || key.starts_with("formula.") {
            return Err(Error::InvalidArgument(format!("{key:?} cannot be set")));
        }
        let v = (!value.is_empty()).then(|| YamlValue::from_input(value));
        self.edit_text(&rel, |text| {
            Some(patch::set_property(text, &key, v.as_ref()))
        })?;
        Ok(())
    }

    /// A new note in a kanban column: made next to the base (or the note
    /// holding the block), with the view's group property set to `group`.
    pub fn create_note_in_group(
        &self,
        source: &str,
        view: &str,
        group: &str,
        title: &str,
    ) -> Result<LibraryItem> {
        let (rel, text) = self.base_text(source)?;
        let folder = paths::parent(&rel).to_owned();
        let item = self.create_note(&folder, title)?;
        if let Ok(base) = parse_base(&text)
            && let Some((v, _)) = base
                .views
                .iter()
                .find(|(v, _)| view.is_empty() || v.name == view)
            && let Some(prop) = &v.group_by
        {
            let key = prop.strip_prefix("note.").unwrap_or(prop);
            if !key.starts_with("file.") && !key.starts_with("formula.") && !group.is_empty() {
                self.set_note_property(&item.path, key, group)?;
            }
        }
        self.item(&item.path)
    }

    /// A new `.base` file with one table view over the notes in `scope`
    /// (a folder; `""` for the whole library).
    pub fn new_base(&self, parent: &str, name: &str, scope: &str) -> Result<LibraryItem> {
        let parent = paths::normalize(parent)?;
        let dir = paths::fs_path(self.root(), &parent);
        let stem = crate::util::safe_file_stem(name.trim());
        let file = crate::util::unique_name(&dir, &stem, ".base")?;
        let rel = paths::join(&parent, &file);
        let scope = scope.trim().trim_matches('/');
        let mut text = String::new();
        if !scope.is_empty() {
            let filter = format!("file.inFolder(\"{}\")", scope.replace('"', "\\\""));
            text.push_str(&format!(
                "filters:\n  and:\n    - {}\n",
                patch::scalar(&filter)
            ));
        }
        text.push_str("views:\n  - type: table\n    name: Table\n    order:\n      - file.name\n");
        self.ensure_text_item(&rel, true)?;
        self.edit_text(&rel, |_| Some(text))?;
        self.item(&rel)
    }
}

#[cfg(test)]
mod tests;

mod overview;
pub use overview::*;
