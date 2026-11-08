// SPDX-License-Identifier: GPL-3.0-or-later

//! OAuth 2 with PKCE for Google Drive, Dropbox and OneDrive (SYN-29). The app opens
//! the URL from [`start`] in the browser and hands the redirect back; the
//! core exchanges the code and refreshes tokens itself.

use std::collections::HashMap;
use std::sync::{Mutex, OnceLock};
use std::time::Duration;

use dryoc::classic::crypto_hash::crypto_hash_sha256;
use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::Fail;
use crate::error::{Error, Result};
use crate::sync::crypto::random;
use crate::sync::transport::{CloudAuthRequest, CloudProvider};
use crate::util::{b64_encode, now_ms};

/// Where a provider's endpoints are.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub(crate) struct Endpoints {
    pub auth: String,
    pub token: String,
    pub api: String,
    pub content: String,
    pub notify: String,
}

fn defaults(provider: CloudProvider) -> Endpoints {
    match provider {
        CloudProvider::GoogleDrive => Endpoints {
            auth: "https://accounts.google.com/o/oauth2/v2/auth".into(),
            token: "https://oauth2.googleapis.com/token".into(),
            api: "https://www.googleapis.com".into(),
            content: "https://www.googleapis.com".into(),
            notify: String::new(),
        },
        CloudProvider::Dropbox => Endpoints {
            auth: "https://www.dropbox.com/oauth2/authorize".into(),
            token: "https://api.dropboxapi.com/oauth2/token".into(),
            api: "https://api.dropboxapi.com".into(),
            content: "https://content.dropboxapi.com".into(),
            notify: "https://notify.dropboxapi.com".into(),
        },
        // The `common` tenant takes personal and work or school accounts.
        CloudProvider::OneDrive => Endpoints {
            auth: "https://login.microsoftonline.com/common/oauth2/v2.0/authorize".into(),
            token: "https://login.microsoftonline.com/common/oauth2/v2.0/token".into(),
            api: "https://graph.microsoft.com/v1.0".into(),
            content: "https://graph.microsoft.com/v1.0".into(),
            notify: String::new(),
        },
        // A folder or WebDAV: no OAuth endpoints.
        CloudProvider::ICloud | CloudProvider::WebDav => Endpoints {
            auth: String::new(),
            token: String::new(),
            api: String::new(),
            content: String::new(),
            notify: String::new(),
        },
    }
}

fn overrides() -> &'static Mutex<HashMap<CloudProvider, Endpoints>> {
    static O: OnceLock<Mutex<HashMap<CloudProvider, Endpoints>>> = OnceLock::new();
    O.get_or_init(Default::default)
}

/// Test hook: sends a provider's requests to `base` (a fake) instead.
#[doc(hidden)]
pub fn set_cloud_endpoints_for_test(provider: CloudProvider, base: &str) {
    let base = base.trim_end_matches('/').to_owned();
    overrides()
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .insert(
            provider,
            Endpoints {
                auth: format!("{base}/oauth2/authorize"),
                token: format!("{base}/oauth2/token"),
                api: base.clone(),
                content: base.clone(),
                notify: base,
            },
        );
}

pub(crate) fn endpoints(provider: CloudProvider) -> Endpoints {
    overrides()
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .get(&provider)
        .cloned()
        .unwrap_or_else(|| defaults(provider))
}

/// A sign-in that was started and waits for its redirect.
#[derive(Clone)]
pub(crate) struct Pending {
    pub provider: CloudProvider,
    pub client_id: String,
    pub redirect_uri: String,
    pub verifier: String,
    pub endpoints: Endpoints,
    /// The library it is for; `None` when a new device joins.
    pub library: Option<String>,
    pub created_ms: i64,
}

fn pending() -> &'static Mutex<HashMap<String, Pending>> {
    static P: OnceLock<Mutex<HashMap<String, Pending>>> = OnceLock::new();
    P.get_or_init(Default::default)
}

pub(crate) fn query_encode(pairs: &[(&str, &str)]) -> String {
    pairs
        .iter()
        .map(|(k, v)| format!("{}={}", enc(k), enc(v)))
        .collect::<Vec<_>>()
        .join("&")
}

fn enc(text: &str) -> String {
    let mut out = String::new();
    for b in text.bytes() {
        if b.is_ascii_alphanumeric() || b"-._~".contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

/// Starts a sign-in: the URL to open and its `state`.
pub(crate) fn start(
    provider: CloudProvider,
    client_id: &str,
    redirect_uri: &str,
    library: Option<String>,
) -> Result<CloudAuthRequest> {
    if !provider.uses_oauth() {
        return Err(Error::InvalidArgument(format!(
            "{} needs no browser sign-in; turn it on with its folder or address",
            provider.label()
        )));
    }
    let client_id = client_id.trim();
    if client_id.is_empty() {
        return Err(Error::InvalidArgument(format!(
            "{} is not configured in this build",
            provider.label()
        )));
    }
    if redirect_uri.trim().is_empty() {
        return Err(Error::InvalidArgument("the redirect URI is empty".into()));
    }
    let verifier = b64_encode(&random::<32>());
    let mut digest = [0u8; 32];
    crypto_hash_sha256(&mut digest, verifier.as_bytes());
    let challenge = b64_encode(&digest);
    let state = b64_encode(&random::<16>());
    let ep = endpoints(provider);
    let mut params = vec![
        ("client_id", client_id),
        ("redirect_uri", redirect_uri),
        ("response_type", "code"),
        ("code_challenge", challenge.as_str()),
        ("code_challenge_method", "S256"),
        ("state", state.as_str()),
    ];
    match provider {
        CloudProvider::GoogleDrive => {
            params.push(("scope", "https://www.googleapis.com/auth/drive.appdata"));
            params.push(("access_type", "offline"));
            params.push(("prompt", "consent"));
        }
        CloudProvider::Dropbox => params.push(("token_access_type", "offline")),
        // The app folder only (Apps/Inkstead); `offline_access` brings the
        // refresh token.
        CloudProvider::OneDrive => {
            params.push(("scope", "Files.ReadWrite.AppFolder offline_access"));
        }
        CloudProvider::ICloud | CloudProvider::WebDav => {}
    }
    let url = format!("{}?{}", ep.auth, query_encode(&params));
    let mut map = pending().lock().unwrap_or_else(|e| e.into_inner());
    map.retain(|_, p| now_ms() - p.created_ms < 30 * 60_000);
    map.insert(
        state.clone(),
        Pending {
            provider,
            client_id: client_id.to_owned(),
            redirect_uri: redirect_uri.to_owned(),
            verifier,
            endpoints: ep,
            library,
            created_ms: now_ms(),
        },
    );
    Ok(CloudAuthRequest { url, state })
}

/// Reads the redirect: the sign-in it belongs to and the code.
pub(crate) fn take(redirect_url: &str) -> Result<(Pending, String)> {
    let parsed = reqwest::Url::parse(redirect_url.trim())
        .map_err(|_| Error::InvalidArgument("the sign-in answer is not a URL".into()))?;
    let mut code = None;
    let mut state = None;
    let mut error = None;
    // Some providers answer in the fragment.
    let fragment: Vec<(String, String)> = parsed.fragment().map(url_pairs).unwrap_or_default();
    for (k, v) in parsed
        .query_pairs()
        .map(|(k, v)| (k.into_owned(), v.into_owned()))
        .chain(fragment)
    {
        match k.as_str() {
            "code" => code = Some(v),
            "state" => state = Some(v),
            "error" => error = Some(v),
            _ => {}
        }
    }
    let state =
        state.ok_or_else(|| Error::InvalidArgument("the sign-in answer has no state".into()))?;
    let pending = pending()
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .remove(&state)
        .ok_or_else(|| {
            Error::InvalidArgument("this sign-in is unknown or expired; start it again".into())
        })?;
    if let Some(e) = error {
        return Err(Error::Sync(if e == "access_denied" {
            format!("Signing in to {} was cancelled.", pending.provider.label())
        } else {
            format!("{} refused the sign-in ({e}).", pending.provider.label())
        }));
    }
    let code =
        code.ok_or_else(|| Error::InvalidArgument("the sign-in answer has no code".into()))?;
    Ok((pending, code))
}

fn url_pairs(text: &str) -> Vec<(String, String)> {
    reqwest::Url::parse(&format!("x:/?{text}"))
        .map(|u| {
            u.query_pairs()
                .map(|(k, v)| (k.into_owned(), v.into_owned()))
                .collect()
        })
        .unwrap_or_default()
}

/// Tokens of one account.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub(crate) struct Tokens {
    pub access_token: String,
    pub refresh_token: String,
    pub expires_ms: i64,
}

pub(crate) fn http() -> reqwest::Client {
    static CLIENT: OnceLock<reqwest::Client> = OnceLock::new();
    CLIENT
        .get_or_init(|| {
            reqwest::Client::builder()
                .connect_timeout(Duration::from_secs(10))
                .timeout(Duration::from_secs(120))
                .user_agent(concat!("inkstead-core/", env!("CARGO_PKG_VERSION")))
                .build()
                .unwrap_or_default()
        })
        .clone()
}

pub(crate) async fn token_request(
    ep: &Endpoints,
    form: &[(&str, &str)],
    old_refresh: &str,
) -> std::result::Result<Tokens, Fail> {
    let resp = http()
        .post(&ep.token)
        .header("content-type", "application/x-www-form-urlencoded")
        .body(query_encode(form))
        .send()
        .await
        .map_err(|e| Fail::Net(e.to_string()))?;
    let status = resp.status();
    let bytes = resp.bytes().await.map_err(|e| Fail::Net(e.to_string()))?;
    let v: Value = serde_json::from_slice(&bytes).unwrap_or(Value::Null);
    if !status.is_success() {
        let code = v["error"].as_str().unwrap_or("").to_owned();
        return Err(
            if code == "invalid_grant" || status.as_u16() == 400 || status.as_u16() == 401 {
                Fail::Auth(code)
            } else if status.as_u16() == 429 || status.is_server_error() {
                Fail::Busy(status.to_string())
            } else {
                Fail::Other(format!("token request answered {status}"))
            },
        );
    }
    let access = v["access_token"]
        .as_str()
        .ok_or_else(|| Fail::Other("no access token in the answer".into()))?;
    let expires_in = v["expires_in"].as_i64().unwrap_or(3600);
    Ok(Tokens {
        access_token: access.to_owned(),
        refresh_token: v["refresh_token"]
            .as_str()
            .unwrap_or(old_refresh)
            .to_owned(),
        expires_ms: now_ms() + expires_in * 1000,
    })
}

/// Exchanges the code from the redirect.
pub(crate) async fn exchange(p: &Pending, code: &str) -> std::result::Result<Tokens, Fail> {
    token_request(
        &p.endpoints,
        &[
            ("grant_type", "authorization_code"),
            ("code", code),
            ("client_id", &p.client_id),
            ("redirect_uri", &p.redirect_uri),
            ("code_verifier", &p.verifier),
        ],
        "",
    )
    .await
}

/// A new access token from the refresh token.
pub(crate) async fn refresh(
    ep: &Endpoints,
    client_id: &str,
    refresh_token: &str,
) -> std::result::Result<Tokens, Fail> {
    token_request(
        ep,
        &[
            ("grant_type", "refresh_token"),
            ("refresh_token", refresh_token),
            ("client_id", client_id),
        ],
        refresh_token,
    )
    .await
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn auth_urls_and_redirects() {
        let req = start(
            CloudProvider::Dropbox,
            "abc",
            "org.inkstead.app:/oauth",
            Some("lib".into()),
        )
        .unwrap();
        assert!(
            req.url
                .starts_with("https://www.dropbox.com/oauth2/authorize?client_id=abc")
        );
        assert!(req.url.contains("code_challenge_method=S256"));
        assert!(req.url.contains("redirect_uri=org.inkstead.app%3A%2Foauth"));
        let (p, code) = take(&format!(
            "org.inkstead.app:/oauth?code=xyz&state={}",
            req.state
        ))
        .unwrap();
        assert_eq!(code, "xyz");
        assert_eq!(p.library.as_deref(), Some("lib"));
        // Single use.
        assert!(
            take(&format!(
                "org.inkstead.app:/oauth?code=xyz&state={}",
                req.state
            ))
            .is_err()
        );
        assert!(start(CloudProvider::GoogleDrive, " ", "x:/y", None).is_err());
        let req = start(CloudProvider::GoogleDrive, "id", "x:/y", None).unwrap();
        assert!(req.url.contains("drive.appdata"));
        assert!(take(&format!("x:/y?error=access_denied&state={}", req.state)).is_err());
        let req = start(CloudProvider::OneDrive, "id", "x:/y", None).unwrap();
        assert!(
            req.url
                .starts_with("https://login.microsoftonline.com/common/oauth2/v2.0/")
        );
        assert!(
            req.url
                .contains("scope=Files.ReadWrite.AppFolder%20offline_access")
        );
    }
}
