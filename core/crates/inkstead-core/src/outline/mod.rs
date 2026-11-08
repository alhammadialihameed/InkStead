// SPDX-License-Identifier: GPL-3.0-or-later

//! The notebook outline (PAG-13): a tree of headings that point at a spot
//! on a page. Items live in the notebook document's `outline` map, one
//! nested map per item, so two devices can rename and reorder items at
//! the same time. `book.json` lists them as an array:
//!
//! ```json
//! "outline": [
//!   { "id": "u-...", "order": "a0", "page": "p-...", "title": "Cells", "y": 120 },
//!   { "id": "u-...", "order": "a1", "page": "p-...", "parent": "u-...", "title": "Mitosis", "y": 0 }
//! ]
//! ```
//!
//! An item whose page was deleted stays, marked `page_deleted`, so the
//! outline can show it greyed out and restoring the page brings it back.

pub mod handwriting;

use serde_json::{Value, json};
use yrs::{Any, In, Map, MapPrelim, MapRef, Out, ReadTxn, Transact, TransactionMut};

use crate::doc::notebook::Notebook;
use crate::doc::{any_string, get_f64, get_str};
use crate::error::{Error, Result};
use crate::ids::PageId;

/// An outline item as the apps get it.
#[derive(Clone, Debug, PartialEq)]
pub struct OutlineItem {
    pub id: String,
    pub title: String,
    pub page_id: String,
    /// Where on the page the heading points, pt from the top.
    pub y: f64,
    pub parent: Option<String>,
    pub order: String,
    /// The page is deleted (in the page trash).
    pub page_deleted: bool,
}

fn new_id() -> String {
    format!("u-{}", ulid::Ulid::generate())
}

/// Writes an item from its `book.json` form.
pub(crate) fn insert_item(outline: &MapRef, txn: &mut TransactionMut, id: &str, item: &Value) {
    let s = |k: &str| item.get(k).and_then(Value::as_str).unwrap_or("").to_owned();
    let mut fields: Vec<(&str, In)> = vec![
        ("title", In::Any(any_string(&s("title")))),
        ("page", In::Any(any_string(&s("page")))),
        ("order", In::Any(any_string(&s("order")))),
        (
            "y",
            In::Any(Any::from(
                item.get("y").and_then(Value::as_f64).unwrap_or(0.0),
            )),
        ),
    ];
    if let Some(p) = item.get("parent").and_then(Value::as_str) {
        fields.push(("parent", In::Any(any_string(p))));
    }
    outline.insert(txn, id, MapPrelim::from_iter(fields));
}

fn num(v: f64) -> Value {
    crate::objects::num(v)
}

/// Every item in its `book.json` form, sorted by order and id.
pub(crate) fn read_items<T: ReadTxn>(outline: &MapRef, txn: &T) -> Vec<Value> {
    let mut items: Vec<(String, String, Value)> = outline
        .iter(txn)
        .filter_map(|(id, v)| {
            let Out::YMap(m) = v else { return None };
            let order = get_str(&m, txn, "order").unwrap_or_default();
            let mut item = json!({
                "id": id,
                "order": order,
                "page": get_str(&m, txn, "page").unwrap_or_default(),
                "title": get_str(&m, txn, "title").unwrap_or_default(),
                "y": num(get_f64(&m, txn, "y").unwrap_or(0.0)),
            });
            if let Some(p) = get_str(&m, txn, "parent") {
                item["parent"] = json!(p);
            }
            Some((order, id.to_owned(), item))
        })
        .collect();
    items.sort_by(|a, b| a.0.cmp(&b.0).then(a.1.cmp(&b.1)));
    items.into_iter().map(|(_, _, v)| v).collect()
}

impl Notebook {
    /// The outline, in order (parents before their children keep their own
    /// order keys; the apps build the tree from `parent`).
    pub fn outline(&self) -> Vec<OutlineItem> {
        let deleted: std::collections::HashSet<String> = self
            .all_pages()
            .into_iter()
            .filter(|p| p.deleted_at.is_some())
            .map(|p| p.id.to_string())
            .collect();
        let txn = self.state.doc.transact();
        read_items(&self.outline, &txn)
            .into_iter()
            .map(|v| {
                let s = |k: &str| v.get(k).and_then(Value::as_str).unwrap_or("").to_owned();
                OutlineItem {
                    id: s("id"),
                    title: s("title"),
                    page_id: s("page"),
                    y: v.get("y").and_then(Value::as_f64).unwrap_or(0.0),
                    parent: v.get("parent").and_then(Value::as_str).map(str::to_owned),
                    order: s("order"),
                    page_deleted: deleted.contains(&s("page")),
                }
            })
            .collect()
    }

    /// Adds an outline item after the last one under `parent`.
    pub fn add_outline(
        &self,
        title: &str,
        page_id: &PageId,
        y: f64,
        parent: Option<&str>,
    ) -> Result<OutlineItem> {
        if !self.page_ids().contains(page_id) {
            return Err(Error::NotFound(format!("page {page_id}")));
        }
        let items = self.outline();
        if let Some(p) = parent
            && !items.iter().any(|i| i.id == p)
        {
            return Err(Error::NotFound(format!("outline item {p}")));
        }
        let last = items
            .iter()
            .filter(|i| i.parent.as_deref() == parent)
            .map(|i| i.order.as_str())
            .max();
        let order =
            crate::order::key_after(last).map_err(|e| Error::InvalidArgument(e.to_string()))?;
        let id = new_id();
        let mut item = json!({ "title": title, "page": page_id.as_str(), "order": order, "y": y });
        if let Some(p) = parent {
            item["parent"] = json!(p);
        }
        {
            let mut txn = self
                .state
                .doc
                .transact_mut_with(crate::crdt::origin::LOCAL_UI);
            insert_item(&self.outline, &mut txn, &id, &item);
        }
        self.save()?;
        self.outline()
            .into_iter()
            .find(|i| i.id == id)
            .ok_or(Error::NotFound(id))
    }

    /// Changes an item's title, target, parent or order; only fields that
    /// differ are written.
    pub fn update_outline(&self, item: &OutlineItem) -> Result<()> {
        let now = self
            .outline()
            .into_iter()
            .find(|i| i.id == item.id)
            .ok_or_else(|| Error::NotFound(format!("outline item {}", item.id)))?;
        if let Some(p) = &item.parent {
            // No cycles: the new parent may not be the item or below it.
            let all = self.outline();
            let mut cur = Some(p.clone());
            while let Some(c) = cur {
                if c == item.id {
                    return Err(Error::InvalidArgument(
                        "an outline item cannot be its own parent".into(),
                    ));
                }
                cur = all
                    .iter()
                    .find(|i| i.id == c)
                    .and_then(|i| i.parent.clone());
            }
        }
        {
            let mut txn = self
                .state
                .doc
                .transact_mut_with(crate::crdt::origin::LOCAL_UI);
            let Some(Out::YMap(m)) = self.outline.get(&txn, &item.id) else {
                return Err(Error::NotFound(item.id.clone()));
            };
            if now.title != item.title {
                m.insert(&mut txn, "title", any_string(&item.title));
            }
            if now.page_id != item.page_id {
                m.insert(&mut txn, "page", any_string(&item.page_id));
            }
            if now.y != item.y {
                m.insert(&mut txn, "y", Any::from(item.y));
            }
            if now.order != item.order && crate::order::is_valid_key(&item.order) {
                m.insert(&mut txn, "order", any_string(&item.order));
            }
            if now.parent != item.parent {
                match &item.parent {
                    Some(p) => {
                        m.insert(&mut txn, "parent", any_string(p));
                    }
                    None => {
                        m.remove(&mut txn, "parent");
                    }
                }
            }
        }
        self.save()
    }

    /// Deletes an item; its children move up to its parent.
    pub fn delete_outline(&self, id: &str) -> Result<()> {
        let items = self.outline();
        let Some(item) = items.iter().find(|i| i.id == id) else {
            return Err(Error::NotFound(format!("outline item {id}")));
        };
        {
            let mut txn = self
                .state
                .doc
                .transact_mut_with(crate::crdt::origin::LOCAL_UI);
            for child in items.iter().filter(|i| i.parent.as_deref() == Some(id)) {
                if let Some(Out::YMap(m)) = self.outline.get(&txn, &child.id) {
                    match &item.parent {
                        Some(p) => {
                            m.insert(&mut txn, "parent", any_string(p));
                        }
                        None => {
                            m.remove(&mut txn, "parent");
                        }
                    }
                }
            }
            self.outline.remove(&mut txn, id);
        }
        self.save()
    }

    /// Sorts every level of the outline by page order, then by `y`.
    pub fn sort_outline_by_page(&self) -> Result<()> {
        let pages: Vec<String> = self
            .all_pages()
            .into_iter()
            .map(|p| p.id.to_string())
            .collect();
        let pos = |id: &str| pages.iter().position(|p| p == id).unwrap_or(usize::MAX);
        let mut items = self.outline();
        items.sort_by(|a, b| {
            pos(&a.page_id)
                .cmp(&pos(&b.page_id))
                .then(a.y.total_cmp(&b.y))
                .then(a.id.cmp(&b.id))
        });
        let mut txn = self
            .state
            .doc
            .transact_mut_with(crate::crdt::origin::LOCAL_UI);
        let mut key: Option<String> = None;
        for item in items {
            let next = crate::order::key_after(key.as_deref())
                .map_err(|e| Error::InvalidArgument(e.to_string()))?;
            if let Some(Out::YMap(m)) = self.outline.get(&txn, &item.id)
                && item.order != next
            {
                m.insert(&mut txn, "order", any_string(&next));
            }
            key = Some(next);
        }
        drop(txn);
        self.save()
    }
}

#[cfg(test)]
mod tests {
    use crate::Library;

    #[test]
    fn outline_round_trips_through_book_json() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Biology").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let p1 = book.pages()[0].id.clone();
        let p2 = book.insert_page(1, "lined").unwrap().id;
        let cells = book.add_outline("Cells", &p2, 120.0, None).unwrap();
        let mitosis = book
            .add_outline("Mitosis", &p2, 300.0, Some(&cells.id))
            .unwrap();
        let intro = book.add_outline("Intro", &p1, 0.0, None).unwrap();
        assert!(book.add_outline("x", &p1, 0.0, Some("u-missing")).is_err());
        book.sort_outline_by_page().unwrap();
        let ids: Vec<String> = book.outline().into_iter().map(|i| i.id).collect();
        assert_eq!(
            ids,
            vec![intro.id.clone(), cells.id.clone(), mitosis.id.clone()]
        );
        let json = std::fs::read_to_string(book.dir().join("book.json")).unwrap();
        assert!(json.contains("\"outline\": ["));
        assert!(json.contains("\"title\": \"Mitosis\""));
        let mut renamed = mitosis.clone();
        renamed.title = "Mitose".into();
        book.update_outline(&renamed).unwrap();
        let mut cycle = cells.clone();
        cycle.parent = Some(mitosis.id.clone());
        assert!(book.update_outline(&cycle).is_err());
        book.delete_page(&p2).unwrap();
        assert!(book.outline().iter().any(|i| i.page_deleted));
        book.delete_outline(&cells.id).unwrap();
        let left = book.outline();
        assert_eq!(left.len(), 2);
        assert_eq!(
            left.iter().find(|i| i.id == mitosis.id).unwrap().parent,
            None
        );
    }
}
