// SPDX-License-Identifier: GPL-3.0-or-later

//! OneNote through a Microsoft account (ORG-19 step 3), with Microsoft
//! Graph's OneNote API.
//!
//! 1. [`onenote_sign_in_start`] gives the sign-in page to open in the
//!    platform's browser session: OAuth 2 with PKCE as a public client,
//!    read-only (`Notes.Read`). [`onenote_sign_in_finish`] takes the
//!    redirect back and exchanges the code for tokens.
//! 2. [`OneNoteAccount::notebooks`] lists the notebooks with their sections
//!    and section groups.
//! 3. [`OneNoteAccount::import`] brings the chosen notebooks or sections in
//!    as one new folder, like a `.onepkg`: a folder per section (inside a
//!    folder per section group), a Markdown note per page from the page's
//!    HTML, its pictures and files as attachments, and its handwriting
//!    (InkML) as a notebook next to the note.
//!
//! Lists are read 100 at a time through `@odata.nextLink`; a throttled
//! request (HTTP 429, or 503 and 504) is tried again after `Retry-After`.
//! The tokens live only in this object, never on disk, and are dropped by
//! [`OneNoteAccount::sign_out`] or when the object goes away. The access
//! token is only ever sent to the Graph address itself, never to a link
//! found in a page.

use std::collections::{HashMap, HashSet};
use std::fs;
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, OnceLock};
use std::time::Duration;

use serde_json::Value;

use super::apps::{
    FrontValue, embed, extension_for, front_matter, is_image_name, report_skipped, reserve_note,
    save_attachment, write_note,
};
use super::html::{self, Resolve, Tag};
use super::import::{ImportIssueKind, ImportReport, ImportSource};
use super::onenote::{InkPage, ink_sheet, short};
use crate::error::{Error, IoContext, Result};
use crate::import::ImportOptions;
use crate::import::model::{Dot, Line, Sheet};
use crate::ink::Tool;
use crate::library::Library;
use crate::sync::cloud::oauth::{Endpoints, Tokens, http, query_encode, token_request};
use crate::sync::crypto::random;
use crate::sync::transport::CloudAuthRequest;
use crate::util::{b64_encode, now_ms};

/// Read-only access to the person's notebooks; `offline_access` gives a
/// refresh token, so a long import outlives the first access token.
pub const ONENOTE_SCOPE: &str = "Notes.Read offline_access";

/// pt per InkML unit (HIMETRIC, 0.01 mm).
const HIMETRIC: f64 = 72.0 / 2540.0;
/// Tries per request when throttled or offline for a moment.
const TRIES: u32 = 6;
/// The longest wait for `Retry-After`.
const MAX_WAIT: Duration = Duration::from_secs(60);
/// Pages per import at most.
const MAX_PAGES: usize = 20_000;
/// A picture or file larger than this is left out.
const MAX_RESOURCE: usize = 256 * 1024 * 1024;

fn defaults() -> Endpoints {
    Endpoints {
        auth: "https://login.microsoftonline.com/common/oauth2/v2.0/authorize".into(),
        token: "https://login.microsoftonline.com/common/oauth2/v2.0/token".into(),
        api: "https://graph.microsoft.com/v1.0".into(),
        content: String::new(),
        notify: String::new(),
    }
}

fn overrides() -> &'static Mutex<Option<Endpoints>> {
    static O: OnceLock<Mutex<Option<Endpoints>>> = OnceLock::new();
    O.get_or_init(Default::default)
}

/// Test hook: sends sign-in and Graph requests to `base` (a fake).
#[doc(hidden)]
pub fn set_onenote_endpoints_for_test(base: &str) {
    let base = base.trim_end_matches('/').to_owned();
    *overrides().lock().unwrap_or_else(|e| e.into_inner()) = Some(Endpoints {
        auth: format!("{base}/oauth2/authorize"),
        token: format!("{base}/oauth2/token"),
        api: format!("{base}/v1.0"),
        content: String::new(),
        notify: String::new(),
    });
}

fn endpoints() -> Endpoints {
    overrides()
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .clone()
        .unwrap_or_else(defaults)
}

/// A sign-in that waits for its redirect.
struct Pending {
    client_id: String,
    redirect_uri: String,
    verifier: String,
    endpoints: Endpoints,
    created_ms: i64,
}

fn pending() -> &'static Mutex<HashMap<String, Pending>> {
    static P: OnceLock<Mutex<HashMap<String, Pending>>> = OnceLock::new();
    P.get_or_init(Default::default)
}

/// Starts signing in to a Microsoft account to import OneNote notebooks:
/// open the returned URL in the platform's browser session and pass the
/// redirect to [`onenote_sign_in_finish`]. `client_id` is the build's
/// Microsoft Entra application id; empty means this build has none.
pub fn onenote_sign_in_start(client_id: &str, redirect_uri: &str) -> Result<CloudAuthRequest> {
    let client_id = client_id.trim();
    if client_id.is_empty() {
        return Err(Error::InvalidArgument(
            "OneNote sign-in is not configured in this build".into(),
        ));
    }
    if reqwest::Url::parse(redirect_uri.trim()).is_err() {
        return Err(Error::InvalidArgument(
            "the redirect URI is not a URL".into(),
        ));
    }
    let verifier = b64_encode(&random::<32>());
    let mut digest = [0u8; 32];
    dryoc::classic::crypto_hash::crypto_hash_sha256(&mut digest, verifier.as_bytes());
    let challenge = b64_encode(&digest);
    let state = b64_encode(&random::<16>());
    let ep = endpoints();
    let params = [
        ("client_id", client_id),
        ("redirect_uri", redirect_uri.trim()),
        ("response_type", "code"),
        ("response_mode", "query"),
        ("scope", ONENOTE_SCOPE),
        ("code_challenge", challenge.as_str()),
        ("code_challenge_method", "S256"),
        ("state", state.as_str()),
        // Lets a person with several accounts pick the one with the
        // notebooks.
        ("prompt", "select_account"),
    ];
    let url = format!("{}?{}", ep.auth, query_encode(&params));
    let mut map = pending().lock().unwrap_or_else(|e| e.into_inner());
    map.retain(|_, p| now_ms() - p.created_ms < 30 * 60_000);
    map.insert(
        state.clone(),
        Pending {
            client_id: client_id.to_owned(),
            redirect_uri: redirect_uri.trim().to_owned(),
            verifier,
            endpoints: ep,
            created_ms: now_ms(),
        },
    );
    Ok(CloudAuthRequest { url, state })
}

/// True for the redirect of a OneNote sign-in this process started.
pub fn is_onenote_sign_in(redirect_url: &str) -> bool {
    let Ok(url) = reqwest::Url::parse(redirect_url.trim()) else {
        return false;
    };
    let state = url
        .query_pairs()
        .find(|(k, _)| k == "state")
        .map(|(_, v)| v.into_owned());
    state.is_some_and(|s| {
        pending()
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .contains_key(&s)
    })
}

/// Finishes the sign-in with the redirect URL: exchanges the code for
/// tokens. Waits for the network: call it off the main thread.
pub fn onenote_sign_in_finish(redirect_url: &str) -> Result<OneNoteAccount> {
    let url = reqwest::Url::parse(redirect_url.trim())
        .map_err(|_| Error::InvalidArgument("the sign-in answer is not a URL".into()))?;
    let mut code = None;
    let mut state = None;
    let mut error = None;
    let mut description = None;
    let fragment: Vec<(String, String)> = url
        .fragment()
        .and_then(|f| reqwest::Url::parse(&format!("x:/?{f}")).ok())
        .map(|u| {
            u.query_pairs()
                .map(|(k, v)| (k.into_owned(), v.into_owned()))
                .collect()
        })
        .unwrap_or_default();
    for (k, v) in url
        .query_pairs()
        .map(|(k, v)| (k.into_owned(), v.into_owned()))
        .chain(fragment)
    {
        match k.as_str() {
            "code" => code = Some(v),
            "state" => state = Some(v),
            "error" => error = Some(v),
            "error_description" => description = Some(v),
            _ => {}
        }
    }
    let state =
        state.ok_or_else(|| Error::InvalidArgument("the sign-in answer has no state".into()))?;
    let p = pending()
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .remove(&state)
        .ok_or_else(|| {
            Error::InvalidArgument("this sign-in is unknown or expired; start it again".into())
        })?;
    if let Some(e) = error {
        return Err(Error::Sync(if e == "access_denied" {
            "Signing in to Microsoft was cancelled.".into()
        } else {
            let why = description.unwrap_or(e);
            format!("Microsoft refused the sign-in ({why}).")
        }));
    }
    let code =
        code.ok_or_else(|| Error::InvalidArgument("the sign-in answer has no code".into()))?;
    let tokens = crate::sync::runtime()
        .block_on(token_request(
            &p.endpoints,
            &[
                ("grant_type", "authorization_code"),
                ("code", &code),
                ("client_id", &p.client_id),
                ("redirect_uri", &p.redirect_uri),
                ("code_verifier", &p.verifier),
                ("scope", ONENOTE_SCOPE),
            ],
            "",
        ))
        .map_err(|f| Error::Sync(format!("Signing in to Microsoft failed: {f:?}")))?;
    Ok(OneNoteAccount {
        client_id: p.client_id,
        endpoints: p.endpoints,
        tokens: Mutex::new(Some(tokens)),
        cancel: AtomicBool::new(false),
        progress: Mutex::new(OneNoteProgress::default()),
    })
}

/// A section of a notebook.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OneNoteSection {
    pub id: String,
    pub name: String,
    /// The section groups it is in, outermost first; empty when it is
    /// directly in the notebook.
    pub groups: Vec<String>,
}

/// A notebook and all its sections, also those in section groups.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OneNoteNotebook {
    pub id: String,
    pub name: String,
    pub sections: Vec<OneNoteSection>,
}

/// How far an import is. `pages` is known once the chosen sections are
/// listed.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct OneNoteProgress {
    pub sections_done: u32,
    pub sections: u32,
    pub pages_done: u32,
    pub pages: u32,
    /// The page being read.
    pub title: String,
}

/// A signed-in Microsoft account, for one import.
pub struct OneNoteAccount {
    client_id: String,
    endpoints: Endpoints,
    tokens: Mutex<Option<Tokens>>,
    cancel: AtomicBool,
    progress: Mutex<OneNoteProgress>,
}

impl std::fmt::Debug for OneNoteAccount {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("OneNoteAccount").finish_non_exhaustive()
    }
}

/// A page of a section, from the list.
#[derive(Clone, Debug)]
struct PageRef {
    id: String,
    title: String,
    created: Option<String>,
    updated: Option<String>,
}

/// What the import brings: one section and where it goes.
struct Chosen {
    section: OneNoteSection,
    notebook: String,
}

impl OneNoteAccount {
    /// Stops a running import after the page it is reading; nothing of it
    /// is kept.
    pub fn cancel(&self) {
        self.cancel.store(true, Ordering::SeqCst);
    }

    /// Forgets the tokens. The account cannot be used afterwards.
    pub fn sign_out(&self) {
        *self.tokens.lock().unwrap_or_else(|e| e.into_inner()) = None;
    }

    pub fn progress(&self) -> OneNoteProgress {
        self.progress
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    fn set_progress(&self, f: impl FnOnce(&mut OneNoteProgress)) {
        f(&mut self.progress.lock().unwrap_or_else(|e| e.into_inner()));
    }

    /// The notebooks of the account, with their sections. Waits for the
    /// network.
    pub fn notebooks(&self) -> Result<Vec<OneNoteNotebook>> {
        let api = &self.endpoints.api;
        let books = self.list(&format!(
            "{api}/me/onenote/notebooks?$select=id,displayName&$top=100"
        ))?;
        let groups = self.list(&format!(
            "{api}/me/onenote/sectionGroups?$select=id,displayName\
             &$expand=parentNotebook($select=id),parentSectionGroup($select=id)&$top=100"
        ))?;
        let sections = self.list(&format!(
            "{api}/me/onenote/sections?$select=id,displayName\
             &$expand=parentNotebook($select=id),parentSectionGroup($select=id)&$top=100"
        ))?;
        // Section group id → (name, parent group id).
        let group_of: HashMap<String, (String, Option<String>)> = groups
            .iter()
            .filter_map(|g| {
                Some((
                    g["id"].as_str()?.to_owned(),
                    (
                        g["displayName"].as_str().unwrap_or("").to_owned(),
                        g["parentSectionGroup"]["id"].as_str().map(str::to_owned),
                    ),
                ))
            })
            .collect();
        let mut out: Vec<OneNoteNotebook> = books
            .iter()
            .filter_map(|b| {
                Some(OneNoteNotebook {
                    id: b["id"].as_str()?.to_owned(),
                    name: b["displayName"].as_str().unwrap_or("").to_owned(),
                    sections: Vec::new(),
                })
            })
            .collect();
        for s in &sections {
            let Some(id) = s["id"].as_str() else { continue };
            let Some(book) = s["parentNotebook"]["id"].as_str() else {
                continue;
            };
            let mut path = Vec::new();
            let mut at = s["parentSectionGroup"]["id"].as_str().map(str::to_owned);
            let mut seen = HashSet::new();
            while let Some(g) = at.take() {
                if !seen.insert(g.clone()) {
                    break;
                }
                if let Some((name, parent)) = group_of.get(&g) {
                    path.push(name.clone());
                    at = parent.clone();
                }
            }
            path.reverse();
            if let Some(nb) = out.iter_mut().find(|n| n.id == book) {
                nb.sections.push(OneNoteSection {
                    id: id.to_owned(),
                    name: s["displayName"].as_str().unwrap_or("").to_owned(),
                    groups: path,
                });
            }
        }
        Ok(out)
    }

    /// Imports notebooks or sections (`ids` may name either) into a new
    /// folder in `parent`. Nothing is left behind when it fails or is
    /// cancelled. Waits for the network: call it off the main thread and
    /// read [`OneNoteAccount::progress`] meanwhile.
    pub fn import(
        &self,
        lib: &Library,
        ids: &[String],
        parent: &str,
        options: &ImportOptions,
    ) -> Result<ImportReport> {
        lib.track_import("onenote", || self.import_inner(lib, ids, parent, options))
    }

    fn import_inner(
        &self,
        lib: &Library,
        ids: &[String],
        parent: &str,
        options: &ImportOptions,
    ) -> Result<ImportReport> {
        self.cancel.store(false, Ordering::SeqCst);
        self.set_progress(|p| *p = OneNoteProgress::default());
        let notebooks = self.notebooks()?;
        let mut chosen: Vec<Chosen> = Vec::new();
        for nb in &notebooks {
            let whole = ids.contains(&nb.id);
            for s in &nb.sections {
                if whole || ids.contains(&s.id) {
                    chosen.push(Chosen {
                        section: s.clone(),
                        notebook: nb.name.clone(),
                    });
                }
            }
        }
        if chosen.is_empty() {
            return Err(Error::InvalidArgument(
                "no OneNote sections were chosen".into(),
            ));
        }
        let books: HashSet<&str> = chosen.iter().map(|c| c.notebook.as_str()).collect();
        let one_book = books.len() == 1;
        let stem = if one_book {
            short(&chosen[0].notebook)
        } else {
            "OneNote".to_owned()
        };
        let stem = if stem.trim().is_empty() {
            "OneNote".to_owned()
        } else {
            stem
        };

        let staging = lib.staging()?;
        let top = staging.0.join("in");
        fs::create_dir_all(&top).at(&top)?;
        let mut report = ImportReport::new(ImportSource::OneNote);
        let mut inks: Vec<InkPage> = Vec::new();

        // First the page lists, so the progress knows the total.
        let mut lists: Vec<(usize, Vec<PageRef>)> = Vec::new();
        self.set_progress(|p| p.sections = chosen.len() as u32);
        let mut total = 0usize;
        for (i, c) in chosen.iter().enumerate() {
            self.check_cancel()?;
            match self.pages(&c.section.id) {
                Ok(pages) => {
                    total += pages.len();
                    lists.push((i, pages));
                }
                Err(Error::Sync(why)) if why.contains("403") || why.contains("10013") => {
                    report.issue(
                        ImportIssueKind::Encrypted,
                        &section_label(c),
                        "unlock the section in OneNote and import it again",
                    );
                }
                Err(e) => return Err(e),
            }
            if total > MAX_PAGES {
                return Err(Error::InvalidArgument(format!(
                    "more than {MAX_PAGES} pages: import fewer notebooks at once"
                )));
            }
        }
        self.set_progress(|p| p.pages = total as u32);

        let mut made: HashMap<String, String> = HashMap::new();
        for (i, pages) in lists {
            let c = &chosen[i];
            let folder = if options.keep_folders {
                let mut parts: Vec<String> = Vec::new();
                if !one_book {
                    parts.push(c.notebook.clone());
                }
                parts.extend(c.section.groups.iter().cloned());
                parts.push(c.section.name.clone());
                self.folder_for(&top, &parts, &mut made)?
            } else {
                String::new()
            };
            let dir = top.join(&folder);
            for page in pages {
                self.check_cancel()?;
                self.set_progress(|p| p.title = page.title.clone());
                self.page(&page, &dir, &folder, options, &mut report, &mut inks)?;
                self.set_progress(|p| p.pages_done += 1);
            }
            self.set_progress(|p| p.sections_done += 1);
        }
        self.check_cancel()?;
        lib.finish_app_import(&top, &stem, parent, report, inks)
    }

    fn check_cancel(&self) -> Result<()> {
        if self.cancel.load(Ordering::SeqCst) {
            Err(Error::InvalidArgument("the import was stopped".into()))
        } else {
            Ok(())
        }
    }

    /// The folder for a section, made once: `parts` are the notebook, the
    /// section groups and the section.
    fn folder_for(
        &self,
        top: &Path,
        parts: &[String],
        made: &mut HashMap<String, String>,
    ) -> Result<String> {
        let mut rel = String::new();
        let mut key = String::new();
        for part in parts {
            key.push('/');
            key.push_str(part);
            if let Some(r) = made.get(&key) {
                rel = r.clone();
                continue;
            }
            let dir = top.join(&rel);
            let name = short(part);
            let stem = crate::util::safe_file_stem(if name.trim().is_empty() {
                "Section"
            } else {
                &name
            });
            let child = crate::util::unique_name(&dir, &stem, "")?;
            let path = dir.join(&child);
            fs::create_dir_all(&path).at(&path)?;
            rel = crate::paths::join(&rel, &child);
            made.insert(key.clone(), rel.clone());
        }
        Ok(rel)
    }

    /// The pages of a section, in OneNote's order.
    fn pages(&self, section: &str) -> Result<Vec<PageRef>> {
        let api = &self.endpoints.api;
        let items = self.list(&format!(
            "{api}/me/onenote/sections/{}/pages?$select=id,title,createdDateTime,\
             lastModifiedDateTime,order,level&pagelevel=true&$top=100",
            path_segment(section)
        ))?;
        let mut pages: Vec<(i64, usize, PageRef)> = items
            .iter()
            .enumerate()
            .filter_map(|(n, p)| {
                Some((
                    p["order"].as_i64().unwrap_or(n as i64),
                    n,
                    PageRef {
                        id: p["id"].as_str()?.to_owned(),
                        title: p["title"].as_str().unwrap_or("").to_owned(),
                        created: p["createdDateTime"].as_str().map(str::to_owned),
                        updated: p["lastModifiedDateTime"].as_str().map(str::to_owned),
                    },
                ))
            })
            .collect();
        pages.sort_by_key(|(order, n, _)| (*order, *n));
        Ok(pages.into_iter().map(|(_, _, p)| p).collect())
    }

    /// One page as a note in `dir` (`folder` relative to the top).
    fn page(
        &self,
        page: &PageRef,
        dir: &Path,
        folder: &str,
        options: &ImportOptions,
        report: &mut ImportReport,
        inks: &mut Vec<InkPage>,
    ) -> Result<()> {
        let api = &self.endpoints.api;
        let (content_type, body) = self.get(&format!(
            "{api}/me/onenote/pages/{}/content?includeInkML=true",
            path_segment(&page.id)
        ))?;
        let (page_html, inkml) = split_content(&content_type, &body);
        let title = short(&page.title);
        let stem = reserve_note(dir, &title)?;
        let rel = crate::paths::join(folder, &format!("{stem}.md"));
        let mut resolver = Resources {
            account: self,
            dir,
            stem: &stem,
            rel: &rel,
            options,
            report,
        };
        let converted = html::to_markdown(&page_html, &mut resolver);
        report_skipped(report, &rel, &converted.skipped);
        let strokes = inkml.as_deref().map(ink_lines).unwrap_or_default();
        let has_ink = !strokes.is_empty();
        let body = converted.markdown;
        let mut md = String::new();
        let mut fields = Vec::new();
        let created = page.created.as_deref().and_then(parse_time);
        let updated = page.updated.as_deref().and_then(parse_time);
        if let Some(ms) = created {
            fields.push(("created", FrontValue::Text(crate::util::rfc3339_utc(ms))));
        }
        if let Some(ms) = updated {
            fields.push(("updated", FrontValue::Text(crate::util::rfc3339_utc(ms))));
        }
        if !fields.is_empty() {
            md.push_str(&front_matter(&fields));
        }
        if has_ink {
            let sheet = ink_sheet(strokes);
            if options.keep_ink {
                if body.trim().is_empty() {
                    // Nothing but handwriting: only the notebook.
                    let path = dir.join(format!("{stem}.md"));
                    fs::remove_file(&path).at(&path)?;
                    inks.push(InkPage {
                        folder: folder.to_owned(),
                        stem,
                        sheet,
                    });
                    return Ok(());
                }
                md.push_str(&format!("[[{stem}.ink]]\n\n"));
                inks.push(InkPage {
                    folder: folder.to_owned(),
                    stem: stem.clone(),
                    sheet,
                });
            } else {
                let picture =
                    save_attachment(dir, &stem, "Handwriting.svg", sheet_svg(&sheet).as_bytes())?;
                md.push_str(&format!("{}\n\n", embed(&picture, true)));
            }
        }
        md.push_str(body.trim_start_matches('\n'));
        if !md.ends_with('\n') {
            md.push('\n');
        }
        write_note(dir, &stem, &md, updated.or(created))?;
        Ok(())
    }

    /// Every item of a list, following `@odata.nextLink`.
    fn list(&self, first: &str) -> Result<Vec<Value>> {
        let mut out = Vec::new();
        let mut next = Some(first.to_owned());
        let mut seen = HashSet::new();
        while let Some(url) = next.take() {
            self.check_cancel()?;
            if !seen.insert(url.clone()) || seen.len() > 10_000 {
                break;
            }
            let (_, body) = self.get(&url)?;
            let v: Value = serde_json::from_slice(&body).map_err(|e| {
                Error::Sync(format!(
                    "Microsoft Graph answered something unreadable: {e}"
                ))
            })?;
            if let Some(items) = v["value"].as_array() {
                out.extend(items.iter().cloned());
            }
            next = v["@odata.nextLink"].as_str().map(str::to_owned);
        }
        Ok(out)
    }

    /// A GET with the access token, tried again when throttled. Returns
    /// the content type and the body.
    fn get(&self, url: &str) -> Result<(String, Vec<u8>)> {
        if !self.is_graph(url) {
            return Err(Error::InvalidArgument(format!(
                "not a Microsoft Graph address: {url}"
            )));
        }
        let rt = crate::sync::runtime();
        let mut refreshed = false;
        let mut attempt = 0;
        loop {
            attempt += 1;
            let token = self.access_token()?;
            let sent = rt.block_on(async {
                let resp = http().get(url).bearer_auth(&token).send().await?;
                let status = resp.status();
                let retry = resp
                    .headers()
                    .get("retry-after")
                    .and_then(|v| v.to_str().ok())
                    .and_then(|v| v.trim().parse::<u64>().ok());
                let ctype = resp
                    .headers()
                    .get("content-type")
                    .and_then(|v| v.to_str().ok())
                    .unwrap_or("")
                    .to_owned();
                let bytes = resp.bytes().await?;
                Ok::<_, reqwest::Error>((status, retry, ctype, bytes))
            });
            let (status, retry, ctype, bytes) = match sent {
                Ok(r) => r,
                Err(e) if attempt < TRIES => {
                    let _ = e;
                    std::thread::sleep(backoff(attempt, None));
                    continue;
                }
                Err(e) => {
                    return Err(Error::Sync(format!(
                        "Microsoft Graph is not reachable: {e}"
                    )));
                }
            };
            if status.is_success() {
                if bytes.len() > MAX_RESOURCE {
                    return Err(Error::Sync("a OneNote resource is too large".into()));
                }
                return Ok((ctype, bytes.to_vec()));
            }
            let code = status.as_u16();
            if code == 401 && !refreshed {
                refreshed = true;
                self.refresh()?;
                continue;
            }
            if matches!(code, 429 | 502 | 503 | 504) && attempt < TRIES {
                self.check_cancel()?;
                std::thread::sleep(backoff(attempt, retry));
                continue;
            }
            let detail: Value = serde_json::from_slice(&bytes).unwrap_or(Value::Null);
            let inner = detail["error"]["code"].as_str().unwrap_or("").to_owned();
            return Err(Error::Sync(format!(
                "Microsoft Graph answered {code}{}",
                if inner.is_empty() {
                    String::new()
                } else {
                    format!(" ({inner})")
                }
            )));
        }
    }

    /// True for an address on the Graph host the account talks to.
    fn is_graph(&self, url: &str) -> bool {
        let (Ok(u), Ok(api)) = (
            reqwest::Url::parse(url),
            reqwest::Url::parse(&self.endpoints.api),
        ) else {
            return false;
        };
        u.scheme() == api.scheme()
            && u.host_str() == api.host_str()
            && u.port_or_known_default() == api.port_or_known_default()
    }

    fn access_token(&self) -> Result<String> {
        let expiring = {
            let t = self.tokens.lock().unwrap_or_else(|e| e.into_inner());
            match t.as_ref() {
                None => {
                    return Err(Error::InvalidArgument(
                        "signed out of Microsoft: sign in again".into(),
                    ));
                }
                Some(t) => t.expires_ms - now_ms() < 60_000 && !t.refresh_token.is_empty(),
            }
        };
        if expiring {
            self.refresh()?;
        }
        let t = self.tokens.lock().unwrap_or_else(|e| e.into_inner());
        t.as_ref()
            .map(|t| t.access_token.clone())
            .ok_or_else(|| Error::InvalidArgument("signed out of Microsoft: sign in again".into()))
    }

    fn refresh(&self) -> Result<()> {
        let old = self
            .tokens
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .as_ref()
            .map(|t| t.refresh_token.clone())
            .unwrap_or_default();
        if old.is_empty() {
            return Err(Error::Sync(
                "the Microsoft sign-in ran out: sign in again".into(),
            ));
        }
        let tokens = crate::sync::runtime()
            .block_on(token_request(
                &self.endpoints,
                &[
                    ("grant_type", "refresh_token"),
                    ("refresh_token", &old),
                    ("client_id", &self.client_id),
                    ("scope", ONENOTE_SCOPE),
                ],
                &old,
            ))
            .map_err(|_| Error::Sync("the Microsoft sign-in ran out: sign in again".into()))?;
        *self.tokens.lock().unwrap_or_else(|e| e.into_inner()) = Some(tokens);
        Ok(())
    }
}

impl Drop for OneNoteAccount {
    fn drop(&mut self) {
        self.sign_out();
    }
}

fn backoff(attempt: u32, retry_after: Option<u64>) -> Duration {
    match retry_after {
        Some(s) => Duration::from_secs(s).min(MAX_WAIT),
        None => Duration::from_millis(500 * 2u64.pow(attempt.min(6))).min(MAX_WAIT),
    }
}

fn section_label(c: &Chosen) -> String {
    let mut parts = vec![c.notebook.clone()];
    parts.extend(c.section.groups.iter().cloned());
    parts.push(c.section.name.clone());
    parts.join("/")
}

/// An id as one path segment (Graph ids hold `!` and `-`, nothing to
/// escape, but a page id from a server is not trusted).
fn path_segment(id: &str) -> String {
    id.bytes()
        .map(|b| {
            if b.is_ascii_alphanumeric() || b"-._~!$'()*+,;=@".contains(&b) {
                (b as char).to_string()
            } else {
                format!("%{b:02X}")
            }
        })
        .collect()
}

fn parse_time(text: &str) -> Option<i64> {
    chrono::DateTime::parse_from_rfc3339(text)
        .ok()
        .map(|t| t.timestamp_millis())
}

/// The page's HTML and InkML from a content answer: a `multipart/related`
/// message when the page has ink, plain HTML otherwise.
fn split_content(content_type: &str, body: &[u8]) -> (String, Option<String>) {
    if content_type.to_lowercase().starts_with("multipart/") {
        let mut message = format!("Content-Type: {content_type}\r\n\r\n").into_bytes();
        message.extend_from_slice(body);
        let mut html = String::new();
        let mut ink = None;
        for (mime, bytes) in super::mht::parts(&message) {
            let text = String::from_utf8_lossy(&bytes).into_owned();
            if mime.contains("inkml") {
                ink = Some(text);
            } else if mime.starts_with("text/html") && html.is_empty() {
                html = text;
            }
        }
        (html, ink)
    } else {
        (String::from_utf8_lossy(body).into_owned(), None)
    }
}

/// Fetches the pictures and files a page shows.
struct Resources<'a> {
    account: &'a OneNoteAccount,
    dir: &'a Path,
    stem: &'a str,
    rel: &'a str,
    options: &'a ImportOptions,
    report: &'a mut ImportReport,
}

impl Resolve for Resources<'_> {
    fn embed(&mut self, tag: &Tag) -> Option<String> {
        let (url, mime, name) = if tag.name == "object" {
            (
                tag.attr("data").or_else(|| tag.attr("src"))?.to_owned(),
                tag.attr("type").unwrap_or("").to_lowercase(),
                tag.attr("data-attachment").unwrap_or("").to_owned(),
            )
        } else {
            (
                tag.attr("data-fullres-src")
                    .or_else(|| tag.attr("src"))?
                    .to_owned(),
                tag.attr("data-fullres-src-type")
                    .or_else(|| tag.attr("data-src-type"))
                    .unwrap_or("")
                    .to_lowercase(),
                String::new(),
            )
        };
        let av = mime.starts_with("audio/") || mime.starts_with("video/");
        if av && !self.options.recordings {
            return Some(String::new());
        }
        if url.starts_with("data:") || !self.account.is_graph(&url) {
            // Only Graph's own resources are fetched (with the token).
            return None;
        }
        let (got_type, bytes) = match self.account.get(&url) {
            Ok(r) => r,
            Err(e) => {
                self.report
                    .issue(ImportIssueKind::MissingAttachment, self.rel, &e.to_string());
                return Some(String::new());
            }
        };
        let mime = if mime.is_empty() {
            got_type
                .split(';')
                .next()
                .unwrap_or("")
                .trim()
                .to_lowercase()
        } else {
            mime
        };
        let name = if name.trim().is_empty() {
            let base = if mime.starts_with("image/") {
                "image"
            } else {
                "file"
            };
            format!("{base}.{}", extension_for(&mime))
        } else {
            name
        };
        let rel = save_attachment(self.dir, self.stem, &name, &bytes).ok()?;
        Some(embed(
            &rel,
            mime.starts_with("image/") || is_image_name(&name),
        ))
    }

    fn link(&mut self, href: &str, _text: &str) -> Option<String> {
        if href.starts_with("onenote:") {
            self.report.issue(ImportIssueKind::AppLink, self.rel, href);
        }
        Some(href.to_owned())
    }
}

// ----------------------------------------------------------------- InkML

/// A brush of InkML.
#[derive(Clone)]
struct Brush {
    width: f64,
    rgba: [u8; 4],
    highlighter: bool,
}

impl Default for Brush {
    fn default() -> Self {
        Brush {
            width: 1.0,
            rgba: [0, 0, 0, 255],
            highlighter: false,
        }
    }
}

/// The channels of a trace format, in order, and the pressure's maximum.
#[derive(Clone)]
struct Format {
    channels: Vec<String>,
    force_max: f64,
}

impl Default for Format {
    fn default() -> Self {
        Format {
            channels: vec!["X".into(), "Y".into()],
            force_max: 32767.0,
        }
    }
}

/// The strokes of OneNote's InkML (W3C Ink Markup Language), in pt.
pub(super) fn ink_lines(text: &str) -> Vec<Line> {
    let Ok(doc) = roxmltree::Document::parse(text) else {
        return Vec::new();
    };
    let mut brushes: HashMap<String, Brush> = HashMap::new();
    let mut formats: HashMap<String, Format> = HashMap::new();
    let mut default_format: Option<Format> = None;
    for node in doc.descendants() {
        match node.tag_name().name() {
            "brush" => {
                let Some(id) = xml_id(&node) else { continue };
                let mut b = Brush::default();
                let mut transparency: f64 = 0.0;
                for p in node
                    .children()
                    .filter(|c| c.tag_name().name() == "brushProperty")
                {
                    let value = p.attribute("value").unwrap_or("");
                    let units = p.attribute("units").unwrap_or("himetric");
                    match p.attribute("name").unwrap_or("") {
                        "width" => {
                            if let Ok(w) = value.parse::<f64>() {
                                b.width = if units.eq_ignore_ascii_case("himetric") {
                                    w * HIMETRIC
                                } else {
                                    w
                                };
                            }
                        }
                        "color" => {
                            if let Some(c) = hex_color(value) {
                                b.rgba = c;
                            }
                        }
                        "transparency" => transparency = value.parse().unwrap_or(0.0),
                        "tip" if value.eq_ignore_ascii_case("rectangle") => {
                            b.highlighter = true;
                        }
                        _ => {}
                    }
                }
                if transparency > 0.0 {
                    b.highlighter = true;
                    b.rgba[3] = (255.0 - transparency.clamp(0.0, 255.0)).round() as u8;
                }
                brushes.insert(id, b);
            }
            "context" | "inkSource" | "traceFormat" => {
                let Some(tf) = node
                    .descendants()
                    .find(|n| n.tag_name().name() == "traceFormat")
                else {
                    continue;
                };
                let mut f = Format {
                    channels: Vec::new(),
                    force_max: 32767.0,
                };
                for c in tf.children().filter(|c| c.tag_name().name() == "channel") {
                    let name = c.attribute("name").unwrap_or("").to_owned();
                    if name == "F"
                        && let Some(max) = c.attribute("max").and_then(|m| m.parse::<f64>().ok())
                        && max > 0.0
                    {
                        f.force_max = max;
                    }
                    f.channels.push(name);
                }
                if f.channels.is_empty() {
                    continue;
                }
                if let Some(id) = xml_id(&node) {
                    formats.insert(id, f.clone());
                }
                default_format.get_or_insert(f);
            }
            _ => {}
        }
    }
    let mut lines = Vec::new();
    for trace in doc.descendants().filter(|n| n.tag_name().name() == "trace") {
        let format = trace
            .attribute("contextRef")
            .and_then(|r| formats.get(r.trim_start_matches('#')))
            .cloned()
            .or_else(|| default_format.clone())
            .unwrap_or_default();
        let brush = trace
            .attribute("brushRef")
            .and_then(|r| brushes.get(r.trim_start_matches('#')))
            .cloned()
            .unwrap_or_default();
        let text: String = trace.text().unwrap_or("").to_owned();
        let points = trace_points(&text, &format);
        if points.is_empty() {
            continue;
        }
        lines.push(Line {
            tool: if brush.highlighter {
                Tool::Highlighter
            } else {
                Tool::Ballpoint
            },
            rgba: brush.rgba,
            width: brush.width.clamp(0.2, 72.0),
            points,
        });
    }
    lines
}

fn xml_id(node: &roxmltree::Node) -> Option<String> {
    node.attributes()
        .find(|a| a.name() == "id")
        .map(|a| a.value().to_owned())
}

fn hex_color(text: &str) -> Option<[u8; 4]> {
    let h = text.trim().trim_start_matches('#');
    if h.len() < 6 {
        return None;
    }
    let v = |i: usize| u8::from_str_radix(&h[i..i + 2], 16).ok();
    Some([v(0)?, v(2)?, v(4)?, 255])
}

/// The points of a trace: comma-separated points of space-separated
/// values in the format's channel order. Values may carry InkML's
/// qualifiers: `!` explicit, `'` first difference, `"` second difference.
fn trace_points(text: &str, format: &Format) -> Vec<Dot> {
    let n = format.channels.len();
    let x_at = format.channels.iter().position(|c| c == "X");
    let y_at = format.channels.iter().position(|c| c == "Y");
    let f_at = format.channels.iter().position(|c| c == "F");
    let (Some(x_at), Some(y_at)) = (x_at, y_at) else {
        return Vec::new();
    };
    #[derive(Clone, Copy, PartialEq)]
    enum Mode {
        Explicit,
        First,
        Second,
    }
    let mut mode = vec![Mode::Explicit; n];
    let mut value = vec![0.0f64; n];
    let mut velocity = vec![0.0f64; n];
    let mut out = Vec::new();
    for point in text.split(',') {
        let tokens = split_values(point);
        if tokens.is_empty() {
            continue;
        }
        for (i, (q, v)) in tokens.into_iter().enumerate().take(n) {
            if let Some(q) = q {
                mode[i] = match q {
                    '\'' => Mode::First,
                    '"' => Mode::Second,
                    _ => Mode::Explicit,
                };
            }
            match mode[i] {
                Mode::Explicit => {
                    velocity[i] = v - value[i];
                    value[i] = v;
                }
                Mode::First => {
                    velocity[i] = v;
                    value[i] += v;
                }
                Mode::Second => {
                    velocity[i] += v;
                    value[i] += velocity[i];
                }
            }
        }
        let (x, y) = (value[x_at] * HIMETRIC, value[y_at] * HIMETRIC);
        if !x.is_finite() || !y.is_finite() {
            continue;
        }
        let pressure = f_at.map(|f| (value[f] / format.force_max).clamp(0.0, 1.0));
        out.push(Dot { x, y, pressure });
    }
    out
}

/// The values of one point, each with its qualifier, if any.
fn split_values(point: &str) -> Vec<(Option<char>, f64)> {
    let mut out = Vec::new();
    let mut cur = String::new();
    let mut qual = None;
    let flush = |cur: &mut String, qual: &mut Option<char>, out: &mut Vec<(Option<char>, f64)>| {
        if !cur.is_empty() {
            if let Ok(v) = cur.parse::<f64>() {
                out.push((qual.take(), v));
            }
            cur.clear();
        }
    };
    for c in point.chars() {
        match c {
            '!' | '\'' | '"' => {
                flush(&mut cur, &mut qual, &mut out);
                qual = Some(c);
            }
            '-' | '+' if !cur.is_empty() && !cur.ends_with(['e', 'E']) => {
                // "10-5" is two values.
                flush(&mut cur, &mut qual, &mut out);
                cur.push(c);
            }
            c if c.is_whitespace() => flush(&mut cur, &mut qual, &mut out),
            c => cur.push(c),
        }
    }
    flush(&mut cur, &mut qual, &mut out);
    out
}

/// A picture of a page's handwriting, for an import that does not keep
/// ink: one SVG path per stroke.
pub(super) fn sheet_svg(sheet: &Sheet) -> String {
    let mut out = format!(
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{w}\" height=\"{h}\" viewBox=\"0 0 {w} {h}\">\n",
        w = sheet.width,
        h = sheet.height
    );
    for line in &sheet.strokes {
        let Some(first) = line.points.first() else {
            continue;
        };
        let mut d = format!("M{:.2} {:.2}", first.x, first.y);
        if line.points.len() == 1 {
            d.push_str(&format!(" L{:.2} {:.2}", first.x + 0.01, first.y));
        }
        for p in &line.points[1..] {
            d.push_str(&format!(" L{:.2} {:.2}", p.x, p.y));
        }
        let [r, g, b, a] = line.rgba;
        out.push_str(&format!(
            "<path d=\"{d}\" fill=\"none\" stroke=\"#{r:02x}{g:02x}{b:02x}\" stroke-opacity=\"{:.3}\" \
             stroke-width=\"{:.2}\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>\n",
            f64::from(a) / 255.0,
            line.width
        ));
    }
    out.push_str("</svg>\n");
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    const INK: &str = r##"<?xml version="1.0"?>
<inkml:ink xmlns:inkml="http://www.w3.org/2003/InkML">
 <inkml:definitions>
  <inkml:context xml:id="ctx0">
   <inkml:inkSource xml:id="src0">
    <inkml:traceFormat>
     <inkml:channel name="X" type="integer" max="32767" units="himetric"/>
     <inkml:channel name="Y" type="integer" max="32767" units="himetric"/>
     <inkml:channel name="F" type="integer" max="1000" units="dev"/>
    </inkml:traceFormat>
   </inkml:inkSource>
  </inkml:context>
  <inkml:brush xml:id="br0">
   <inkml:brushProperty name="width" value="100" units="himetric"/>
   <inkml:brushProperty name="color" value="#FF0000"/>
  </inkml:brush>
  <inkml:brush xml:id="br1">
   <inkml:brushProperty name="width" value="400" units="himetric"/>
   <inkml:brushProperty name="color" value="#FFFF00"/>
   <inkml:brushProperty name="transparency" value="128"/>
   <inkml:brushProperty name="tip" value="rectangle"/>
  </inkml:brush>
 </inkml:definitions>
 <inkml:traceGroup>
  <inkml:trace contextRef="#ctx0" brushRef="#br0">2540 2540 500, 5080 2540 1000, '100 0 0</inkml:trace>
  <inkml:trace contextRef="#ctx0" brushRef="#br1">0 0 0, 2540 0 0</inkml:trace>
 </inkml:traceGroup>
</inkml:ink>"##;

    #[test]
    fn inkml_strokes_with_pressure_and_brushes() {
        let lines = ink_lines(INK);
        assert_eq!(lines.len(), 2);
        let pen = &lines[0];
        assert!(matches!(pen.tool, Tool::Ballpoint));
        assert_eq!(pen.rgba, [255, 0, 0, 255]);
        assert!((pen.width - 100.0 * HIMETRIC).abs() < 1e-9);
        assert_eq!(pen.points.len(), 3);
        assert!((pen.points[0].x - 72.0).abs() < 1e-9 && (pen.points[0].y - 72.0).abs() < 1e-9);
        assert_eq!(pen.points[0].pressure, Some(0.5));
        assert_eq!(pen.points[1].pressure, Some(1.0));
        // A first difference after the explicit points.
        assert!((pen.points[2].x - 5180.0 * HIMETRIC).abs() < 1e-9);
        let hl = &lines[1];
        assert!(matches!(hl.tool, Tool::Highlighter));
        assert_eq!(hl.rgba, [255, 255, 0, 127]);
    }

    #[test]
    fn values_with_qualifiers_and_signs() {
        assert_eq!(
            split_values("10-5 '3 !7"),
            vec![
                (None, 10.0),
                (None, -5.0),
                (Some('\''), 3.0),
                (Some('!'), 7.0)
            ]
        );
        assert_eq!(
            split_values(" 1.5e-3 2 "),
            vec![(None, 0.0015), (None, 2.0)]
        );
    }

    #[test]
    fn multipart_content_is_split() {
        let body = "--B\r\nContent-Type: text/html\r\n\r\n<html><body><p>Hi</p></body></html>\r\n\
                    --B\r\nContent-Type: application/inkml+xml\r\n\r\n<ink/>\r\n--B--\r\n";
        let (html, ink) = split_content("multipart/related; boundary=B", body.as_bytes());
        assert!(html.contains("<p>Hi</p>"));
        assert_eq!(ink.as_deref(), Some("<ink/>"));
        let (html, ink) = split_content("text/html", b"<p>x</p>");
        assert_eq!((html.as_str(), ink), ("<p>x</p>", None));
    }

    #[test]
    fn sign_in_needs_a_client_id_and_builds_a_pkce_url() {
        assert!(onenote_sign_in_start("", "msauth.org.inkstead.app://auth").is_err());
        let req = onenote_sign_in_start("abc", "org.inkstead.app:/onenote").unwrap();
        assert!(req.url.contains("client_id=abc"));
        assert!(req.url.contains("code_challenge_method=S256"));
        assert!(req.url.contains("scope=Notes.Read%20offline_access"));
        assert!(is_onenote_sign_in(&format!(
            "org.inkstead.app:/onenote?code=x&state={}",
            req.state
        )));
        assert!(!is_onenote_sign_in(
            "org.inkstead.app:/onenote?code=x&state=nope"
        ));
        let err = onenote_sign_in_finish(&format!(
            "org.inkstead.app:/onenote?error=access_denied&state={}",
            req.state
        ))
        .unwrap_err();
        assert!(err.to_string().contains("cancelled"), "{err}");
    }

    #[test]
    fn handwriting_as_a_picture() {
        let sheet = Sheet {
            width: 100.0,
            height: 50.0,
            strokes: ink_lines(INK),
            ..Sheet::default()
        };
        let svg = sheet_svg(&sheet);
        assert!(svg.starts_with("<svg"));
        assert_eq!(svg.matches("<path").count(), 2);
        assert!(svg.contains("stroke=\"#ff0000\""));
    }
}
