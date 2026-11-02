// SPDX-License-Identifier: GPL-3.0-or-later

//! Crash reporting without tracking (PLT-14, M9), the same calls as the
//! UniFFI bindings. Settings are strings: `never`, `ask`, `always`; the
//! endpoint kind is `inkstead`, `email` or `custom`. Sending returns a
//! Promise and runs on a worker thread.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use std::path::Path;
use std::sync::Arc;

use inkstead_core::crash;
use napi_derive_ohos::napi;
use napi_ohos::Result;
use napi_ohos::bindgen_prelude::AsyncTask;

use crate::backup::BackupTask;
use crate::to_js_error;

/// What the app tells the core about itself.
#[napi(object)]
pub struct CrashContext {
    pub app_version: String,
    /// `appgallery`, `dev`.
    pub channel: String,
    pub os_name: String,
    pub os_version: String,
    pub device_model: String,
    pub memory_mb: i64,
}

fn core_context(c: &CrashContext) -> crash::CrashContext {
    crash::CrashContext {
        app_version: c.app_version.clone(),
        channel: c.channel.clone(),
        os_name: c.os_name.clone(),
        os_version: c.os_version.clone(),
        device_model: c.device_model.clone(),
        memory_mb: u64::try_from(c.memory_mb).unwrap_or(0),
    }
}

/// Where reports go. `kind`: `inkstead`, `email` or `custom`; `address`
/// is the email address or the DSN.
#[napi(object)]
pub struct CrashEndpoint {
    pub kind: String,
    pub address: String,
}

fn endpoint_of(e: crash::Endpoint) -> CrashEndpoint {
    let (kind, address) = match e {
        crash::Endpoint::Inkstead => ("inkstead", String::new()),
        crash::Endpoint::Email(a) => ("email", a),
        crash::Endpoint::Custom(d) => ("custom", d),
    };
    CrashEndpoint {
        kind: kind.to_owned(),
        address,
    }
}

fn core_endpoint(e: &CrashEndpoint) -> crash::Endpoint {
    let address = e.address.trim().to_owned();
    match e.kind.as_str() {
        "email" => crash::Endpoint::Email(address),
        "custom" => crash::Endpoint::Custom(address),
        _ => crash::Endpoint::Inkstead,
    }
}

#[napi(object)]
pub struct CrashLaunch {
    /// No tab restore, no AI or plug-ins, sync paused.
    pub safe_mode: bool,
    pub early_crashes: u32,
}

#[napi(object)]
pub struct CrashReportSummary {
    /// Local only, never sent.
    pub id: String,
    pub created_ms: i64,
    pub kind: String,
    pub title: String,
    pub early: bool,
}

#[napi(object)]
pub struct CrashEmail {
    pub to: String,
    pub subject: String,
    pub body: String,
    pub mailto_url: String,
}

#[napi]
pub fn crash_setting_key() -> String {
    crash::SETTING_KEY.to_owned()
}

#[napi]
pub fn crash_endpoint_key() -> String {
    crash::ENDPOINT_KEY.to_owned()
}

/// Missing or unknown values are `ask`.
#[napi(ts_return_type = "'never' | 'ask' | 'always'")]
pub fn crash_setting_parse(value: Option<String>) -> String {
    crash::CrashSetting::parse(value.as_deref())
        .as_str()
        .to_owned()
}

/// Missing or unknown values are the Inkstead server.
#[napi]
pub fn crash_endpoint_parse(value: Option<String>) -> CrashEndpoint {
    endpoint_of(crash::Endpoint::parse(value.as_deref()))
}

#[napi]
pub fn crash_endpoint_value(endpoint: CrashEndpoint) -> String {
    core_endpoint(&endpoint).to_value()
}

/// Whether this build has the Inkstead crash server built in.
#[napi]
pub fn crash_has_built_in_server() -> bool {
    !crash::BUILT_IN_DSN.is_empty()
}

#[napi]
pub fn crash_endpoint_valid(endpoint: CrashEndpoint) -> bool {
    match core_endpoint(&endpoint) {
        crash::Endpoint::Custom(d) => crash::Dsn::parse(&d).is_ok(),
        crash::Endpoint::Email(a) => a.is_empty() || a.contains('@'),
        crash::Endpoint::Inkstead => true,
    }
}

/// An event name and maybe an error code; no other text goes in.
#[napi]
pub fn crash_log(event: String, code: Option<String>) {
    crash::log_event(&event, code.as_deref());
}

/// `dir` is `<cache>/crash-reports`.
#[napi]
pub fn install_crash_reporting(
    dir: String,
    context: CrashContext,
    now_ms: i64,
) -> Result<CrashReports> {
    let ctx = core_context(&context);
    let store = crash::install(Path::new(&dir), ctx.clone(), now_ms).map_err(to_js_error)?;
    Ok(CrashReports {
        store: Arc::new(store),
        context: ctx,
    })
}

/// A deliberate panic in the core, for the "test a crash" developer row.
#[napi]
pub fn crash_test_panic() {
    crash::log_event("crash.test", None);
    panic!("deliberate test crash");
}

fn launch_action_name(a: crash::LaunchAction) -> String {
    match a {
        crash::LaunchAction::Nothing => "nothing",
        crash::LaunchAction::Ask => "ask",
        crash::LaunchAction::Send => "send",
    }
    .to_owned()
}

/// The crash folder.
#[napi]
pub struct CrashReports {
    store: Arc<crash::CrashStore>,
    context: crash::CrashContext,
}

#[napi]
impl CrashReports {
    /// `previousRun`: it happened in the last run. Every text is cleaned
    /// in the core.
    #[napi]
    #[allow(clippy::too_many_arguments)]
    pub fn record(
        &self,
        kind: String,
        error_type: String,
        message: String,
        frames: Vec<String>,
        created_ms: i64,
        previous_run: bool,
        early: bool,
    ) -> Result<String> {
        self.store
            .record(
                &kind,
                &error_type,
                &message,
                &frames,
                &self.context,
                created_ms,
                previous_run,
                early,
            )
            .map_err(to_js_error)
    }

    #[napi]
    pub fn is_early(&self, at_ms: i64) -> bool {
        self.store.is_early(at_ms)
    }

    /// Newest first.
    #[napi]
    pub fn reports(&self) -> Vec<CrashReportSummary> {
        self.store
            .reports()
            .into_iter()
            .map(|r| CrashReportSummary {
                id: r.id,
                created_ms: r.created_ms,
                kind: r.kind,
                title: r.title,
                early: r.early,
            })
            .collect()
    }

    /// Exactly what would be sent.
    #[napi]
    pub fn view(&self, id: String) -> Result<String> {
        self.store.view(&id).map_err(to_js_error)
    }

    #[napi]
    pub fn delete(&self, id: String) -> Result<()> {
        self.store.delete(&id).map_err(to_js_error)
    }

    #[napi]
    pub fn delete_all(&self) -> Result<()> {
        self.store.delete_all().map_err(to_js_error)
    }

    #[napi]
    pub fn mark_offered(&self) -> Result<()> {
        self.store.mark_offered().map_err(to_js_error)
    }

    #[napi(ts_return_type = "'nothing' | 'ask' | 'send'")]
    pub fn launch_action(&self, setting: String) -> String {
        launch_action_name(
            self.store
                .launch_action(crash::CrashSetting::parse(Some(&setting))),
        )
    }

    /// The report is deleted once sent.
    #[napi(ts_return_type = "Promise<void>")]
    pub fn send(&self, id: String, endpoint: CrashEndpoint) -> AsyncTask<BackupTask<()>> {
        let store = Arc::clone(&self.store);
        let endpoint = core_endpoint(&endpoint);
        BackupTask::new(move || store.send(&id, &endpoint))
    }

    /// Resolves to how many went.
    #[napi(ts_return_type = "Promise<number>")]
    pub fn send_all(&self, endpoint: CrashEndpoint) -> AsyncTask<BackupTask<u32>> {
        let store = Arc::clone(&self.store);
        let endpoint = core_endpoint(&endpoint);
        BackupTask::new(move || store.send_all(&endpoint))
    }

    #[napi]
    pub fn email(&self, id: String, endpoint: CrashEndpoint) -> Result<CrashEmail> {
        let mail = self
            .store
            .email(&id, &core_endpoint(&endpoint))
            .map_err(to_js_error)?;
        Ok(CrashEmail {
            mailto_url: mail.mailto_url(),
            to: mail.to,
            subject: mail.subject,
            body: mail.body,
        })
    }

    #[napi]
    pub fn launch_begin(&self, now_ms: i64) -> CrashLaunch {
        let s = self.store.launch_begin(now_ms);
        CrashLaunch {
            safe_mode: s.safe_mode,
            early_crashes: s.early_crashes,
        }
    }

    #[napi]
    pub fn launch_settled(&self) {
        self.store.launch_settled();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_match_the_typings() {
        assert_eq!(crash_setting_parse(None), "ask");
        assert_eq!(crash_setting_parse(Some("never".into())), "never");
        assert_eq!(launch_action_name(crash::LaunchAction::Send), "send");
        let e = crash_endpoint_parse(Some("mailto:me@example.org".into()));
        assert_eq!(
            (e.kind.as_str(), e.address.as_str()),
            ("email", "me@example.org")
        );
        assert_eq!(crash_endpoint_value(e), "mailto:me@example.org");
        assert_eq!(crash_endpoint_parse(None).kind, "inkstead");
        assert_eq!(crash_endpoint_key(), "privacy.crashReports.endpoint");
    }
}
