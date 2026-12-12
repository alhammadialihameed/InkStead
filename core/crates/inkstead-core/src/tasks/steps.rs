// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use std::ops::Range;

#[derive(Clone, Copy)]
pub(super) struct Indent {
    quotes: usize,
    column: usize,
}

impl Indent {
    pub(super) fn contains(self, other: Self) -> bool {
        self.quotes == other.quotes && self.column < other.column
    }
}

pub(super) fn indent(line: &str) -> Indent {
    let mut level = Indent {
        quotes: 0,
        column: 0,
    };
    for byte in line.bytes() {
        match byte {
            b' ' => level.column += 1,
            b'\t' => level.column += 4 - level.column % 4,
            b'>' => {
                level.quotes += 1;
                level.column = 0;
            }
            _ => break,
        }
    }
    level
}

#[derive(Clone, Debug)]
pub struct TaskStep {
    /// The nested task's normal id, stable across status changes.
    pub id: String,
    pub text: String,
    pub done: bool,
}

#[derive(Clone, Debug)]
pub struct TaskSteps {
    pub revision: String,
    pub steps: Vec<TaskStep>,
}

pub enum StepEdit {
    Add { text: String },
    Rename { id: String, text: String },
    SetDone { id: String, done: bool },
    Remove { id: String },
}

fn changed() -> Error {
    Error::InvalidArgument("note changed, reload task steps".into())
}

impl Library {
    // Called with the tree locked. A stale plain path can now have a sealed sibling.
    fn step_source(&self, path: &str) -> Result<String> {
        if crate::vault::is_encrypted_path(path) || self.in_encrypted_folder(path) {
            return Err(Error::Locked);
        }
        let folder = self.template_settings().folder;
        if !path.ends_with(".md") || (!folder.is_empty() && paths::is_within(path, &folder)) {
            return Err(Error::InvalidArgument("expected a Markdown task".into()));
        }
        let abs = paths::fs_path(self.root(), path);
        for parent in abs.ancestors().skip(1).take_while(|p| *p != self.root()) {
            if !std::fs::symlink_metadata(parent).at(parent)?.is_dir() {
                return Err(Error::NotFound("task folder".into()));
            }
        }
        let bytes = read_task_source(
            &abs,
            self.is_cloud_folder(),
            UnreadReason::Unreadable,
            || {
                if !std::fs::symlink_metadata(&abs)?.is_file() {
                    return Err(io::ErrorKind::InvalidInput.into());
                }
                std::fs::read(&abs)
            },
        )
        .map_err(|why| match why {
            UnreadReason::Protected => Error::Locked,
            _ => Error::NotFound("task note".into()),
        })?;
        let id = self.id_locked(path).ok_or_else(changed)?;
        if !self
            .tree()
            .entry(&id)
            .is_some_and(|entry| entry.kind == ItemKind::Note)
        {
            return Err(changed());
        }
        if self.log().protection(&note_doc_id(&id), true)? != crate::crdt::log::Protection::Plain {
            return Err(Error::Locked);
        }
        String::from_utf8(bytes).map_err(|_| changed())
    }

    pub fn task_steps(&self, path: &str, task_id: &str) -> Result<TaskSteps> {
        let path = paths::normalize(path)?;
        let _guard = self.lock_tree();
        let disk = self.step_source(&path)?;
        let live = self.open_note_if_live(&path).map(|note| note.text());
        let text = live.as_deref().unwrap_or(&disk);
        let group = Group::read(&path, task_id, text)?;
        let steps = group
            .children
            .iter()
            .map(|task| {
                let line = group.line(task);
                Ok(TaskStep {
                    id: task.id.clone(),
                    text: line[label(line)?].to_owned(),
                    done: task.done,
                })
            })
            .collect::<Result<_>>()?;
        Ok(TaskSteps {
            revision: revision(&disk, text),
            steps,
        })
    }

    /// Refresh the inspector after each edit. A revision covers the entire note,
    /// including unsaved typing, so duplicate labels cannot redirect an edit.
    pub fn edit_task_step(
        &self,
        path: &str,
        task_id: &str,
        expected: &str,
        edit: StepEdit,
    ) -> Result<()> {
        let path = paths::normalize(path)?;
        let _guard = self.lock_tree();
        let disk = self.step_source(&path)?;
        let note = self.open_note(&path)?;
        if note.edit_text(|text| {
            if revision(&disk, text) != expected {
                return Err(changed());
            }
            let group = Group::read(&path, task_id, text)?;
            group.edit(text, edit)
        })? {
            note.save()?;
            cache()
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .remove(&(self.id().to_owned(), path.clone()));
            drop(_guard);
            self.notify(ChangeKind::Document, Some(path));
        }
        Ok(())
    }
}

fn revision(disk: &str, text: &str) -> String {
    let mut hash = blake3::Hasher::new();
    hash.update(blake3::hash(disk.as_bytes()).as_bytes());
    hash.update(text.as_bytes());
    hash.finalize().to_hex().to_string()
}

// Keep fields, block anchors, comments and unrecognized Dataview suffixes verbatim.
fn label(line: &str) -> Result<Range<usize>> {
    let task = fields::parse_line(line).ok_or_else(changed)?;
    let end = task.fields.first().map_or(line.len(), |f| f.range.start);
    let body = &line[task.body_start..end];
    let end = body
        .match_indices(['[', '(', '<', '^'])
        .find(|(i, c)| {
            let tail = &body[*i..];
            tail.starts_with("<!--")
                || (*c == "^" && body[..*i].ends_with(char::is_whitespace))
                || (matches!(*c, "[" | "(")
                    && tail
                        .split_once(if *c == "[" { ']' } else { ')' })
                        .is_some_and(|(key, _)| key.contains("::")))
        })
        .map_or(body.len(), |(i, _)| i);
    let label = &body[..end];
    let start = task.body_start + label.len() - label.trim_start().len();
    Ok(start..start + label.trim().len())
}

struct Group<'a> {
    lines: Vec<&'a str>,
    parent: TaskItem,
    children: Vec<TaskItem>,
}

impl<'a> Group<'a> {
    fn read(path: &str, id: &str, text: &'a str) -> Result<Self> {
        let mut children = Vec::new();
        let tasks = parse_markdown_tasks(path, text, |parent, child| {
            if parent.id == id {
                children.push(child.clone());
            }
        });
        let parent = tasks.into_iter().find(|t| t.id == id).ok_or_else(changed)?;
        Ok(Self {
            lines: text.split_inclusive('\n').collect(),
            parent,
            children,
        })
    }

    fn line(&self, task: &TaskItem) -> &str {
        fields::split_eol(self.lines[task.line as usize]).0
    }

    fn edit(&self, text: &str, edit: StepEdit) -> Result<Vec<crate::merge::Edit>> {
        let find = |id: &str| {
            self.children
                .iter()
                .find(|t| t.id == id)
                .ok_or_else(changed)
        };
        let offset = |index: usize| self.lines[..index].iter().map(|l| l.len()).sum::<usize>();
        let (range, replacement) = match edit {
            StepEdit::Add { text: name } => {
                let start = self.parent.line as usize;
                let (parent, ending) = fields::split_eol(self.lines[start]);
                let level = indent(parent);
                let mut end = start + 1;
                while end < self.lines.len() && level.contains(indent(self.lines[end])) {
                    end += 1;
                }
                let prefix = if let Some(last) = self.children.last() {
                    let line = self.line(last);
                    let (at, _) = fields::checkbox(line).ok_or_else(changed)?;
                    line[..at - 1].to_owned()
                } else {
                    let prefix = parent.len() - parent.trim_start_matches([' ', '\t', '>']).len();
                    format!("{}  - ", &parent[..prefix])
                };
                let eol = if !ending.is_empty() {
                    ending
                } else if text.contains("\r\n") {
                    "\r\n"
                } else {
                    "\n"
                };
                let line = format!("{prefix}[ ] {}", checked_label(&name)?);
                let insert = if self.lines[end - 1].ends_with('\n') {
                    format!("{line}{eol}")
                } else {
                    format!("{eol}{line}")
                };
                let at = offset(end);
                // A fence or quiz can consume a newly appended checkbox.
                let mut candidate = text.to_owned();
                candidate.insert_str(at, &insert);
                let updated = markdown_tasks(&self.parent.path, &candidate)
                    .into_iter()
                    .find(|t| t.id == self.parent.id)
                    .ok_or_else(changed)?
                    .steps_total;
                if updated != self.parent.steps_total + 1 {
                    return Err(Error::InvalidArgument(
                        "cannot append a visible step here".into(),
                    ));
                }
                (at..at, insert)
            }
            StepEdit::Remove { id } => {
                let index = find(&id)?.line as usize;
                let at = offset(index);
                (at..at + self.lines[index].len(), String::new())
            }
            StepEdit::Rename { id, text } => {
                let task = find(&id)?;
                let span = label(self.line(task))?;
                let at = offset(task.line as usize);
                (
                    at + span.start..at + span.end,
                    checked_label(&text)?.to_owned(),
                )
            }
            StepEdit::SetDone { id, done } => {
                let task = find(&id)?;
                if task.done == done {
                    return Ok(Vec::new());
                }
                let parsed = fields::parse_line(self.line(task)).ok_or_else(changed)?;
                let at = offset(task.line as usize) + parsed.status_at;
                (
                    at..at + parsed.status.len_utf8(),
                    if done { "x" } else { " " }.into(),
                )
            }
        };
        Ok(vec![(
            text[..range.start].encode_utf16().count() as u32,
            text[range].encode_utf16().count() as u32,
            replacement,
        )])
    }
}

fn checked_label(name: &str) -> Result<&str> {
    if name.trim().is_empty() || name.contains(['\n', '\r', '\0']) {
        return Err(Error::InvalidArgument(
            "expected a single line of step text".into(),
        ));
    }
    let name = name.trim();
    let line = format!("- [ ] {name}");
    if &line[label(&line)?] != name {
        return Err(Error::InvalidArgument(
            "step text cannot include task fields".into(),
        ));
    }
    Ok(name)
}
