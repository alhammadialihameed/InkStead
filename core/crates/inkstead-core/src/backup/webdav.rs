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

use crate::document::webnote::is_public_ip;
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
        .get_or_init(|| builder().build().unwrap_or_default())
        .clone()
}

/// The client for plain `http://` addresses: its names resolve to addresses on the person's own network only
/// (#877), so the sign-in and the notes never cross the internet unencrypted.
fn plain_http() -> reqwest::Client {
    static CLIENT: OnceLock<reqwest::Client> = OnceLock::new();
    CLIENT
        .get_or_init(|| {
            builder()
                .dns_resolver(std::sync::Arc::new(LocalOnly))
                .build()
                .unwrap_or_default()
        })
        .clone()
}

fn builder() -> reqwest::ClientBuilder {
    // No overall timeout: a backup of a big library takes long.
    reqwest::Client::builder()
        .connect_timeout(Duration::from_secs(15))
        .read_timeout(Duration::from_secs(120))
        .user_agent(concat!("inkstead-core/", env!("CARGO_PKG_VERSION")))
        .redirect(redirects())
}

/// Never from https down to http, and never to plain http on the public internet (#877).
pub(crate) fn redirects() -> reqwest::redirect::Policy {
    reqwest::redirect::Policy::custom(|attempt| {
        let downgrade = attempt.url().scheme() == "http"
            && attempt.previous().iter().any(|u| u.scheme() == "https");
        if downgrade || check_transport(attempt.url().as_str()).is_err() {
            attempt.error(USE_HTTPS)
        } else if attempt.previous().len() >= 10 {
            attempt.error("too many redirects")
        } else {
            attempt.follow()
        }
    })
}

/// Plain http would carry the sign-in and the notes unencrypted (#877). The text of [`Error::InsecureTransport`],
/// also what a refused redirect or name lookup carries inside reqwest's error.
pub(crate) const USE_HTTPS: &str =
    "Use an https:// address. Plain http:// works only for a server on your own network.";

/// Whether `url` may be used: `https` always; `http` only to a server on the person's own network. A literal
/// address must be a local one (loopback, private, link-local); a name is let through here and checked where it
/// resolves ([`LocalOnly`]), so `nas.local` or a home router's name works and a public name does not.
pub(crate) fn check_transport(url: &str) -> Result<()> {
    let parsed = reqwest::Url::parse(url)
        .map_err(|_| Error::InvalidArgument("the server address is not a URL".into()))?;
    if parsed.scheme() != "http" {
        return Ok(());
    }
    let host = parsed.host_str().unwrap_or_default();
    let bare = host.trim_start_matches('[').trim_end_matches(']');
    match bare.parse::<std::net::IpAddr>() {
        Ok(ip) if is_public_ip(ip) => Err(Error::InsecureTransport),
        _ => Ok(()),
    }
}

/// Resolves a plain-http server's name to local addresses only: a name with any address on the public internet is
/// refused, so plain http never leaves the person's own network.
pub(crate) struct LocalOnly;

impl reqwest::dns::Resolve for LocalOnly {
    fn resolve(&self, name: reqwest::dns::Name) -> reqwest::dns::Resolving {
        let host = name.as_str().to_owned();
        Box::pin(async move {
            let found: Vec<std::net::SocketAddr> =
                tokio::net::lookup_host((host.as_str(), 0)).await?.collect();
            if found.is_empty() || found.iter().any(|a| is_public_ip(a.ip())) {
                return Err(USE_HTTPS.into());
            }
            let addrs: reqwest::dns::Addrs = Box::new(found.into_iter());
            Ok(addrs)
        })
    }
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

pub(crate) fn net(e: reqwest::Error) -> Error {
    // A refused plain-http address or redirect: say so, not "could not be reached".
    let mut source: Option<&dyn std::error::Error> = Some(&e);
    while let Some(err) = source {
        if err.to_string().contains(USE_HTTPS) {
            return Error::InsecureTransport;
        }
        source = err.source();
    }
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

/// A backup or key file by this name is in the place already: it is never
/// replaced.
pub(crate) fn already_there() -> Error {
    Error::Sync("A backup from this minute is already there. Try again in a minute.".into())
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
            && let Some(Ok(v)) = text.get(i + 1..i + 3).map(|h| u8::from_str_radix(h, 16))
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

    /// A request with the sign-in. Plain http only to a server on the person's own network (#877): an address on
    /// the public internet is refused here, a name is checked where it resolves ([`LocalOnly`]).
    fn request(&self, method: Method, url: &str) -> Result<RequestBuilder> {
        check_transport(url)?;
        let client = if url.starts_with("http://") {
            plain_http()
        } else {
            http()
        };
        Ok(client
            .request(method, url)
            .basic_auth(&self.user, Some(&self.password)))
    }

    /// The entries of a folder (`depth` 1), or `None` when it is not there.
    pub(crate) async fn list(&self, path: &str) -> Result<Option<Vec<DavEntry>>> {
        let mut url = self.url(path);
        if !url.ends_with('/') {
            url.push('/');
        }
        let resp = self
            .request(Method::from_bytes(b"PROPFIND").unwrap_or(Method::GET), &url)?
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
            )?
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
            )?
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
            .request(Method::PUT, &self.url(path))?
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

    /// Uploads `bytes` as a new file: refused with [`already_there`] when
    /// the server has a file by that name (`If-None-Match: *`).
    pub(crate) async fn put_new(&self, path: &str, bytes: Vec<u8>) -> Result<()> {
        let resp = self
            .request(Method::PUT, &self.url(path))?
            .header("content-type", "application/octet-stream")
            .header("If-None-Match", "*")
            .body(bytes)
            .send()
            .await
            .map_err(net)?;
        let status = resp.status();
        if status.is_success() {
            return Ok(());
        }
        if status == StatusCode::PRECONDITION_FAILED {
            return Err(already_there());
        }
        Err(refused(status, "an upload"))
    }

    /// Uploads a file from disk as a new file, never over one that is
    /// there: in chunks on Nextcloud when it is big, otherwise in one
    /// request.
    pub(crate) async fn put_file(&self, path: &str, file: &Path) -> Result<()> {
        let size = std::fs::metadata(file).at(file)?.len();
        if size as usize > chunk_size()
            && let Some(uploads) = self.nextcloud_uploads()
        {
            return self.put_chunked(&uploads, path, file).await;
        }
        let bytes = std::fs::read(file).at(file)?;
        self.put_new(path, bytes).await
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
            .request(Method::from_bytes(b"MKCOL").unwrap_or(Method::PUT), &folder)?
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
                    .request(Method::PUT, &format!("{folder}/{n:05}"))?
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
                )?
                .header("Destination", &dest)
                .header("OC-Total-Length", total.to_string())
                .header("Overwrite", "F")
                .send()
                .await
                .map_err(net)?;
            if resp.status() == StatusCode::PRECONDITION_FAILED {
                return Err(already_there());
            }
            if !resp.status().is_success() {
                return Err(refused(resp.status(), "finishing an upload"));
            }
            Ok(())
        }
        .await;
        if result.is_err() {
            // The server cleans up old upload folders too; this is only
            // to free the space sooner.
            if let Ok(request) = self.request(Method::DELETE, &folder) {
                let _ = request.send().await;
            }
        }
        result
    }

    /// Downloads a small file into memory; `None` when it is not there.
    pub(crate) async fn get(&self, path: &str) -> Result<Option<Vec<u8>>> {
        let resp = self
            .request(Method::GET, &self.url(path))?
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
            .request(Method::GET, &self.url(path))?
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
            .request(Method::DELETE, &self.url(path))?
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
    // A new address on plain http to the public internet is refused before anything is sent (#877).
    check_transport(dav.base())?;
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

    /// #877: https anywhere; plain http only to an address on the person's own network. A name is checked where it
    /// resolves, so it passes here.
    #[test]
    fn plain_http_only_on_the_own_network() {
        for ok in [
            "https://cloud.example.org/dav/",
            "https://8.8.8.8/dav/",
            "http://127.0.0.1:8080/dav/",
            "http://192.168.1.20/remote.php/dav/files/ali/",
            "http://10.0.0.2/",
            "http://172.16.4.1/",
            "http://169.254.1.1/",
            "http://[::1]/",
            "http://[fe80::1]/",
            "http://[fd12::3]/",
            "http://nas.local/",
            "http://localhost:8080/",
        ] {
            assert!(check_transport(ok).is_ok(), "{ok} was refused");
        }
        for refused in [
            "http://8.8.8.8/dav/",
            "http://1.1.1.1:8080/",
            "http://[2606:4700::1111]/",
        ] {
            let err = check_transport(refused).unwrap_err();
            assert!(err.to_string().contains(USE_HTTPS), "{refused}: {err}");
        }
    }

    /// An account set up earlier with a public plain-http address: every request is refused before anything is
    /// sent, with the words sync status shows, and a new setup is refused at once.
    #[test]
    fn a_public_plain_http_server_is_refused_before_sending() {
        let dav = Dav::new("http://8.8.8.8/dav", "ali", "secret").unwrap();
        let err = crate::sync::runtime().block_on(dav.check()).unwrap_err();
        assert!(matches!(&err, Error::InsecureTransport), "{err}");
        let err = crate::sync::runtime()
            .block_on(dav.put("a.txt", b"notes".to_vec()))
            .unwrap_err();
        assert!(matches!(&err, Error::InsecureTransport), "{err}");
        // `Dav` has no Debug (it holds the password), so no unwrap_err here.
        let resolved = crate::sync::runtime().block_on(resolve("http://8.8.8.8/", "ali", "secret"));
        assert!(
            matches!(resolved, Err(Error::InsecureTransport)),
            "a public plain-http setup was not refused"
        );
    }

    /// The error's text is the sentence a refused redirect or lookup carries, so both read the same (#877).
    #[test]
    fn the_insecure_transport_error_says_use_https() {
        assert_eq!(Error::InsecureTransport.to_string(), USE_HTTPS);
    }

    /// A name on plain http resolves to local addresses only.
    #[test]
    fn plain_http_names_resolve_to_the_own_network_only() {
        use reqwest::dns::Resolve;
        use std::str::FromStr;
        let found: Vec<std::net::SocketAddr> = crate::sync::runtime()
            .block_on(LocalOnly.resolve(reqwest::dns::Name::from_str("localhost").unwrap()))
            .map(|addrs| addrs.collect())
            .unwrap();
        assert!(!found.is_empty());
        assert!(found.iter().all(|a| !is_public_ip(a.ip())));
    }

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

    /// A `%` right before a character of more than one byte is kept as it is.
    #[test]
    fn a_loose_percent_sign_in_a_name() {
        assert_eq!(dec("100%é%20b%2"), "100%é b%2");
        assert_eq!(dec("%4é"), "%4é");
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

    type Files = std::sync::Arc<std::sync::Mutex<std::collections::HashMap<String, Vec<u8>>>>;

    /// A WebDAV server that keeps files in memory and, like a real one, answers 412 to `If-None-Match: *` on a
    /// name it has, and to a `MOVE` with `Overwrite: F` onto one.
    fn start_refusing_server() -> (Files, String) {
        use axum::body::Bytes;
        use axum::extract::State;
        use axum::http::{HeaderMap, Method as M, StatusCode as S, Uri};
        use axum::response::IntoResponse;

        async fn handle(
            State(files): State<Files>,
            method: M,
            uri: Uri,
            headers: HeaderMap,
            body: Bytes,
        ) -> axum::response::Response {
            let path = uri.path().to_owned();
            let mut files = files.lock().unwrap();
            let header = |name: &str| {
                headers
                    .get(name)
                    .and_then(|v| v.to_str().ok())
                    .map(str::to_owned)
            };
            match method.as_str() {
                "MKCOL" => S::CREATED.into_response(),
                "PUT" => {
                    if header("if-none-match").as_deref() == Some("*") && files.contains_key(&path)
                    {
                        return S::PRECONDITION_FAILED.into_response();
                    }
                    files.insert(path, body.to_vec());
                    S::CREATED.into_response()
                }
                "MOVE" => {
                    let dest = header("destination").unwrap_or_default();
                    let dest = dest
                        .find("/remote.php/")
                        .map(|i| dest[i..].to_owned())
                        .unwrap_or(dest);
                    if header("overwrite").as_deref() == Some("F") && files.contains_key(&dest) {
                        return S::PRECONDITION_FAILED.into_response();
                    }
                    let folder = path.trim_end_matches("/.file").to_owned();
                    let mut chunks: Vec<(String, Vec<u8>)> = files
                        .iter()
                        .filter(|(k, _)| k.starts_with(&format!("{folder}/")))
                        .map(|(k, v)| (k.clone(), v.clone()))
                        .collect();
                    chunks.sort();
                    let joined: Vec<u8> = chunks.iter().flat_map(|(_, v)| v.clone()).collect();
                    files.insert(dest, joined);
                    S::CREATED.into_response()
                }
                "DELETE" => S::NO_CONTENT.into_response(),
                _ => S::METHOD_NOT_ALLOWED.into_response(),
            }
        }

        let files: Files = Default::default();
        let app = axum::Router::new()
            .route("/{*path}", axum::routing::any(handle))
            .with_state(std::sync::Arc::clone(&files));
        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        listener.set_nonblocking(true).unwrap();
        let port = listener.local_addr().unwrap().port();
        std::thread::spawn(move || {
            let rt = tokio::runtime::Builder::new_current_thread()
                .enable_all()
                .build()
                .unwrap();
            rt.block_on(async move {
                let listener = tokio::net::TcpListener::from_std(listener).unwrap();
                axum::serve(listener, app).await.unwrap();
            });
        });
        (
            files,
            format!("http://127.0.0.1:{port}/remote.php/dav/files/demo/"),
        )
    }

    #[test]
    fn an_upload_never_replaces_a_file_the_server_has() {
        let (files, base) = start_refusing_server();
        let dav = Dav::new(&base, "demo", "pw").unwrap();
        let rt = crate::sync::runtime();
        let at = "/remote.php/dav/files/demo/Inkstead/Inkstead-Notes-2026-12-03T0300.zip";
        files
            .lock()
            .unwrap()
            .insert(at.to_owned(), b"first".to_vec());

        // One request.
        let err = rt
            .block_on(dav.put_new(
                "Inkstead/Inkstead-Notes-2026-12-03T0300.zip",
                b"second".to_vec(),
            ))
            .unwrap_err();
        assert!(err.to_string().contains("already there"), "{err}");
        assert_eq!(files.lock().unwrap().get(at).unwrap(), b"first");

        // In chunks (Nextcloud), finished with a MOVE.
        let dir = tempfile::tempdir().unwrap();
        let src = dir.path().join("upload.zip");
        std::fs::write(&src, vec![7u8; 40]).unwrap();
        set_webdav_chunk_for_test(16);
        let result = rt.block_on(dav.put_file("Inkstead/Inkstead-Notes-2026-12-03T0300.zip", &src));
        set_webdav_chunk_for_test(0);
        let err = result.unwrap_err();
        assert!(err.to_string().contains("already there"), "{err}");
        assert_eq!(files.lock().unwrap().get(at).unwrap(), b"first");

        // A new name is written.
        rt.block_on(dav.put_new("Inkstead/new.zip", b"new".to_vec()))
            .unwrap();
        assert_eq!(
            files
                .lock()
                .unwrap()
                .get("/remote.php/dav/files/demo/Inkstead/new.zip")
                .unwrap(),
            b"new"
        );
    }
}
