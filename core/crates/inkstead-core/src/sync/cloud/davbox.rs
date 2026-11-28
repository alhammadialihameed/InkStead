// SPDX-License-Identifier: GPL-3.0-or-later

//! A WebDAV server or Nextcloud as the mailbox (SYN-19 folder sync): the
//! same files as in a cloud provider's app folder, in the folder
//! `Inkstead Sync` of the person's files. Each device writes only its own
//! log folder, so two devices never write the same file and the CRDT
//! merges what they wrote, as with every other way to sync.
//!
//! Changes are found with `PROPFIND` (depth 1) per folder. On Nextcloud a
//! folder's ETag changes whenever anything below it changes, so a folder
//! whose ETag is the one seen last time is not listed again: a quiet
//! library costs one request per check. Other servers don't promise that,
//! so there every folder is listed each time. A file is known by its ETag,
//! or by its size and time when the server sends none.

use std::collections::{HashMap, HashSet};
use std::sync::Mutex;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

use super::Fail;
use crate::backup::webdav::{Dav, DavEntry};
use crate::error::Error;

type R<T> = std::result::Result<T, Fail>;

/// The folder in the person's files that holds the mailbox.
pub(crate) const SYNC_FOLDER: &str = "Inkstead Sync";

static POLL_FOR_TEST: AtomicU64 = AtomicU64::new(0);

/// Test hook: look for changes on WebDAV every `ms` milliseconds; 0
/// restores the usual pace.
#[doc(hidden)]
pub fn set_webdav_poll_for_test(ms: u64) {
    POLL_FOR_TEST.store(ms, Ordering::SeqCst);
}

#[derive(Clone, Default)]
struct Seen {
    /// The folder's own ETag, from its parent's listing.
    etag: String,
    /// Files in it: name and fingerprint.
    files: Vec<(String, String)>,
    /// Folders in it, by name.
    folders: Vec<String>,
}

pub(crate) struct DavBox {
    dav: Dav,
    /// Folder (below [`SYNC_FOLDER`], "" for itself) to what it held.
    tree: Mutex<HashMap<String, Seen>>,
    /// File path to fingerprint at the last listing.
    seen: Mutex<HashMap<String, String>>,
    /// Folders known to be there, so a `PUT` needs no `MKCOL` first.
    made: Mutex<HashSet<String>>,
}

fn join(dir: &str, name: &str) -> String {
    if dir.is_empty() {
        name.to_owned()
    } else {
        format!("{dir}/{name}")
    }
}

fn fingerprint(e: &DavEntry) -> String {
    if e.etag.is_empty() {
        format!("{}:{}", e.size, e.modified)
    } else {
        e.etag.clone()
    }
}

/// The mailbox's kind of failure for a WebDAV error.
fn fail(e: Error) -> Fail {
    match e {
        Error::Sync(m) => {
            if m.contains("refused the user name") {
                Fail::Auth(m)
            } else if m.contains("could not be reached") {
                Fail::Net(m)
            } else if m.contains("is full") {
                Fail::Full
            } else if m.contains("answered 5") || m.contains("answered 429") {
                Fail::Busy(m)
            } else {
                Fail::Other(m)
            }
        }
        Error::InsecureTransport => Fail::Insecure,
        other => Fail::Other(other.to_string()),
    }
}

impl DavBox {
    pub(crate) fn new(dav: Dav) -> Self {
        DavBox {
            dav,
            tree: Mutex::new(HashMap::new()),
            seen: Mutex::new(HashMap::new()),
            made: Mutex::new(HashSet::new()),
        }
    }

    /// How often to look for changes while nothing else wakes the link:
    /// cheap on Nextcloud, a full walk elsewhere.
    pub(crate) fn poll(&self) -> Duration {
        let test = POLL_FOR_TEST.load(Ordering::SeqCst);
        if test > 0 {
            Duration::from_millis(test)
        } else if self.dav.is_nextcloud() {
            Duration::from_secs(15)
        } else {
            Duration::from_secs(60)
        }
    }

    fn remote(path: &str) -> String {
        join(SYNC_FOLDER, path)
    }

    /// Every file below the sync folder with its fingerprint.
    async fn walk(&self) -> R<HashMap<String, String>> {
        let old = self.tree.lock().unwrap_or_else(|e| e.into_inner()).clone();
        let trust = self.dav.is_nextcloud();
        let mut tree: HashMap<String, Seen> = HashMap::new();
        let mut out = HashMap::new();
        // Folders to list, with their own ETag.
        let mut todo: Vec<(String, String)> = vec![(String::new(), String::new())];
        while let Some((dir, etag)) = todo.pop() {
            let Some(entries) = self.dav.list(&Self::remote(&dir)).await.map_err(fail)? else {
                if dir.is_empty() {
                    // Nothing synced through this server yet.
                    self.dav.mkcol(SYNC_FOLDER).await.map_err(fail)?;
                    self.made
                        .lock()
                        .unwrap_or_else(|e| e.into_inner())
                        .insert(String::new());
                }
                continue;
            };
            let mut seen = Seen {
                etag,
                ..Default::default()
            };
            for e in entries {
                if e.name.starts_with('.') {
                    continue;
                }
                let path = join(&dir, &e.name);
                if e.is_folder {
                    seen.folders.push(e.name.clone());
                    let same = trust
                        && !e.etag.is_empty()
                        && old.get(&path).is_some_and(|s| s.etag == e.etag);
                    if same {
                        reuse(&old, &path, &mut tree, &mut out);
                    } else {
                        todo.push((path, e.etag.clone()));
                    }
                } else {
                    let fp = fingerprint(&e);
                    seen.files.push((e.name.clone(), fp.clone()));
                    out.insert(path, fp);
                }
            }
            tree.insert(dir, seen);
        }
        {
            let mut made = self.made.lock().unwrap_or_else(|e| e.into_inner());
            made.extend(tree.keys().cloned());
        }
        *self.tree.lock().unwrap_or_else(|e| e.into_inner()) = tree;
        Ok(out)
    }

    pub(crate) async fn list_all(&self) -> R<Vec<String>> {
        let files = self.walk().await?;
        let paths = files.keys().cloned().collect();
        *self.seen.lock().unwrap_or_else(|e| e.into_inner()) = files;
        Ok(paths)
    }

    pub(crate) async fn changes(&self) -> R<Vec<String>> {
        let files = self.walk().await?;
        let mut seen = self.seen.lock().unwrap_or_else(|e| e.into_inner());
        let changed = files
            .iter()
            .filter(|(p, fp)| seen.get(*p) != Some(*fp))
            .map(|(p, _)| p.clone())
            .collect();
        *seen = files;
        Ok(changed)
    }

    pub(crate) async fn get(&self, path: &str) -> R<Option<Vec<u8>>> {
        check(path)?;
        self.dav.get(&Self::remote(path)).await.map_err(fail)
    }

    /// Makes the folders above `path` that aren't known to be there.
    async fn make_parents(&self, path: &str) -> R<()> {
        let mut dir = String::new();
        let parts: Vec<&str> = path.split('/').collect();
        for (i, part) in std::iter::once("")
            .chain(parts[..parts.len() - 1].iter().copied())
            .enumerate()
        {
            if i > 0 {
                dir = join(&dir, part);
            }
            let known = self
                .made
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .contains(&dir);
            if !known {
                self.dav.mkcol(&Self::remote(&dir)).await.map_err(fail)?;
                self.made
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .insert(dir.clone());
            }
        }
        Ok(())
    }

    pub(crate) async fn put(&self, path: &str, bytes: Vec<u8>) -> R<()> {
        check(path)?;
        self.make_parents(path).await?;
        match self.dav.put(&Self::remote(path), bytes.clone()).await {
            Ok(()) => Ok(()),
            // A folder went away (deleted on the server): make it again.
            Err(Error::Sync(m)) if m.contains("409") || m.contains("no such folder") => {
                self.made.lock().unwrap_or_else(|e| e.into_inner()).clear();
                self.make_parents(path).await?;
                self.dav.put(&Self::remote(path), bytes).await.map_err(fail)
            }
            Err(e) => Err(fail(e)),
        }
    }

    pub(crate) async fn delete(&self, path: &str) -> R<()> {
        check(path)?;
        self.dav.delete(&Self::remote(path)).await.map_err(fail)
    }
}

/// Paths come from the core; one that would leave the folder is refused.
fn check(path: &str) -> R<()> {
    if path.is_empty()
        || path
            .split('/')
            .any(|s| s.is_empty() || s == "." || s == "..")
    {
        return Err(Fail::Other(format!("bad path {path}")));
    }
    Ok(())
}

/// Copies an unchanged folder and everything below it from the last walk.
fn reuse(
    old: &HashMap<String, Seen>,
    dir: &str,
    tree: &mut HashMap<String, Seen>,
    out: &mut HashMap<String, String>,
) {
    let Some(seen) = old.get(dir) else { return };
    for (name, fp) in &seen.files {
        out.insert(join(dir, name), fp.clone());
    }
    for sub in &seen.folders {
        reuse(old, &join(dir, sub), tree, out);
    }
    tree.insert(dir.to_owned(), seen.clone());
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn paths_and_failures() {
        assert!(check("ab/log/cd/1.bin").is_ok());
        assert!(check("../x").is_err());
        assert!(check("a//b").is_err());
        assert!(check("").is_err());
        assert!(matches!(
            fail(Error::Sync(
                "The server refused the user name or app password.".into()
            )),
            Fail::Auth(_)
        ));
        assert!(matches!(
            fail(Error::Sync("The server could not be reached (x).".into())),
            Fail::Net(_)
        ));
        assert!(matches!(
            fail(Error::Sync(
                "The server answered 503 Service Unavailable to a listing.".into()
            )),
            Fail::Busy(_)
        ));
        assert!(matches!(
            fail(Error::Sync("The server is full.".into())),
            Fail::Full
        ));
        // #877: the structured signal survives, so the apps can offer "Edit address".
        assert!(matches!(fail(Error::InsecureTransport), Fail::Insecure));
        assert!(matches!(
            Fail::Insecure.into_error(super::super::CloudProvider::WebDav),
            Error::InsecureTransport
        ));
        let e = DavEntry {
            name: "a".into(),
            is_folder: false,
            size: 3,
            etag: String::new(),
            modified: "Sun".into(),
        };
        assert_eq!(fingerprint(&e), "3:Sun");
    }
}
