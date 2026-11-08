// SPDX-License-Identifier: GPL-3.0-or-later

//! A small WebDAV client for backups and folder sync (SYN-19): `PROPFIND`, `MKCOL`, `PUT`,
//! `GET` and `DELETE` with basic authentication. On Nextcloud a big file
//! goes up with chunked upload v2, so no request carries more than one
//! chunk.

use std::io::{Read, Write};
use std::path::Path;
use std::sync::OnceLock;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use reqwest::{Method, RequestBuilder, StatusCode};

use crate::error::{Error, IoContext, Result};

/// The size of one Nextcloud chunk; files up to this size go in one `PUT`.
const CHUNK: usize = 10 << 20;

static CHUNK_FOR_TEST: AtomicUsize = AtomicUsize::new(0);

/// Test hook: a smaller chunk size, so a test covers chunked uploads with
/// a small library. 0 restores the default.
#[doc(hidden)]
pub fn set_webdav_chunk_for_test(bytes: usize) {
    CHUNK_FOR_TEST.store(bytes, Ordering::SeqCst);
}

fn chunk_size() -> usize {
    match CHUNK_FOR_TEST.load(Ordering::SeqCst) {
        0 => CHUNK,
        n => n,
    }
}

fn http() -> reqwest::Client {
    static CLIENT: OnceLock<reqwest::Client> = OnceLock::new();
    CLIENT
        .get_or_init(|| {
            // No overall timeout: a backup of a big library takes long.
            reqwest::Client::builder()
                .connect_timeout(Duration::from_secs(15))
                .read_timeout(Duration::from_secs(120))
                .user_agent(concat!("inkstead-core/", env!("CARGO_PKG_VERSION")))
                .build()
                .unwrap_or_default()
        })
        .clone()
}

/// One entry of a folder listing.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct DavEntry {
    /// The last segment of the path, decoded.
    pub name: String,
    pub is_folder: bool,
    pub size: u64,
    /// The `getetag`, without quotes; empty when the server sends none.
    pub etag: String,
    /// The `getlastmodified` text as the server sent it.
    pub modified: String,
}

/// A WebDAV server as the person set it up.
pub(crate) struct Dav {
    /// The folder everything goes in, ending in `/`.
    base: String,
    user: String,
    password: String,
}

fn net(e: reqwest::Error) -> Error {
    let text = e.to_string();
    Error::Sync(format!(
        "The server could not be reached ({}).",
        text.chars().take(120).collect::<String>()
    ))
}

/// The message for an answer that is not a success.
fn refused(status: StatusCode, what: &str) -> Error {
    Error::Sync(match status.as_u16() {
        401 | 403 => "The server refused the user name or app password.".to_owned(),
        404 => "The server has no such folder. Check the address.".to_owned(),
        507 => "The server is full.".to_owned(),
        _ => format!("The server answered {status} to {what}."),
    })
}

/// Percent-encodes one path segment.
pub(crate) fn enc_segment(seg: &str) -> String {
    let mut out = String::new();
    for b in seg.bytes() {
        if b.is_ascii_alphanumeric() || b"-._~".contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

fn dec(text: &str) -> String {
    let b = text.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'%'
            && i + 2 < b.len()
            && let Ok(v) = u8::from_str_radix(&text[i + 1..i + 3], 16)
        {
            out.push(v);
            i += 3;
            continue;
        }
        out.push(b[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// The address as typed: `https://` added when there is no scheme, and a
/// trailing `/`.
pub(crate) fn normalize(url: &str) -> Result<String> {
    let url = url.trim();
    let url = if url.contains("://") {
        url.to_owned()
    } else {
        format!("https://{url}")
    };
    let parsed = reqwest::Url::parse(&url)
        .map_err(|_| Error::InvalidArgument("the server address is not a URL".into()))?;
    if !matches!(parsed.scheme(), "http" | "https") || parsed.host_str().is_none() {
        return Err(Error::InvalidArgument(
            "the server address must start with https://".into(),
        ));
    }
    let mut out = parsed.to_string();
    if !out.ends_with('/') {
        out.push('/');
    }
    Ok(out)
}

/// Reads a `207 Multi-Status` body. The first entry is the folder itself
/// when `skip_self` is set.
pub(crate) fn parse_multistatus(body: &str, skip_self: bool) -> Result<Vec<DavEntry>> {
    let doc = roxmltree::Document::parse(body)
        .map_err(|_| Error::Sync("The server sent a listing that is not WebDAV.".into()))?;
    let mut out = Vec::new();
    for (i, resp) in doc
        .descendants()
        .filter(|n| n.has_tag_name(("DAV:", "response")))
        .enumerate()
    {
        if skip_self && i == 0 {
            continue;
        }
        let href = resp
            .descendants()
            .find(|n| n.has_tag_name(("DAV:", "href")))
            .and_then(|n| n.text())
            .unwrap_or_default()
            .trim();
        let is_folder = resp
            .descendants()
            .any(|n| n.has_tag_name(("DAV:", "collection")));
        let size = resp
            .descendants()
            .find(|n| n.has_tag_name(("DAV:", "getcontentlength")))
            .and_then(|n| n.text())
            .and_then(|t| t.trim().parse().ok())
            .unwrap_or(0);
        let text_of = |tag: &str| {
            resp.descendants()
                .find(|n| n.has_tag_name(("DAV:", tag)))
                .and_then(|n| n.text())
                .unwrap_or_default()
                .trim()
                .to_owned()
        };
        let etag = text_of("getetag")
            .trim_start_matches("W/")
            .trim_matches('"')
            .to_owned();
        let modified = text_of("getlastmodified");
        let path = href.trim_end_matches('/');
        let name = dec(path.rsplit('/').next().unwrap_or_default());
        if name.is_empty() {
            continue;
        }
        out.push(DavEntry {
            name,
            is_folder,
            size,
            etag,
            modified,
        });
    }
    Ok(out)
}

const PROPFIND_BODY: &str = r#"<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/><d:getcontentlength/><d:getetag/><d:getlastmodified/></d:prop></d:propfind>"#;

impl Dav {
    pub(crate) fn new(base: &str, user: &str, password: &str) -> Result<Self> {
        Ok(Dav {
            base: normalize(base)?,
            user: user.trim().to_owned(),
            password: password.to_owned(),
        })
    }

    pub(crate) fn base(&self) -> &str {
        &self.base
    }

    /// True for a Nextcloud files folder, whose folder ETags change when
    /// anything inside them changes.
    pub(crate) fn is_nextcloud(&self) -> bool {
        self.base.contains("/remote.php/dav/files/")
    }

    fn url(&self, path: &str) -> String {
        let rel: Vec<String> = path
            .split('/')
            .filter(|s| !s.is_empty())
            .map(enc_segment)
            .collect();
        format!("{}{}", self.base, rel.join("/"))
    }

    fn request(&self, method: Method, url: &str) -> RequestBuilder {
        http()
            .request(method, url)
            .basic_auth(&self.user, Some(&self.password))
    }

    /// The entries of a folder (`depth` 1), or `None` when it is not there.
    pub(crate) async fn list(&self, path: &str) -> Result<Option<Vec<DavEntry>>> {
        let mut url = self.url(path);
        if !url.ends_with('/') {
            url.push('/');
        }
        let resp = self
            .request(Method::from_bytes(b"PROPFIND").unwrap_or(Method::GET), &url)
            .header("Depth", "1")
            .header("content-type", "application/xml; charset=utf-8")
            .body(PROPFIND_BODY)
            .send()
            .await
            .map_err(net)?;
        let status = resp.status();
        if status == StatusCode::NOT_FOUND {
            return Ok(None);
        }
        if status.as_u16() != 207 {
            return Err(refused(status, "a listing"));
        }
        let body = resp.text().await.map_err(net)?;
        parse_multistatus(&body, true).map(Some)
    }

    /// True when the base folder answers as a WebDAV folder.
    pub(crate) async fn check(&self) -> Result<bool> {
        let resp = self
            .request(
                Method::from_bytes(b"PROPFIND").unwrap_or(Method::GET),
                &self.base,
            )
            .header("Depth", "0")
            .header("content-type", "application/xml; charset=utf-8")
            .body(PROPFIND_BODY)
            .send()
            .await
            .map_err(net)?;
        let status = resp.status();
        match status.as_u16() {
            207 => Ok(true),
            401 | 403 => Err(refused(status, "the sign-in")),
            _ => Ok(false),
        }
    }

    /// Makes a folder; one that is there already is fine.
    pub(crate) async fn mkcol(&self, path: &str) -> Result<()> {
        let resp = self
            .request(
                Method::from_bytes(b"MKCOL").unwrap_or(Method::PUT),
                &self.url(path),
            )
            .send()
            .await
            .map_err(net)?;
        let status = resp.status();
        if status.is_success() || status == StatusCode::METHOD_NOT_ALLOWED {
            return Ok(());
        }
        Err(refused(status, "making a folder"))
    }

    pub(crate) async fn put(&self, path: &str, bytes: Vec<u8>) -> Result<()> {
        let resp = self
            .request(Method::PUT, &self.url(path))
            .header("content-type", "application/octet-stream")
            .body(bytes)
            .send()
            .await
            .map_err(net)?;
        let status = resp.status();
        if status.is_success() {
            return Ok(());
        }
        Err(refused(status, "an upload"))
    }

    /// Uploads a file from disk: in chunks on Nextcloud when it is big,
    /// otherwise in one request.
    pub(crate) async fn put_file(&self, path: &str, file: &Path) -> Result<()> {
        let size = std::fs::metadata(file).at(file)?.len();
        if size as usize > chunk_size()
            && let Some(uploads) = self.nextcloud_uploads()
        {
            return self.put_chunked(&uploads, path, file).await;
        }
        let bytes = std::fs::read(file).at(file)?;
        self.put(path, bytes).await
    }

    /// `<origin>/remote.php/dav/uploads/<user>` when the base is a
    /// Nextcloud files folder.
    fn nextcloud_uploads(&self) -> Option<String> {
        let at = self.base.find("/remote.php/dav/files/")?;
        let rest = &self.base[at + "/remote.php/dav/files/".len()..];
        let user = rest.split('/').next().filter(|u| !u.is_empty())?;
        Some(format!(
            "{}/remote.php/dav/uploads/{user}",
            &self.base[..at]
        ))
    }

    /// Nextcloud chunked upload v2: a folder under `uploads`, numbered
    /// chunks, then `MOVE` of `.file` to the destination.
    async fn put_chunked(&self, uploads: &str, path: &str, file: &Path) -> Result<()> {
        let dest = self.url(path);
        let folder = format!(
            "{uploads}/inkstead-{}",
            crate::util::hex(&crate::sync::crypto::random::<8>())
        );
        let total = std::fs::metadata(file).at(file)?.len();
        let resp = self
            .request(Method::from_bytes(b"MKCOL").unwrap_or(Method::PUT), &folder)
            .header("Destination", &dest)
            .send()
            .await
            .map_err(net)?;
        if !resp.status().is_success() {
            return Err(refused(resp.status(), "starting an upload"));
        }
        let result = async {
            let mut f = std::fs::File::open(file).at(file)?;
            let size = chunk_size();
            let mut n = 1u32;
            loop {
                let mut buf = Vec::with_capacity(size);
                (&mut f).take(size as u64).read_to_end(&mut buf).at(file)?;
                if buf.is_empty() {
                    break;
                }
                let resp = self
                    .request(Method::PUT, &format!("{folder}/{n:05}"))
                    .header("Destination", &dest)
                    .header("OC-Total-Length", total.to_string())
                    .body(buf)
                    .send()
                    .await
                    .map_err(net)?;
                if !resp.status().is_success() {
                    return Err(refused(resp.status(), "an upload"));
                }
                n += 1;
            }
            let resp = self
                .request(
                    Method::from_bytes(b"MOVE").unwrap_or(Method::PUT),
                    &format!("{folder}/.file"),
                )
                .header("Destination", &dest)
                .header("OC-Total-Length", total.to_string())
                .send()
                .await
                .map_err(net)?;
            if !resp.status().is_success() {
                return Err(refused(resp.status(), "finishing an upload"));
            }
            Ok(())
        }
        .await;
        if result.is_err() {
            // The server cleans up old upload folders too; this is only
            // to free the space sooner.
            let _ = self.request(Method::DELETE, &folder).send().await;
        }
        result
    }

    /// Downloads a small file into memory; `None` when it is not there.
    pub(crate) async fn get(&self, path: &str) -> Result<Option<Vec<u8>>> {
        let resp = self
            .request(Method::GET, &self.url(path))
            .send()
            .await
            .map_err(net)?;
        let status = resp.status();
        if status == StatusCode::NOT_FOUND {
            return Ok(None);
        }
        if !status.is_success() {
            return Err(refused(status, "a download"));
        }
        Ok(Some(resp.bytes().await.map_err(net)?.to_vec()))
    }

    /// Downloads a file to `dest`; false when it is not there.
    pub(crate) async fn get_to_file(&self, path: &str, dest: &Path) -> Result<bool> {
        let mut resp = self
            .request(Method::GET, &self.url(path))
            .send()
            .await
            .map_err(net)?;
        let status = resp.status();
        if status == StatusCode::NOT_FOUND {
            return Ok(false);
        }
        if !status.is_success() {
            return Err(refused(status, "a download"));
        }
        let mut out = std::fs::File::create(dest).at(dest)?;
        while let Some(chunk) = resp.chunk().await.map_err(net)? {
            out.write_all(&chunk).at(dest)?;
        }
        out.sync_all().at(dest)?;
        Ok(true)
    }

    pub(crate) async fn delete(&self, path: &str) -> Result<()> {
        let resp = self
            .request(Method::DELETE, &self.url(path))
            .send()
            .await
            .map_err(net)?;
        let status = resp.status();
        if status.is_success() || status == StatusCode::NOT_FOUND {
            return Ok(());
        }
        Err(refused(status, "a delete"))
    }
}

/// Finds the WebDAV folder for what the person typed. A Nextcloud address
/// without a path (`https://cloud.example.org`) becomes the person's files
/// folder, `.../remote.php/dav/files/<user>/`.
pub(crate) async fn resolve(url: &str, user: &str, password: &str) -> Result<Dav> {
    let dav = Dav::new(url, user, password)?;
    if dav.check().await? {
        return Ok(dav);
    }
    let parsed = reqwest::Url::parse(dav.base())
        .map_err(|_| Error::InvalidArgument("the server address is not a URL".into()))?;
    let path = parsed.path().trim_end_matches('/');
    let guess = if path.ends_with("/remote.php/webdav") {
        format!(
            "{}/remote.php/dav/files/{}/",
            &dav.base()[..dav.base().len() - "/remote.php/webdav/".len()],
            enc_segment(user.trim())
        )
    } else if path.is_empty() || !path.contains("/remote.php/") {
        format!(
            "{}remote.php/dav/files/{}/",
            dav.base(),
            enc_segment(user.trim())
        )
    } else {
        String::new()
    };
    if !guess.is_empty() {
        let nc = Dav::new(&guess, user, password)?;
        if nc.check().await? {
            return Ok(nc);
        }
    }
    Err(Error::Sync(
        "No WebDAV folder at this address. For Nextcloud, use the WebDAV address under Files › Settings."
            .into(),
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn addresses() {
        assert_eq!(
            normalize("cloud.example.org").unwrap(),
            "https://cloud.example.org/"
        );
        assert_eq!(
            normalize(" https://x.org/dav ").unwrap(),
            "https://x.org/dav/"
        );
        assert!(normalize("ftp://x.org").is_err());
        let dav = Dav::new("https://x.org/remote.php/dav/files/ali/", "ali", "pw").unwrap();
        assert_eq!(
            dav.nextcloud_uploads().as_deref(),
            Some("https://x.org/remote.php/dav/uploads/ali")
        );
        assert_eq!(
            dav.url("Inkstead/a b.zip"),
            "https://x.org/remote.php/dav/files/ali/Inkstead/a%20b.zip"
        );
        assert_eq!(
            Dav::new("https://x.org/dav", "a", "b")
                .unwrap()
                .nextcloud_uploads(),
            None
        );
    }

    #[test]
    fn listings() {
        let body = r#"<?xml version="1.0"?>
<d:multistatus xmlns:d="DAV:">
 <d:response><d:href>/dav/Inkstead/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat></d:response>
 <d:response><d:href>/dav/Inkstead/Inkstead-My%20notes-2026-10-25T0300.zip</d:href><d:propstat><d:prop><d:resourcetype/><d:getcontentlength>1234</d:getcontentlength><d:getetag>"abc"</d:getetag><d:getlastmodified>Sun, 25 Oct 2026 03:00:00 GMT</d:getlastmodified></d:prop></d:propstat></d:response>
 <d:response><d:href>/dav/Inkstead/old/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat></d:response>
</d:multistatus>"#;
        let list = parse_multistatus(body, true).unwrap();
        assert_eq!(
            list,
            vec![
                DavEntry {
                    name: "Inkstead-My notes-2026-10-25T0300.zip".into(),
                    is_folder: false,
                    size: 1234,
                    etag: "abc".into(),
                    modified: "Sun, 25 Oct 2026 03:00:00 GMT".into(),
                },
                DavEntry {
                    name: "old".into(),
                    is_folder: true,
                    size: 0,
                    etag: String::new(),
                    modified: String::new(),
                },
            ]
        );
        assert!(parse_multistatus("not xml", true).is_err());
    }
}
