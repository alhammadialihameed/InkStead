// SPDX-License-Identifier: GPL-3.0-or-later

//! Nextcloud Login Flow v2 (SYN-19): the app opens the login page in the
//! browser, the person signs in there (with two-factor and whatever else
//! the server asks) and grants access, and the app polls until the server
//! hands over a new app password. The person never types a password into
//! Inkstead.
//!
//! 1. `POST <server>/index.php/login/v2` answers the login page and a poll
//!    endpoint with a token.
//! 2. `POST <endpoint>` with `token=…` answers 404 until access is granted,
//!    then the server address, the login name and the app password, once.

use std::sync::OnceLock;
use std::time::Duration;

use reqwest::StatusCode;
use serde::Deserialize;

use super::webdav::{enc_segment, normalize};
use crate::error::{Error, Result};
use crate::sync::runtime;

/// A started login: open `login_url` in the browser, then poll.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct NextcloudLogin {
    pub login_url: String,
    pub poll_endpoint: String,
    pub poll_token: String,
}

/// What the server hands over once access is granted.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct NextcloudCredentials {
    /// The server address, as the server gives it.
    pub server: String,
    pub login_name: String,
    /// A new app password just for Inkstead; the person can revoke it in
    /// Nextcloud's security settings.
    pub app_password: String,
    /// The person's files folder over WebDAV
    /// (`<server>/remote.php/dav/files/<login>/`).
    pub webdav_url: String,
}

fn http() -> reqwest::Client {
    static CLIENT: OnceLock<reqwest::Client> = OnceLock::new();
    CLIENT
        .get_or_init(|| builder().build().unwrap_or_default())
        .clone()
}

/// For a plain `http://` server: names resolve to the person's own network only (#877).
fn plain_http() -> reqwest::Client {
    static CLIENT: OnceLock<reqwest::Client> = OnceLock::new();
    CLIENT
        .get_or_init(|| {
            builder()
                .dns_resolver(std::sync::Arc::new(super::webdav::LocalOnly))
                .build()
                .unwrap_or_default()
        })
        .clone()
}

fn builder() -> reqwest::ClientBuilder {
    reqwest::Client::builder()
        .connect_timeout(Duration::from_secs(15))
        .timeout(Duration::from_secs(30))
        // Nextcloud names the app password after the user agent.
        .user_agent("Inkstead")
        .redirect(super::webdav::redirects())
}

/// The client for `url`, after the plain-http rule (#877): the sign-in hands back an app password.
fn client_for(url: &str) -> Result<reqwest::Client> {
    super::webdav::check_transport(url)?;
    Ok(if url.starts_with("http://") {
        plain_http()
    } else {
        http()
    })
}

fn net(e: reqwest::Error) -> Error {
    // The same words as WebDAV, including a refused plain-http address (#877).
    super::webdav::net(e)
}

#[derive(Deserialize)]
struct Started {
    poll: Poll,
    login: String,
}

#[derive(Deserialize)]
struct Poll {
    token: String,
    endpoint: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Granted {
    server: String,
    login_name: String,
    app_password: String,
}

/// The server's root for an address the person typed: a WebDAV address
/// (`…/remote.php/…`) or `index.php` at the end are cut off.
pub(crate) fn server_root(address: &str) -> Result<String> {
    let mut url = normalize(address)?;
    for cut in ["/remote.php/", "/index.php/"] {
        if let Some(at) = url.find(cut) {
            url.truncate(at + 1);
        }
    }
    Ok(url)
}

/// Starts Login Flow v2 on the Nextcloud at `server` (any address of it).
/// Blocks; call it off the main thread.
pub fn nextcloud_login_start(server: &str) -> Result<NextcloudLogin> {
    let root = server_root(server)?;
    // The sign-in hands back an app password: plain http only on the person's own network (#877).
    let start = format!("{root}index.php/login/v2");
    let client = client_for(&start)?;
    runtime().block_on(async {
        let resp = client.post(&start).send().await.map_err(net)?;
        if !resp.status().is_success() {
            return Err(Error::Sync(format!(
                "This server does not offer a Nextcloud sign-in ({}). Check the address, or \
                 use WebDAV with an app password.",
                resp.status()
            )));
        }
        let body = resp.bytes().await.map_err(net)?;
        let started: Started = serde_json::from_slice(&body)
            .map_err(|_| Error::Sync("This server is not a Nextcloud.".into()))?;
        Ok(NextcloudLogin {
            login_url: started.login,
            poll_endpoint: started.poll.endpoint,
            poll_token: started.poll.token,
        })
    })
}

/// Asks once whether access was granted: `None` while the person is still
/// signing in. The token is good for 20 minutes; after that the server
/// answers 404 for good, so the app stops polling then. Blocks.
pub fn nextcloud_login_poll(endpoint: &str, token: &str) -> Result<Option<NextcloudCredentials>> {
    // The server names this address: it carries the app password back, so the same rule (#877).
    let client = client_for(endpoint)?;
    runtime().block_on(async {
        let resp = client
            .post(endpoint)
            .form(&[("token", token)])
            .send()
            .await
            .map_err(net)?;
        let status = resp.status();
        if status == StatusCode::NOT_FOUND {
            return Ok(None);
        }
        if !status.is_success() {
            return Err(Error::Sync(format!(
                "The server answered {status} to the sign-in."
            )));
        }
        let body = resp.bytes().await.map_err(net)?;
        let granted: Granted = serde_json::from_slice(&body)
            .map_err(|_| Error::Sync("The server's sign-in answer is unreadable.".into()))?;
        let root = server_root(&granted.server)?;
        let webdav_url = format!(
            "{root}remote.php/dav/files/{}/",
            enc_segment(&granted.login_name)
        );
        Ok(Some(NextcloudCredentials {
            server: root,
            login_name: granted.login_name,
            app_password: granted.app_password,
            webdav_url,
        }))
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roots() {
        assert_eq!(
            server_root("cloud.example.org").unwrap(),
            "https://cloud.example.org/"
        );
        assert_eq!(
            server_root("https://x.org/nc/remote.php/dav/files/ali/").unwrap(),
            "https://x.org/nc/"
        );
        assert_eq!(
            server_root("https://x.org/index.php/apps/files").unwrap(),
            "https://x.org/"
        );
    }
}
