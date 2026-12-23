// SPDX-License-Identifier: GPL-3.0-or-later

//! Note files of another app in a folder on a WebDAV server, such as an automatic backup of Goodnotes: browse to
//! the folder, find the files below it and bring them to the device, where the import reads them like a folder the
//! person picked. Only reads; the server keeps everything as it is.

use std::path::Path;

use crate::backup::webdav::Dav;
use crate::error::{Error, IoContext, Result};
use crate::sync::runtime;

/// How many folders one search reads, so a very large server, or one whose folders never end, gives an answer.
const MAX_FOLDERS: usize = 2_000;

/// A folder or file on the server.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WebDavItem {
    pub name: String,
    pub is_folder: bool,
    /// In bytes; 0 for a folder.
    pub size: u64,
}

/// A note file below the chosen folder.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WebDavFile {
    /// From the chosen folder, with `/` between the folders.
    pub path: String,
    pub size: u64,
}

/// What is in the folder `path` of the server (empty for the top): folders first, each by name. `url` is the
/// address [`crate::webdav_check`] returned.
pub fn webdav_folder(url: &str, user: &str, password: &str, path: &str) -> Result<Vec<WebDavItem>> {
    let dav = Dav::new(url, user, password)?;
    runtime().block_on(list(&dav, path))
}

/// Every file below the folder `path` whose name ends in one of `extensions` (without the dot, any case), by path.
pub fn find_webdav_files(
    url: &str,
    user: &str,
    password: &str,
    path: &str,
    extensions: &[String],
) -> Result<Vec<WebDavFile>> {
    let dav = Dav::new(url, user, password)?;
    let wanted = |name: &str| {
        Path::new(name)
            .extension()
            .and_then(|e| e.to_str())
            .is_some_and(|e| extensions.iter().any(|x| x.eq_ignore_ascii_case(e)))
    };
    runtime().block_on(async {
        let mut out = Vec::new();
        let mut folders = vec![String::new()];
        let mut read = 0;
        while let Some(folder) = folders.pop() {
            read += 1;
            if read > MAX_FOLDERS {
                return Err(Error::Sync(
                    "This folder holds too many folders. Choose one inside it.".into(),
                ));
            }
            let items = list(&dav, &join(path, &folder))
                .await
                .map_err(|e| match e {
                    // Which folder it was, so the person can choose one without it.
                    Error::Sync(why) if !folder.is_empty() => {
                        Error::Sync(format!("{folder}: {why}"))
                    }
                    e => e,
                })?;
            for item in items {
                let below = join(&folder, &item.name);
                if item.is_folder {
                    folders.push(below);
                } else if wanted(&item.name) {
                    out.push(WebDavFile {
                        path: below,
                        size: item.size,
                    });
                }
            }
        }
        out.sort_by(|a, b| a.path.cmp(&b.path));
        Ok(out)
    })
}

/// Copies the file `path` of [`find_webdav_files`] into the folder `target_dir` on the device, in the same folders
/// below it. The file gets its name when all of it is there.
pub fn download_webdav_file(
    url: &str,
    user: &str,
    password: &str,
    folder: &str,
    path: &str,
    target_dir: &str,
) -> Result<()> {
    if !path.split('/').all(is_plain_name) {
        return Err(Error::InvalidArgument(format!("not a file: {path}")));
    }
    let dav = Dav::new(url, user, password)?;
    let target = Path::new(target_dir);
    let part = target.join(format!(
        ".{}.part",
        crate::util::hex(&crate::sync::crypto::random::<8>())
    ));
    let result = runtime()
        .block_on(dav.get_to_file(&join(folder, path), &part))
        .map_err(no_access)
        .and_then(|found| {
            if !found {
                return Err(Error::Sync("The file is no longer on the server.".into()));
            }
            let dest = target.join(path);
            if let Some(dir) = dest.parent() {
                std::fs::create_dir_all(dir).at(dir)?;
            }
            std::fs::rename(&part, &dest).at(&dest)
        });
    if result.is_err() {
        // Only this run's own part file.
        let _ = std::fs::remove_file(&part);
    }
    result
}

async fn list(dav: &Dav, path: &str) -> Result<Vec<WebDavItem>> {
    let listed = dav.list(path).await;
    let listed = if path.is_empty() {
        listed
    } else {
        listed.map_err(no_access)
    };
    let entries = listed?.ok_or_else(|| {
        Error::Sync("The server has no such folder. Check the address.".to_owned())
    })?;
    let mut items: Vec<_> = entries
        .into_iter()
        .filter(|e| is_plain_name(&e.name) && !e.name.starts_with('.'))
        .map(|e| WebDavItem {
            name: e.name,
            is_folder: e.is_folder,
            size: e.size,
        })
        .collect();
    items.sort_by_cached_key(|i| (!i.is_folder, i.name.to_lowercase()));
    Ok(items)
}

/// Below the top the sign-in was good: a refusal is about this folder or file, not about the password.
fn no_access(e: Error) -> Error {
    match e {
        Error::Sync(why) if why.contains("refused the user name") => {
            Error::Sync("The server does not let this account read a file or folder.".into())
        }
        e => e,
    }
}

fn join(folder: &str, name: &str) -> String {
    match (folder, name) {
        ("", _) => name.to_owned(),
        (_, "") => folder.to_owned(),
        _ => format!("{folder}/{name}"),
    }
}

/// The server chooses the names: one that would leave the folder it is saved in is not a name.
fn is_plain_name(name: &str) -> bool {
    !name.is_empty() && name != "." && name != ".." && !name.contains(['/', '\\', '\0'])
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_that_leave_the_folder_are_refused() {
        for bad in ["", ".", "..", "a/b", "../x", "..\\x", "a\0b"] {
            assert!(!is_plain_name(bad), "{bad:?}");
        }
        for good in ["Cells.goodnotes", "Year 2", "..notes", "Zoölogie", "ملاحظات"] {
            assert!(is_plain_name(good), "{good:?}");
        }
    }
}
